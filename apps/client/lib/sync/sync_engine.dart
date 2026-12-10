import 'dart:async';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../domain/ids.dart';
import '../presentation/content/media.dart' show mediaFileProvider;
import '../services/providers.dart';
import '../storage/database.dart' show MediaAssetRow;
import '../storage/media/media_store.dart';
import '../storage/providers.dart';
import '../storage/sync/change_recorder.dart';
import '../storage/sync/hlc.dart';
import '../storage/sync/sync_repair.dart';
import '../storage/sync/sync_store.dart';
import 'proto/memuki/sync/v1/batches.pb.dart';
import 'proto/memuki/sync/v1/rows.pb.dart' as pb;
import 'sync_account.dart';
import 'sync_api.dart';
import 'sync_keys.dart';

final _log = Logger('sync.engine');

/// Where syncing stands, for Settings → Sync and the navigation.
@immutable
class SyncStatus {
  const SyncStatus({
    this.running = false,
    this.lastSynced,
    this.error,
    this.outgoing = false,
    this.incoming = false,
    this.phase = SyncPhase.checking,
    this.done = 0,
    this.total = 0,
    this.clockOffset = Duration.zero,
  });

  final bool running;
  final DateTime? lastSynced;

  /// Why the last sync failed, or null when it worked.
  final Object? error;

  /// Local changes wait to be pushed.
  final bool outgoing;

  /// The server has batches this device hasn't pulled, as of the last check.
  final bool incoming;

  final SyncPhase phase;

  /// Batches downloaded or uploaded so far in [phase], out of [total]
  /// known so far.
  final int done;
  final int total;

  /// How far the device clock is behind the server's, when sync found them
  /// too far apart and corrects for it.
  final Duration clockOffset;

  /// The device clock is wrong enough that sync corrects for it.
  bool get clockWrong => clockOffset.abs() > HlcClock.maxSkew;

  bool get pending => outgoing || incoming;

  SyncStatus copyWith({
    bool? running,
    DateTime? lastSynced,
    Object? Function()? error,
    bool? outgoing,
    bool? incoming,
    SyncPhase? phase,
    int? done,
    int? total,
    Duration? clockOffset,
  }) => SyncStatus(
    running: running ?? this.running,
    lastSynced: lastSynced ?? this.lastSynced,
    error: error == null ? this.error : error(),
    outgoing: outgoing ?? this.outgoing,
    incoming: incoming ?? this.incoming,
    phase: phase ?? this.phase,
    done: done ?? this.done,
    total: total ?? this.total,
    clockOffset: clockOffset ?? this.clockOffset,
  );
}

/// What the running sync is doing. In the media phases, after the data is
/// synced, the counts are files.
enum SyncPhase {
  checking,
  downloading,
  uploading,
  scheduling,
  mediaChecking,
  mediaRemoving,
  mediaUploading,
  mediaDownloading;

  bool get media => index >= mediaChecking.index;
}

/// The collections this device doesn't sync: their copy on the server was
/// deleted, here or on another device. They stay on the device as they are.
final unsyncedCollectionsProvider =
    NotifierProvider<UnsyncedCollections, Set<CollectionId>>(
      UnsyncedCollections.new,
    );

class UnsyncedCollections extends Notifier<Set<CollectionId>> {
  static const _key = 'sync.unsynced';

  @override
  Set<CollectionId> build() => {
    for (final id
        in (ref.watch(devicePreferencesProvider).getString(_key) ?? '').split(
          ' ',
        ))
      if (id.isNotEmpty) CollectionId.parse(id),
  };

  Future<void> _save(Set<CollectionId> ids) async {
    state = ids;
    await ref
        .read(devicePreferencesProvider)
        .setString(_key, ids.map((id) => '$id').join(' '));
  }

  /// Syncs every collection again, for a new account or server.
  Future<void> clear() => _save({});

  /// Forgets [collection], gone from this device.
  Future<void> forget(CollectionId collection) =>
      _save({...state}..remove(collection));

  /// Stops syncing [collection] on this device.
  Future<void> stop(CollectionId collection) => _save({...state, collection});

  /// Syncs [collection] again: it is uploaded in full, or merged with the
  /// server's copy if another device synced it again.
  Future<void> resume(CollectionId collection) async {
    ref.read(syncAccountProvider.notifier).forgetCollectionKey('$collection');
    await SyncStore(ref.read(databaseProvider)).reset(collection);
    await _save({...state}..remove(collection));
    unawaited(ref.read(syncEngineProvider.notifier).syncNow());
  }

