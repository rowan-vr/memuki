import 'dart:convert';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:http_parser/http_parser.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/services/providers.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/providers.dart';
import 'package:memuki/storage/repositories/media_repository.dart';
import 'package:memuki/storage/sync/sync_store.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/accounts.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/batches.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/keys.pb.dart';
import 'package:memuki/sync/sync_account.dart';
import 'package:memuki/sync/sync_engine.dart';
import 'package:memuki/sync/sync_keys.dart';
import 'package:protobuf/protobuf.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../helpers/test_database.dart';

/// The sync server's batch store, in memory.
class BatchServer {
  final batches = <String, List<Batch>>{};
  final keys = <String, List<int>>{};
  final pushes = <String>[];

  /// Stores the next push but answers as if the connection dropped.
  var loseNextPushResponse = false;

  /// The account has encryption set up (for a device without the key).
  var slots = KeySlotList(slots: [KeySlot(kind: 'recovery')]);

  static const pageSize = 2;

  /// Reports the batches as large, so devices upload snapshots.
  var bigBatches = false;

  /// Answers snapshot commits as if another device's got there first.
  var staleCommits = false;

  final snapshots = <String, Snapshot>{};
  final chunks = <String, Map<int, List<int>>>{};

  /// Batches up to here were replaced by the collection's snapshot.
  final compacted = <String, int>{};
  final epochs = <String, int>{};
  var _nextEpoch = 1;

  /// Media chunks per collection and object, and the chunk count of the
  /// committed ones.
  final media = <String, Map<String, Map<int, List<int>>>>{};
  final committed = <String, Map<String, int>>{};
  final mediaPuts = <String>[];

  /// Fails the next upload of this chunk index, as if the connection dropped.
  int? failMediaChunk;

  /// Deletes [collection] from the server, like the account page does.
  void delete(String collection) {
    for (final m in [batches, keys, snapshots, compacted, epochs, media]) {
      m.remove(collection);
    }
    committed.remove(collection);
  }

  http.Response? _media(http.Request request, String collection) {
    final match = RegExp(r'/media(?:/([0-9a-f]+))?(?:/(\d+))?$')
        .firstMatch(request.url.path);
    if (match == null) return null;
    final object = match.group(1);
    final index = int.tryParse(match.group(2) ?? '');
    final objects = media.putIfAbsent(collection, () => {});
    final done = committed.putIfAbsent(collection, () => {});
    http.Response proto(GeneratedMessage m) =>
        http.Response.bytes(m.writeToBuffer(), 200);
    MediaObject describe(String id) => MediaObject(
      id: id,
      chunks: done[id] ?? 0,
      committed: done.containsKey(id),
      staged: done.containsKey(id) ? null : objects[id]?.keys,
    );
    return switch ((request.method, object, index)) {
      ('GET', null, _) => proto(
        MediaList(
          objects: [
            for (final id in {
              ...done.keys,
              if (request.url.queryParameters['staged'] == '1') ...objects.keys,
            })
              describe(id),
          ],
        ),
      ),
      ('GET', final o?, null) =>
        objects.containsKey(o)
            ? proto(describe(o))
            : http.Response('no such media file', 404),
      ('PUT', final o?, final i?) => () {
        if (failMediaChunk == i) {
          failMediaChunk = null;
          return http.Response('connection reset', 502);
        }
        mediaPuts.add('$o/$i');
        if (!done.containsKey(o)) {
          (objects[o] ??= {})[i] = request.bodyBytes;
        }
        return http.Response('', 204);
      }(),
      ('POST', final o?, null) => () {
        final chunks = MediaCommit.fromBuffer(request.bodyBytes).chunks;
        if (objects[o]?.length != chunks) {
          return http.Response('incomplete', 409);
        }
        done[o] = chunks;
        return http.Response('', 204);
      }(),
      ('GET', final o?, final i?) => switch (objects[o]?[i]) {
        final data? when done.containsKey(o) => http.Response.bytes(data, 200),
        _ => http.Response('no such chunk', 404),
      },
      ('DELETE', final o?, null) =>
        objects.remove(o) != null && done.remove(o) != null
            ? http.Response('', 204)
            : http.Response('no such media file', 404),
      _ => http.Response('not found', 404),
    };
  }

  Future<http.Response> handle(http.Request request) async {
    http.Response proto(GeneratedMessage m) =>
        http.Response.bytes(m.writeToBuffer(), 200);
    final path = request.url.path;
    final collection = RegExp(r'^/v1/collections/([^/]+)/').firstMatch(path);
    final id = collection?.group(1);
    if (id != null && path.contains('/media')) {
      if (_media(request, id) case final response?) return response;
    }
    final deleted = RegExp(r'^/v1/collections/([^/]+)$').firstMatch(path);
    if (request.method == 'DELETE' && deleted != null) {
      final gone = !batches.containsKey(deleted.group(1));
      delete(deleted.group(1)!);
      return http.Response('', gone ? 404 : 204);
    }
    return switch ((request.method, path)) {
      ('POST', '/v1/auth/refresh') => proto(
        Session(
          accessToken: 'access',
          accessExpiresAt: Timestamp.fromDateTime(
            DateTime.now().add(const Duration(minutes: 5)),
          ),
          refreshToken: 'refresh',
          accountId: 'account',
          deviceId: 'device',
        ),
      ),
      ('GET', '/v1/keys') => proto(slots),
      ('GET', '/v1/collections') => proto(
        CollectionList(
          collections: [
            for (final MapEntry(:key, :value) in batches.entries)
              Collection(
                id: key,
                seq: Int64(value.length),
                bytes: Int64(
                  (snapshots[key]?.bytes.toInt() ?? 0) +
                      (bigBatches && value.length > (compacted[key] ?? 0)
                          ? 6 << 20
                          : 0),
                ),
                snapshotSeq: snapshots[key]?.seq,
                snapshotBytes: snapshots[key]?.bytes,
                epoch: Int64(epochs.putIfAbsent(key, () => _nextEpoch++)),
                mediaBytes: Int64(
                  [
                    for (final o in (media[key] ?? {}).values)
                      for (final c in o.values) c.length,
                  ].fold(0, (a, b) => a + b),
                ),
              ),
          ],
        ),
      ),
      ('PUT', _) when path.endsWith('/key') => proto(
        // Setting a key claims the collection, as on the server.
        CollectionKey(
          wrappedKey: keys.putIfAbsent(id!, () {
            batches.putIfAbsent(id, () => []);
            return CollectionKey.fromBuffer(request.bodyBytes).wrappedKey;
          }),
        ),
      ),
      ('POST', _) when path.endsWith('/batches') => _push(id!, request),
      ('PUT', _) when path.contains('/snapshot/') => () {
        final [..., upload, index] = path.split('/');
        (chunks[upload] ??= {})[int.parse(index)] = request.bodyBytes;
        return http.Response('', 204);
      }(),
      ('POST', _) when path.endsWith('/snapshot') => _commit(id!, request),
      ('GET', _) when path.endsWith('/snapshot') => switch (snapshots[id]) {
        null => http.Response('no snapshot', 404),
        final snap => proto(snap),
      },
      ('GET', _) when path.contains('/snapshot/') => () {
        final [..., upload, index] = path.split('/');
        return http.Response.bytes(chunks[upload]![int.parse(index)]!, 200);
      }(),
      ('GET', _) when path.endsWith('/batches') => switch (batches[id]) {
        null => http.Response('no such collection', 404),
        final list => () {
          final after = int.parse(request.url.queryParameters['after']!);
          if (after < (compacted[id] ?? 0)) {
            return http.Response('replaced by a snapshot', 410);
          }
          final rest = list.skip(after).toList();
          return proto(
            BatchPage(
              batches: rest.take(pageSize),
              more: rest.length > pageSize,
            ),
          );
        }(),
      },
      _ => http.Response('not found', 404),
    };
  }

  http.Response _commit(String collection, http.Request request) {
    final commit = SnapshotCommit.fromBuffer(request.bodyBytes);
    final parts = chunks[commit.uploadId] ?? {};
    if (staleCommits || parts.length != commit.chunks) {
      return http.Response('snapshot incomplete or out of date', 409);
    }
    compacted[collection] = commit.seq.toInt();
    snapshots[collection] = Snapshot(
      uploadId: commit.uploadId,
      seq: commit.seq,
      chunks: commit.chunks,
      bytes: Int64(parts.values.fold(0, (a, b) => a + b.length)),
    );
    return http.Response('', 204);
  }