  /// Deletes [collection]'s copy on the server, and stops syncing it on this
  /// device; other devices stop when they find it gone.
  Future<void> deleteFromServer(CollectionId collection) async {
    // First, so a sync running now doesn't upload it again.
    await stop(collection);
    try {
      await ref
          .read(syncAccountProvider.notifier)
          .authed((api, access) => api.deleteCollection(access, '$collection'));
    } on SyncApiException catch (e) {
      if (!e.notFound) rethrow;
    }
  }
}

/// Sync is waiting for this device to be unlocked.
class SyncLocked implements Exception {
  const SyncLocked();
}

final syncEngineProvider = NotifierProvider<SyncEngine, SyncStatus>(
  SyncEngine.new,
);

/// Syncs every collection with the server while this device is signed in
/// and unlocked: on start, 30 s after the last local change, within a
/// minute of another device's push, every few minutes, and on request. Each collection pulls, then pushes its outbox.
class SyncEngine extends Notifier<SyncStatus> {
  static const _debounce = Duration(seconds: 30);
  static const _interval = Duration(minutes: 5);
  static const _check = Duration(minutes: 1);

  /// Plaintext per batch: under the server's 1 MiB with room for the
  /// encryption and protobuf framing.
  static const _maxBatch = 900 * 1024;

  /// The server's chunk size for snapshots.
  static const _chunk = 1 << 20;

  /// Plaintext per media chunk: sealed, it fits the server's 1 MiB.
  static const _mediaChunk = _chunk - 64;

  /// Media files moved at the same time.
  static const _mediaParallel = 6;

  /// A collection gets a new snapshot once its batches since the last one
  /// pass this, or twice the last snapshot's size if that is more.
  static const _snapshotAfter = 5 << 20;

  Timer? _timer;
  Future<void>? _running;

  /// The starting collection removed by [_dropStarter], not to be pulled.
  CollectionId? _droppedStarter;
  bool _again = false;
  int _failures = 0;

  @override
  SyncStatus build() {
    if (ref.watch(syncAccountProvider) == null) return const SyncStatus();
    final db = ref.watch(databaseProvider);
    var first = true;
    final changes = (db.select(db.outbox)..limit(1)).watch().listen((rows) {
      final outgoing = rows.isNotEmpty;
      if (outgoing != state.outgoing) {
        state = state.copyWith(outgoing: outgoing);
      }
      // A new local change; the start already syncs.
      if (outgoing && !first) _schedule(_debounce);
      first = false;
    });
    var check = Timer.periodic(_check, (_) => _checkIncoming());
    final lifecycle = AppLifecycleListener(
      // Back in front: catch up now, then check every minute again.
      onShow: () {
        check.cancel();
        check = Timer.periodic(_check, (_) => _checkIncoming());
        _schedule(Duration.zero);
      },
      // Leaving: send what is waiting while the OS still lets the app run,
      // and stop checking until it comes back.
      onHide: () {
        check.cancel();
        if (state.outgoing) unawaited(syncNow());
      },
    );
    ref.onDispose(() {
      changes.cancel();
      check.cancel();
      lifecycle.dispose();
      _timer?.cancel();
    });
    _schedule(Duration.zero);
    return const SyncStatus();
  }

  /// Syncs when the server has batches this device hasn't pulled, so other
  /// devices' changes arrive within a minute.
  Future<void> _checkIncoming() async {
    if (_running != null || state.error is SyncLocked) return;
    try {
      final store = SyncStore(ref.read(databaseProvider));
      final list = await ref
          .read(syncAccountProvider.notifier)
          .authed((api, access) => api.collections(access));
      var incoming = false;
      final unsynced = ref.read(unsyncedCollectionsProvider);
      for (final c in list.collections) {
        if (unsynced.contains(CollectionId.parse(c.id))) continue;
        final state = await store.state(CollectionId.parse(c.id));
        if (c.seq.toInt() > (state?.lastSeq ?? 0)) {
          incoming = true;
          break;
        }
      }
      if (ref.mounted && incoming != state.incoming) {
        state = state.copyWith(incoming: incoming);
      }
      if (ref.mounted && incoming) unawaited(syncNow());
    } on Exception catch (e) {
      _log.fine('incoming check failed: $e');
    }
  }

  /// Adds [n] batches to the running sync's total.
  void _grow(int n) {
    if (n > 0 && ref.mounted) state = state.copyWith(total: state.total + n);
  }

  /// Starts [phase] of the running sync, with [total] batches known so far.
  void _phase(SyncPhase phase, [int total = 0]) {
    if (ref.mounted) {
      state = state.copyWith(phase: phase, done: 0, total: total);
    }
  }

  /// Counts [n] batches of the running sync as done.
  void _step([int n = 1]) {
    if (ref.mounted) state = state.copyWith(done: state.done + n);
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, syncNow);
  }

  /// Syncs now, or once more after the sync in progress.
  Future<void> syncNow() async {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    _timer?.cancel();
    state = state.copyWith(
      running: true,
      phase: SyncPhase.checking,
      done: 0,
      total: 0,
    );
    final run = _running = _sync();
    Duration next;
    try {
      await run;
      _failures = 0;
      next = _interval;
      if (ref.mounted) {
        state = state.copyWith(
          running: false,
          lastSynced: DateTime.now(),
          error: () => null,
          incoming: false,
        );
      }
    } on SyncLocked catch (e) {
      next = _interval;
      if (ref.mounted) {
        state = state.copyWith(running: false, error: () => e);
      }
    } on SyncProtocolMismatch catch (e) {
      // Retrying sooner can't help: one side has to be updated first.
      next = _interval;
      if (ref.mounted) {
        state = state.copyWith(running: false, error: () => e);
      }
    } on Object catch (e, s) {
      _log.warning('sync failed', e, s);
      _failures++;
      // 5 s, 10 s, 20 s … up to the regular interval.
      next = Duration(seconds: min(5 << min(_failures - 1, 10), 300));
      if (ref.mounted) {
        state = state.copyWith(running: false, error: () => e);
      }
    } finally {
      _running = null;
    }
    if (!ref.mounted) return;
    if (_again) {
      _again = false;
      next = Duration.zero;
    }
    _schedule(next);
  }

  Future<void> _sync() async {
    final account = ref.read(syncAccountProvider.notifier);
    if (await account.keyState() == SyncKeyState.locked) {
      throw const SyncLocked();
    }
    final db = ref.read(databaseProvider);
    await db.ensureOpen(); // loads the clock
    final store = SyncStore(db);
    Duration? measured;
    final list = await account.authed((api, access) async {
      final list = await api.collections(access);
      measured = api.clockOffset;
      return list;
    });
    // Before anything is stamped or pulled, so both use the corrected clock.
    if (measured case final offset?
        when (offset - db.clock.offset).abs() > HlcClock.maxSkew) {
      _log.warning('device clock is off from the server by $offset');
      await ChangeRecorder(db).correctClock(offset);
    }
    if (ref.mounted && state.clockOffset != db.clock.offset) {
      state = state.copyWith(clockOffset: db.clock.offset);
    }
    await _resetLost(account, store, list.collections);
    var starter = await _dropStarter(account, store);
    final unsynced = ref.read(unsyncedCollectionsProvider);
    final remote = {
      for (final c in list.collections)
        if (!unsynced.contains(CollectionId.parse(c.id))) c.id,
    };
    var incoming = 0;
    for (final c in list.collections) {
      if (!remote.contains(c.id)) continue;
      final pulled = (await store.state(CollectionId.parse(c.id)))?.lastSeq;
      incoming += max(0, c.seq.toInt() - (pulled ?? 0));
    }
    // A new device's own starting collection, when the account already has
    // data: it was never synced and holds no notes.
    final drop = <CollectionId>[];
    for (final id in await store.collections()) {
      if (list.collections.isNotEmpty &&
          !list.collections.any((c) => c.id == '$id') &&
          await store.state(id) == null &&
          !await store.hasNotes(id)) {
        drop.add(id);
      }
    }
    if (incoming > 0) _phase(SyncPhase.downloading, incoming);
    for (final id in remote) {
      final collection = CollectionId.parse(id);
      if (collection == _droppedStarter) continue;
      final pulled = await _pull(
        account,
        store,
        collection,
        await account.collectionKey(id),
        // As soon as the other collection's notes are in, not at the end.
        onBatch: () async {
          if (!starter) starter = await _dropStarter(account, store);
        },
      );
      // Before pushing, so the fixes go out in this sync.
      if (pulled.any) {
        await SyncRepair(db).run(collection);
        await ref
            .read(noteServiceProvider)
            .syncCards(
              await store.notesToRecard(
                collection,
                pulled.rows,
                all: pulled.restored,
              ),
            );
      }
    }
    if (!starter) await _dropStarter(account, store);
    if (drop.isNotEmpty) {
      for (final id in drop) {
        await store.drop(id);
      }
      ref.invalidate(activeCollectionProvider);
    }
    _phase(SyncPhase.uploading);
    for (final collection in await store.collections()) {
      if (unsynced.contains(collection)) continue;
      await _push(
        account,
        store,
        collection,
        await account.collectionKey('$collection'),
      );
    }
    // Collections pushed for the first time or again have an epoch now.
    final pushed = await account.authed(
      (api, access) => api.collections(access),
    );
    for (final c in pushed.collections) {
      final id = CollectionId.parse(c.id);
      if (await store.state(id) case final s? when s.epoch == null) {
        await store.setEpoch(id, c.epoch.toInt());
      }
    }
    await _rebuild(store);
    final synced = [
      for (final c in pushed.collections)
        if (!unsynced.contains(CollectionId.parse(c.id))) c,
    ];
    try {
      await _snapshots(account, store, synced);
    } on Exception catch (e, s) {
      // The data is synced; the snapshot is tried again next sync.
      _log.warning('snapshot upload failed', e, s);
    }
    await _media(account, store, synced);
  }

  /// Removes the collection this device made by itself on first start, once
  /// another collection has notes and it still has none: from the server too
  /// when it was uploaded, so the other devices remove it as well. Answers
  /// whether there is nothing more to do.
  Future<bool> _dropStarter(
    SyncAccountNotifier account,
    SyncStore store,
  ) async {
    final prefs = ref.read(devicePreferencesProvider);
    final saved = prefs.getString(starterCollectionKey) ?? '';
    if (saved.isEmpty) return true;
    final id = CollectionId.parse(saved);
    final local = await store.collections();
    if (!local.contains(id) || await store.hasNotes(id)) {
      // Gone, or in use: it is a collection like any other now.
      await prefs.setString(starterCollectionKey, '');
      return true;
    }
    var other = false;
    for (final c in local) {
      if (c != id && await store.hasNotes(c)) {
        other = true;
        break;
      }
    }
    if (!other) return false;
    _log.info('removing the empty starting collection $id');
    final unsynced = ref.read(unsyncedCollectionsProvider.notifier);
    if (await store.state(id) != null) await unsynced.deleteFromServer(id);
    _droppedStarter = id;
    await store.drop(id);
    await unsynced.forget(id);
    await prefs.setString(starterCollectionKey, '');
    ref.invalidate(activeCollectionProvider);
    return true;
  }

  /// Stops syncing the collections deleted from the server, and starts over
  /// those the server started again (deleted and pushed again by another
  /// device, or a server restored from a backup), so this device uploads all
  /// of them again. Records each collection's epoch.
  Future<void> _resetLost(
    SyncAccountNotifier account,
    SyncStore store,
    List<Collection> collections,
  ) async {
    final epochs = {for (final c in collections) c.id: c};
    final unsynced = ref.read(unsyncedCollectionsProvider.notifier);
    for (final id in await store.collections()) {
      if (unsynced.state.contains(id)) continue;
      final local = await store.state(id);
      if (local == null) continue; // never synced: pushed as new
      final c = epochs['$id'];
      final lost = switch (c) {
        null => true,
        // No epoch yet (the first push hasn't finished): only a server
        // behind this device shows it lost the collection.
        _ when local.epoch == null => c.seq.toInt() < local.lastSeq,
        _ => c.epoch.toInt() != local.epoch,
      };
      if (!lost) {
        if (local.epoch == null) await store.setEpoch(id, c!.epoch.toInt());
        continue;
      }
      if (c == null && local.epoch != null && !await store.hasNotes(id)) {
        // Such as another device's starting collection: nothing to keep.
        _log.info('$id was deleted from the server; removing it, it is empty');
        await store.drop(id);
        ref.invalidate(activeCollectionProvider);
        continue;
      }
      if (c == null && local.epoch != null) {
        _log.info('$id was deleted from the server; no longer syncing it');
        await unsynced.stop(id);
        continue;
      }
      _log.info('server lost $id; uploading it again');
      account.forgetCollectionKey('$id');
      await store.reset(id);
      // Gone from the server: the push claims it again, and its new epoch is
      // recorded after.
      if (c != null) await store.setEpoch(id, c.epoch.toInt());
    }
  }

  /// Uploads a snapshot of each collection whose batches since the last one
  /// grew large, when this device has pulled all of them.
  Future<void> _snapshots(
    SyncAccountNotifier account,
    SyncStore store,
    List<Collection> collections,
  ) async {
    for (final c in collections) {
      final last = c.snapshotBytes.toInt();
      if (c.bytes.toInt() - last <= max(_snapshotAfter, 2 * last)) continue;
      final collection = CollectionId.parse(c.id);
      final seq = c.seq.toInt();
      // Another device pushed since this sync: this one would miss its rows.
      if ((await store.state(collection))?.lastSeq != seq) continue;
      final key = await account.collectionKey(c.id);
      final upload = const Uuid().v4();
      final data = await seal(
        key,
        pb.SyncBatch(rows: await store.allRows(collection)).writeToBuffer(),
        snapshotContext(c.id, upload),
      );
      final chunks = (data.length + _chunk - 1) ~/ _chunk;
      _phase(SyncPhase.uploading, chunks);
      for (var i = 0; i < chunks; i++) {
        final part = Uint8List.sublistView(
          data,
          i * _chunk,
          min((i + 1) * _chunk, data.length),
        );
        await account.authed(
          (api, access) => api.putSnapshotChunk(access, c.id, upload, i, part),
        );
        _step();
      }
      try {
        await account.authed(
          (api, access) =>
              api.commitSnapshot(access, c.id, upload, seq, chunks),
        );
        _log.info('snapshot of $collection at $seq: ${data.length} bytes');
      } on SyncApiException catch (e) {
        // Another device's snapshot got there first.
        if (!e.conflict) rethrow;
      }
    }
  }

  /// Moves media files between this device and the server: uploads the ones
  /// the server lacks, downloads the ones this device lacks, and deletes the
  /// server's copy of deleted ones and of ones no note uses any more (such
  /// as a deleted deck's), which this device keeps until it cleans them up.
  /// Every device works out the same from the synced data; one that has a
  /// file uploads it again once a note uses it again. A file that fails is
  /// logged and tried again next sync; the rest still move. Several files
  /// move at once.
  Future<void> _media(
    SyncAccountNotifier account,
    SyncStore store,
    List<Collection> collections,
  ) async {
    final files = ref.read(mediaStoreProvider);
    final removes = <(String, Future<void> Function())>[];
    final uploads = <(String, Future<void> Function())>[];
    final downloads = <(String, Future<void> Function())>[];
    if (collections.isNotEmpty) _phase(SyncPhase.mediaChecking);
    for (final c in collections) {
      final collection = CollectionId.parse(c.id);
      final key = await account.collectionKey(c.id);
      final MediaList list;
      try {
        list = await account.authed(
          (api, access) => api.mediaList(access, c.id),
        );
      } on SyncApiException catch (e) {
        if (e.notFound) continue; // deleted since the list
        rethrow;
      }
      final remote = {for (final o in list.objects) o.id: o};
      final unused = await ref
          .read(storageUsageServiceProvider)
          .unusedMedia(collection);
      for (final asset in await store.media(collection)) {
        final object = mediaObjectId(key, asset.hash.value);
        final there = remote[object];
        final committed = there != null && there.committed;
        if (asset.deleted || unused.contains(asset.hash)) {
          if (committed) {
            removes.add((
              'delete $object',
              () => account.authed(
                (api, access) => api.deleteMedia(access, c.id, object),
              ),
            ));
          }
        } else if (!await files.contains(collection, asset.hash)) {
          if (committed) {
            downloads.add((
              'download $object',
              () => _download(account, files, collection, key, asset, there),
            ));
          }
          // Neither has it: a device that does uploads it.
        } else if (!committed) {
          uploads.add((
            'upload $object',
            () => _upload(account, files, collection, key, asset, object, {
              ...?there?.staged,
            }),
          ));
        }
      }
    }
    for (final (phase, jobs) in [
      (SyncPhase.mediaRemoving, removes),
      (SyncPhase.mediaUploading, uploads),
      (SyncPhase.mediaDownloading, downloads),
    ]) {
      if (jobs.isEmpty) continue;
      _phase(phase, jobs.length);
      // Each file is a few round trips: several at once hide the latency.
      final queue = jobs.iterator;
      Future<void> worker() async {
        while (queue.moveNext()) {
          final (what, job) = queue.current;
          try {
            await job();
          } on Exception catch (e, s) {
            _log.warning('media $what failed', e, s);
          }
          _step();
        }
      }

      await [for (var i = 0; i < _mediaParallel; i++) worker()].wait;
    }
    if (downloads.isNotEmpty && ref.mounted) ref.invalidate(mediaFileProvider);
  }

  /// Uploads [asset]'s file as [object], skipping the [staged] chunks an
  /// interrupted upload already stored.
  Future<void> _upload(
    SyncAccountNotifier account,
    MediaStore files,
    CollectionId collection,
    Uint8List key,
    MediaAssetRow asset,
    String object,
    Set<int> staged,
  ) async {
    final chunks = max(1, (asset.sizeBytes + _mediaChunk - 1) ~/ _mediaChunk);
    var index = 0;
    await for (final piece in _pieces(
      files.read(collection, asset.hash),
      _mediaChunk,
    )) {
      if (index >= chunks) break; // longer than recorded: caught below
      if (!staged.contains(index)) {
        final i = index;
        final data = await seal(
          key,
          piece,
          mediaContext('$collection', object, i, i == chunks - 1),
        );
        await account.authed(
          (api, access) =>
              api.putMediaChunk(access, '$collection', object, i, data),
        );
      }
      index++;
    }
    if (index != chunks) {
      throw StateError(
        'media file ${asset.hash} is not ${asset.sizeBytes} bytes',
      );
    }
    await account.authed(
      (api, access) => api.commitMedia(access, '$collection', object, chunks),
    );
  }

  /// Downloads media file [object] into the media store, checking it is the
  /// file [asset] names.
  Future<void> _download(
    SyncAccountNotifier account,
    MediaStore files,
    CollectionId collection,
    Uint8List key,
    MediaAssetRow asset,
    MediaObject object,
  ) async {
    Stream<List<int>> plain() async* {
      for (var i = 0; i < object.chunks; i++) {
        final data = await account.authed(
          (api, access) => api.mediaChunk(access, '$collection', object.id, i),
        );
        yield await open(
          key,
          data,
          mediaContext('$collection', object.id, i, i == object.chunks - 1),
        );
      }
    }

    final stored = await files.put(collection, plain());
    if (stored.hash != asset.hash) {
      // shortcut: the wrong file stays in the store under its own hash,
      // unused; only a device with the key could have made it.
      throw StateError('media file ${object.id} is not ${asset.hash}');
    }
  }

  /// Applies [collection]'s snapshot, which replaced the batches after
  /// [after] up to its seq, and answers that seq.
  Future<int> _restore(
    SyncAccountNotifier account,
    CollectionId collection,
    SyncStore store,
    Uint8List key,
    int after,
  ) async {
    final snap = await account.authed(
      (api, access) => api.snapshot(access, '$collection'),
    );
    final data = BytesBuilder(copy: false);
    for (var i = 0; i < snap.chunks; i++) {
      data.add(
        await account.authed(
          (api, access) =>
              api.snapshotChunk(access, '$collection', snap.uploadId, i),
        ),
      );
    }
    final plain = await open(
      key,
      data.takeBytes(),
      snapshotContext('$collection', snap.uploadId),
    );
    final seq = snap.seq.toInt();
    await store.apply(collection, seq, pb.SyncBatch.fromBuffer(plain).rows);
    _step(seq - after);
    return seq;
  }

  /// Builds the scheduling state of cards that pulled rows left without one:
  /// card by card for a few, the whole collection in one pass for many.
  Future<void> _rebuild(SyncStore store) async {
    final rebuild = ref.read(rebuildServiceProvider);
    final missing = await store.cardsWithoutState();
    if (missing.isNotEmpty) _phase(SyncPhase.scheduling);
    for (final MapEntry(key: collection, value: cards) in missing.entries) {
      if (cards.length > 100) {
        await rebuild.rebuildCollection(collection);
        continue;
      }
      for (final card in cards) {
        try {
          await rebuild.rebuildCard(card);
        } on Exception catch (e) {
          // shortcut: a card whose history can't be replayed stays without a
          // state (out of study) and is retried each sync; give it a fresh
          // state if this shows up.
          _log.info('card $card not rebuilt: $e');
        }
      }
    }
  }

  /// Applies [collection]'s batches newer than the last one applied.
  /// Returns whether it applied any rows, whether it restored a snapshot,
  /// and the applied rows that can change which cards notes make.
  Future<({bool any, bool restored, List<pb.Row> rows})> _pull(
    SyncAccountNotifier account,
    SyncStore store,
    CollectionId collection,
    Uint8List key, {
    Future<void> Function()? onBatch,
  }) async {
    var any = false;
    var restored = false;
    final rows = <pb.Row>[];
    ({bool any, bool restored, List<pb.Row> rows}) result() =>
        (any: any, restored: restored, rows: rows);
    var after = (await store.state(collection))?.lastSeq ?? 0;
    while (true) {
      final BatchPage page;
      try {
        page = await account.authed(
          (api, access) => api.pull(access, '$collection', after),
        );
      } on SyncApiException catch (e) {
        if (e.notFound) return result(); // a key but no batches yet
        if (!e.gone) rethrow;
        after = await _restore(account, collection, store, key, after);
        any = restored = true;
        continue;
      }
      for (final batch in page.batches) {
        final plain = await open(
          key,
          batch.data,
          batchContext('$collection', batch.batchId),
        );
        after = batch.seq.toInt();
        final applied = pb.SyncBatch.fromBuffer(plain).rows;
        await store.apply(collection, after, applied);
        rows.addAll(applied.where((r) => _recardTables.contains(r.table)));
        any = true;
        _step();
        await onBatch?.call();
      }
      if (!page.more) return result();
    }
  }

  static const _recardTables = {
    'note_types',
    'field_definitions',
    'study_card_templates',
    'notes',
    'note_fields',
  };

  /// Pushes [collection]'s outbox: first a batch left from an interrupted
  /// push, then the current rows in batches under the server's size limit.
  Future<void> _push(
    SyncAccountNotifier account,
    SyncStore store,
    CollectionId collection,
    Uint8List key,
  ) async {
    final sync = await store.state(collection);
    if (sync?.pendingBatchId case final batchId?) {
      _grow(1);
      await _send(account, store, collection, key, batchId, sync!.pendingData!);
    }
    final chunks = <List<pb.Row>>[[]];
    var size = 0;
    for (final row in await store.outboxRows(collection)) {
      final rowSize = row.writeToBuffer().length + 8;
      if (size + rowSize > _maxBatch && chunks.last.isNotEmpty) {
        chunks.add([]);
        size = 0;
      }
      // shortcut: a single row over the limit (a huge field) fails with 413
      // and blocks this collection's push; split such rows if they happen.
      chunks.last.add(row);
      size += rowSize;
    }
    _grow(chunks.where((c) => c.isNotEmpty).length);
    for (final chunk in chunks) {
      if (chunk.isEmpty) continue;
      final batchId = const Uuid().v4();
      final data = await seal(
        key,
        pb.SyncBatch(rows: chunk).writeToBuffer(),
        batchContext('$collection', batchId),
      );
      await store.setPending(collection, batchId, data);
      await _send(account, store, collection, key, batchId, data);
    }
  }

  Future<void> _send(
    SyncAccountNotifier account,
    SyncStore store,
    CollectionId collection,
    Uint8List key,
    String batchId,
    Uint8List data,
  ) async {
    final seq = await account.authed(
      (api, access) => api.push(access, '$collection', batchId, data),
    );
    // Nobody pushed in between: no need to pull this batch back.
    await store.advance(collection, seq);
    final sent = pb.SyncBatch.fromBuffer(
      await open(key, data, batchContext('$collection', batchId)),
    );
    await store.clearPushed(sent.rows);
    await store.setPending(collection, null, null);
    _step();
  }
}

/// [bytes] cut into pieces of [size], the last one shorter; one empty piece
/// for no bytes, so an empty file still has a chunk.
Stream<Uint8List> _pieces(Stream<List<int>> bytes, int size) async* {
  final buffer = BytesBuilder(copy: false);
  var any = false;
  await for (final chunk in bytes) {
    var offset = 0;
    while (offset < chunk.length) {
      final take = min(size - buffer.length, chunk.length - offset);
      buffer.add(chunk.sublist(offset, offset + take));
      offset += take;
      if (buffer.length == size) {
        any = true;
        yield buffer.takeBytes();
      }
    }
  }
  if (buffer.isNotEmpty || !any) yield buffer.takeBytes();
}