  http.Response _push(String collection, http.Request request) {
    final push = PushRequest.fromBuffer(request.bodyBytes);
    pushes.add(push.batchId);
    final list = batches.putIfAbsent(collection, () => []);
    var seq = list.indexWhere((b) => b.batchId == push.batchId) + 1;
    if (seq == 0) {
      list.add(
        Batch(
          seq: Int64(list.length + 1),
          batchId: push.batchId,
          data: push.data,
        ),
      );
      seq = list.length;
    }
    if (loseNextPushResponse) {
      loseNextPushResponse = false;
      return http.Response('connection reset', 502);
    }
    return http.Response.bytes(
      PushResponse(seq: Int64(seq)).writeToBuffer(),
      200,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BatchServer server;

  setUp(() {
    server = BatchServer();
    // Both devices are unlocked with the account's data key.
    FlutterSecureStorage.setMockInitialValues({
      'sync.refreshToken': 'refresh',
      'sync.dataKey': base64.encode(newKey()),
    });
  });

  /// A signed-in device with its own database and media folder.
  Future<
    ({
      ProviderContainer container,
      Repositories repos,
      IoMediaStore files,
      MediaRepository media,
    })
  >
  device(String id, {Duration? serverAhead}) async {
    final repos = Repositories(openTestDatabase());
    final temp = await Directory.systemTemp.createTemp('memuki-sync-$id');
    addTearDown(() => temp.delete(recursive: true));
    final files = await IoMediaStore.open(temp);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(repos.db),
        mediaStoreProvider.overrideWithValue(files),
        devicePreferencesProvider.overrideWithValue(
          MemoryDevicePreferences({
            'sync.server': 'https://sync.test',
            'sync.account': 'account',
            'sync.device': id,
          }),
        ),
        syncHttpClientProvider.overrideWithValue(
          MockClient((request) async {
            final response = await server.handle(request);
            if (serverAhead == null) return response;
            // The server's clock, [serverAhead] of this device's.
            return http.Response.bytes(
              response.bodyBytes,
              response.statusCode,
              headers: {
                ...response.headers,
                'date': formatHttpDate(DateTime.now().add(serverAhead)),
              },
            );
          }),
        ),
      ],
    );
    addTearDown(container.dispose);
    return (
      container: container,
      repos: repos,
      files: files,
      media: MediaRepository(repos.db, files),
    );
  }

  Future<void> sync(ProviderContainer container) =>
      container.read(syncEngineProvider.notifier).syncNow();

  test('a device pushes; another pulls it all and replaces its own empty '
      'starting collection', () async {
    final a = await device('a');
    final seeded = await a.repos.seedCollection();
    final notes = [for (var i = 0; i < 5; i++) await seeded.addNote('n$i')];
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.batches[seeded.id], isNotEmpty);
    expect(await SyncStore(a.repos.db).outboxRows(seeded.id), isEmpty);

    final b = await device('b');
    final starting = await b.repos.seedCollection(name: 'Mine');
    final phases = <SyncPhase>[];
    b.container.listen(syncEngineProvider, (_, s) => phases.add(s.phase));
    await sync(b.container);

    final store = SyncStore(b.repos.db);
    expect(b.container.read(syncEngineProvider).error, isNull);
    expect(await store.collections(), [seeded.id]);
    expect(await store.collections(), isNot(contains(starting.id)));
    for (final (note, card) in notes) {
      expect((await b.repos.notes.note(note.id))?.fields, note.fields);
      expect(await b.repos.cards.schedulingState(card.id), isNotNull);
    }
    expect(await store.cardsWithoutState(), isEmpty);
    expect(
      phases,
      containsAllInOrder([
        SyncPhase.checking,
        SyncPhase.downloading,
        SyncPhase.scheduling,
      ]),
    );
    // B pushed nothing back: what it pulled isn't its change.
    expect(server.batches[seeded.id], hasLength(1));
  });

  test(
    "a device's own starting collection, synced while it was alone, goes "
    'from the server and every device once another collection has notes',
    () async {
      final a = await device('a');
      final starting = await a.repos.seedCollection(name: 'Mine');
      await a.container
          .read(devicePreferencesProvider)
          .setString(starterCollectionKey, starting.id.value);
      await sync(a.container);
      expect(server.batches[starting.id], isNotEmpty);

      final b = await device('b');
      final seeded = await b.repos.seedCollection();
      await seeded.addNote('from b');
      await sync(b.container);
      expect(await SyncStore(b.repos.db).collections(), hasLength(2));

      await sync(a.container);
      expect(a.container.read(syncEngineProvider).error, isNull);
      expect(await SyncStore(a.repos.db).collections(), [seeded.id]);
      expect(server.batches, isNot(contains('${starting.id}')));
      expect(
        a.container
            .read(devicePreferencesProvider)
            .getString(starterCollectionKey),
        isEmpty,
      );

      // B removes its empty copy instead of keeping it unsynced.
      await sync(b.container);
      expect(await SyncStore(b.repos.db).collections(), [seeded.id]);
      expect(b.container.read(unsyncedCollectionsProvider), isEmpty);
    },
  );

  test('a starting collection with notes stays, as any other', () async {
    final a = await device('a');
    final starting = await a.repos.seedCollection(name: 'Mine');
    await starting.addNote('mine');
    await a.container
        .read(devicePreferencesProvider)
        .setString(starterCollectionKey, starting.id.value);
    final b = await device('b');
    final seeded = await b.repos.seedCollection();
    await seeded.addNote('from b');
    await sync(b.container);

    await sync(a.container);
    expect(await SyncStore(a.repos.db).collections(), hasLength(2));
    expect(
      a.container
          .read(devicePreferencesProvider)
          .getString(starterCollectionKey),
      isEmpty,
    );
  });

  test('changes on each device reach the other', () async {
    final a = await device('a');
    final seeded = await a.repos.seedCollection();
    final (note, _) = await seeded.addNote('from a');
    await sync(a.container);
    final b = await device('b');
    await sync(b.container);

    final field = seeded.noteType.fields.first.id;
    await b.repos.notes.updateNote(note.copyWith(fields: {field: 'from b'}));
    await sync(b.container);
    await sync(a.container);

    expect((await a.repos.notes.note(note.id))!.fields[field], 'from b');
    expect(await SyncStore(a.repos.db).outboxRows(seeded.id), isEmpty);
  });

  group('conflicts', () {
    test('a device with a clock hours fast is corrected and warned, and its '
        'edit loses to one made before it in real time', () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      final (note, _) = await seeded.addNote('start');
      await sync(a.container);
      // B's clock is two hours fast.
      final b = await device('b', serverAhead: const Duration(hours: -2));
      await sync(b.container);
      expect(b.container.read(syncEngineProvider).clockWrong, isTrue);
      expect(a.container.read(syncEngineProvider).clockWrong, isFalse);
      expect(b.repos.db.clock.offset.inMinutes, closeTo(-120, 1));

      final field = seeded.noteType.fields.first.id;
      await a.repos.notes.updateNote(note.copyWith(fields: {field: 'from a'}));
      // Made after A's on this machine, but two hours earlier by the server.
      await b.repos.notes.updateNote(note.copyWith(fields: {field: 'from b'}));
      await sync(a.container);
      await sync(b.container);
      await sync(a.container);

      for (final d in [a, b]) {
        expect((await d.repos.notes.note(note.id))!.fields[field], 'from a');
      }
    });

    test('two devices edit the same note offline: each field keeps its '
        'latest value on both', () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      final (note, _) = await seeded.addNote('start');
      await sync(a.container);
      final b = await device('b');
      await sync(b.container);

      final [front, back] = seeded.noteType.fields.map((f) => f.id).toList();
      await a.repos.notes.updateNote(
        note.copyWith(fields: {front: 'a front', back: 'a back'}),
      );
      await b.repos.notes.updateNote(
        note.copyWith(fields: {front: 'start', back: 'b back'}),
      );
      await sync(a.container);
      await sync(b.container);
      await sync(a.container);

      for (final d in [a, b]) {
        final fields = (await d.repos.notes.note(note.id))!.fields;
        expect(fields[front], 'a front');
        expect(fields[back], 'b back');
      }
    });

    test('two devices review the same card offline: both reviews are kept '
        'and both devices schedule it the same', () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      final (_, card) = await seeded.addNote('猫');
      await sync(a.container);
      final b = await device('b');
      await sync(b.container);

      await a.container.read(reviewServiceProvider).review(card.id, Grade.good);
      await b.container
          .read(reviewServiceProvider)
          .review(card.id, Grade.again);
      await sync(a.container);
      await sync(b.container);
      await sync(a.container);

      for (final d in [a, b]) {
        expect(await d.repos.reviews.history(card.id), hasLength(2));
      }
      expect(
        await a.repos.cards.schedulingState(card.id),
        await b.repos.cards.schedulingState(card.id),
      );
    });

    test(
      'tags created on two devices with the same name end up as one',
      () async {
        final a = await device('a');
        final seeded = await a.repos.seedCollection();
        final (note, _) = await seeded.addNote('猫');
        await sync(a.container);
        final b = await device('b');
        await sync(b.container);

        final mine = await seeded.addTag('Kanji');
        await a.repos.notes.addTagToNotes([note.id], mine.id);
        final theirs = Tag(
          id: TagId.generate(),
          collectionId: seeded.id,
          name: 'kanji',
        );
        await b.repos.tags.createTag(theirs);
        await sync(a.container);
        await sync(b.container);
        await sync(a.container);

        for (final d in [a, b]) {
          final tags = await d.repos.tags.tags(seeded.id);
          expect(tags, hasLength(1));
          expect((await d.repos.notes.tagsOfNotes([note.id]))[note.id], {
            tags.single.id,
          });
        }
      },
    );
  });

  test(
    'a push whose answer was lost is sent again as the same batch',
    () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      await seeded.addNote('hello');
      server.loseNextPushResponse = true;

      await sync(a.container);
      expect(a.container.read(syncEngineProvider).error, isNotNull);
      expect(
        (await SyncStore(a.repos.db).state(seeded.id))?.pendingBatchId,
        isNotNull,
      );

      await sync(a.container);
      expect(a.container.read(syncEngineProvider).error, isNull);
      expect(server.pushes, hasLength(2));
      expect(server.pushes.toSet(), hasLength(1));
      expect(server.batches[seeded.id], hasLength(1));
      expect(await SyncStore(a.repos.db).outboxRows(seeded.id), isEmpty);
    },
  );

  test('a locked device waits without syncing', () async {
    FlutterSecureStorage.setMockInitialValues({'sync.refreshToken': 'r'});
    final a = await device('a');
    await a.repos.seedCollection();

    await sync(a.container);

    expect(a.container.read(syncEngineProvider).error, isA<SyncLocked>());
    expect(server.pushes, isEmpty);
  });

  test('shows local changes waiting to be pushed', () async {
    final a = await device('a');
    final seeded = await a.repos.seedCollection();
    await sync(a.container);
    await pumpEventQueue();
    expect(a.container.read(syncEngineProvider).outgoing, isFalse);
    expect(a.container.read(syncEngineProvider).lastSynced, isNotNull);

    // Pushed 30 s after the last change; until then it waits.
    await seeded.addNote('later');
    await pumpEventQueue();
    expect(a.container.read(syncEngineProvider).outgoing, isTrue);
    expect(a.container.read(syncEngineProvider).pending, isTrue);
  });

  test('pushes waiting changes when the app leaves the screen, and catches '
      'up when it comes back', () async {
    final binding = TestWidgetsFlutterBinding.instance
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    final a = await device('a');
    final seeded = await a.repos.seedCollection();
    final (note, _) = await seeded.addNote('from a');
    await sync(a.container);
    final b = await device('b');
    await sync(b.container);
    await pumpEventQueue();

    // Waits 30 s after a change, unless the app is leaving.
    final pushed = server.pushes.length;
    await seeded.addNote('later');
    await pumpEventQueue();
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await _eventually(
      () async => !a.container.read(syncEngineProvider).outgoing,
    );
    expect(server.pushes.length, greaterThan(pushed));

    // Back on screen, it pulls without waiting for the minute check.
    final field = seeded.noteType.fields.first.id;
    await b.repos.notes.updateNote(note.copyWith(fields: {field: 'from b'}));
    await sync(b.container);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _eventually(
      () async =>
          (await a.repos.notes.note(note.id))!.fields[field] == 'from b',
    );
  });

  test('a device uploads a snapshot once its batches grow large, and a new '
      'device starts from it', () async {
    server.bigBatches = true;
    final a = await device('a');
    final seeded = await a.repos.seedCollection();
    final notes = [for (var i = 0; i < 3; i++) await seeded.addNote('n$i')];
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.compacted['${seeded.id}'], 1);
    final later = await seeded.addNote('after the snapshot');
    await sync(a.container);
    expect(server.compacted['${seeded.id}'], 2);

    final b = await device('b');
    await sync(b.container);
    expect(b.container.read(syncEngineProvider).error, isNull);
    for (final (note, card) in [...notes, later]) {
      expect((await b.repos.notes.note(note.id))?.fields, note.fields);
      expect(await b.repos.cards.schedulingState(card.id), isNotNull);
    }
    expect((await SyncStore(b.repos.db).state(seeded.id))?.lastSeq, 2);
    expect(server.batches['${seeded.id}'], hasLength(2));
  });

  test('a snapshot another device beat is dropped without an error', () async {
    server
      ..bigBatches = true
      ..staleCommits = true;
    final a = await device('a');
    final seeded = await a.repos.seedCollection();
    await seeded.addNote('hello');
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.snapshots, isEmpty);
  });

  test('a collection deleted from the server stops syncing on every device, '
      'and syncs again when asked', () async {
    final a = await device('a');
    final seeded = await a.repos.seedCollection();
    final (first, _) = await seeded.addNote('first');
    await sync(a.container);
    final b = await device('b');
    await sync(b.container);

    await a.container
        .read(unsyncedCollectionsProvider.notifier)
        .deleteFromServer(seeded.id);
    expect(server.batches['${seeded.id}'], isNull);
    await seeded.addNote('only on a');
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.batches['${seeded.id}'], isNull);

    // B finds it gone and stops too, keeping its copy.
    await sync(b.container);
    expect(b.container.read(unsyncedCollectionsProvider), {seeded.id});
    expect(server.batches['${seeded.id}'], isNull);
    expect((await b.repos.notes.note(first.id))?.fields, first.fields);
    // Kept across restarts, in the device's preferences.
    final prefs = b.container.read(devicePreferencesProvider);
    expect(prefs.getString('sync.unsynced'), '${seeded.id}');

    // A syncs it again: all of it goes up; B can sync it again too.
    await a.container
        .read(unsyncedCollectionsProvider.notifier)
        .resume(seeded.id);
    await sync(a.container);
    expect(a.container.read(unsyncedCollectionsProvider), isEmpty);
    final (late, _) = await seeded.addNote('late');
    await sync(a.container);
    await b.container
        .read(unsyncedCollectionsProvider.notifier)
        .resume(seeded.id);
    await sync(b.container);
    expect(b.container.read(syncEngineProvider).error, isNull);
    expect((await b.repos.notes.note(late.id))?.fields, late.fields);
  });

  test(
    'deleting a collection the server no longer has is not an error',
    () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      await a.container
          .read(unsyncedCollectionsProvider.notifier)
          .deleteFromServer(seeded.id);
      expect(a.container.read(unsyncedCollectionsProvider), {seeded.id});
    },
  );

  group('media', () {
    Stream<List<int>> bytes(int length, [int seed = 0]) =>
        Stream.value(List.generate(length, (i) => (i * 7 + seed) % 256));

    Future<List<int>> read(IoMediaStore files, CollectionId c, ContentHash h) =>
        files.read(c, h).expand((b) => b).toList();

    test(
      'files go up encrypted, in chunks, and come down on another device',
      () async {
        final a = await device('a');
        final seeded = await a.repos.seedCollection();
        // Over one chunk, so it is split; and an empty one.
        final big = await a.media.addMedia(
          seeded.id,
          bytes(1536 * 1024),
          name: 'big.mp3',
        );
        final empty = await a.media.addMedia(
          seeded.id,
          bytes(0),
          name: 'empty.png',
        );
        await seeded.addNote('{audio big.mp3} {image empty.png}');
        await sync(a.container);
        expect(a.container.read(syncEngineProvider).error, isNull);
        final objects = server.committed['${seeded.id}']!;
        expect(objects.values.toSet(), {2, 1});
        // The server sees neither the bytes nor the hash.
        for (final MapEntry(:key, :value)
            in server.media['${seeded.id}']!.entries) {
          expect(key, isNot(big.hash.value));
          expect(value[0]!.take(4), isNot([0, 7, 14, 21]));
        }

        final b = await device('b');
        await sync(b.container);
        expect(b.container.read(syncEngineProvider).error, isNull);
        expect(
          await read(b.files, seeded.id, big.hash),
          await read(a.files, seeded.id, big.hash),
        );
        expect(await b.files.contains(seeded.id, empty.hash), isTrue);

        // Nothing moves once both have everything.
        final puts = server.mediaPuts.length;
        await sync(a.container);
        await sync(b.container);
        expect(server.mediaPuts, hasLength(puts));
      },
    );

    test(
      'an interrupted upload resumes with the chunks the server lacks',
      () async {
        final a = await device('a');
        final seeded = await a.repos.seedCollection();
        await a.media.addMedia(seeded.id, bytes(2100 * 1024), name: 'a.mp3');
        await seeded.addNote('{audio a.mp3}');
        server.failMediaChunk = 2;
        await sync(a.container);
        // The data is synced; the file waits for the next sync.
        expect(a.container.read(syncEngineProvider).error, isNull);
        expect(server.committed['${seeded.id}'], isEmpty);
        final sent = server.mediaPuts.map((p) => p.split('/').last).toList();
        expect(sent, ['0', '1']);

        await sync(a.container);
        final resent = server.mediaPuts.skip(2).map((p) => p.split('/').last);
        expect(resent, ['2']);
        expect(server.committed['${seeded.id}']!.values, [3]);
      },
    );

    test('media no note uses any more leaves the server, stays on the device, '
        'and comes back when a note uses it again', () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      final gone = await seeded.addDeck('Gone');
      final asset = await a.media.addMedia(
        seeded.id,
        bytes(100),
        name: 'x.mp3',
      );
      await seeded.addNote('{audio x.mp3}', deckId: gone.id);
      await sync(a.container);
      expect(server.committed['${seeded.id}'], hasLength(1));
      final b = await device('b');
      await sync(b.container);

      await a.repos.collections.deleteDeck(gone.id);
      await sync(a.container);
      expect(server.committed['${seeded.id}'], isEmpty);
      expect(await a.files.contains(seeded.id, asset.hash), isTrue);
      // B agrees: it neither uploads it again nor fails.
      await sync(b.container);
      expect(server.committed['${seeded.id}'], isEmpty);
      expect(b.container.read(syncEngineProvider).error, isNull);

      await seeded.addNote('{audio x.mp3}');
      await sync(a.container);
      expect(server.committed['${seeded.id}'], hasLength(1));
    });

    test("a deleted file's server copy is deleted", () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      final asset = await a.media.addMedia(seeded.id, bytes(10), name: 'x.png');
      await seeded.addNote('{image x.png}');
      await sync(a.container);
      expect(server.committed['${seeded.id}'], hasLength(1));
      await a.media.deleteMedia(seeded.id, asset.hash);
      await sync(a.container);
      expect(server.committed['${seeded.id}'], isEmpty);
    });

    test('a file that fails to download is tried again next sync', () async {
      final a = await device('a');
      final seeded = await a.repos.seedCollection();
      final asset = await a.media.addMedia(seeded.id, bytes(10), name: 'x.png');
      await seeded.addNote('{image x.png}');
      await sync(a.container);
      final b = await device('b');
      // Damaged on the server: it can't be opened.
      final chunks = server.media['${seeded.id}']!.values.single;
      final good = chunks[0]!;
      chunks[0] = [...good]..last ^= 1;
      await sync(b.container);
      expect(b.container.read(syncEngineProvider).error, isNull);
      expect(await b.files.contains(seeded.id, asset.hash), isFalse);
      chunks[0] = good;
      await sync(b.container);
      expect(await b.files.contains(seeded.id, asset.hash), isTrue);
    });
  });
}

/// Waits up to a second for [done], which the engine reaches on its own.
Future<void> _eventually(Future<bool> Function() done) async {
  for (var i = 0; i < 100; i++) {
    if (await done()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('timed out');
}
