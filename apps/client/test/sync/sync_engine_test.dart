import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/providers.dart';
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

  /// Deletes [collection] from the server, like the account page does.
  void delete(String collection) {
    for (final m in [batches, keys, snapshots, compacted, epochs]) {
      m.remove(collection);
    }
  }

  Future<http.Response> handle(http.Request request) async {
    http.Response proto(GeneratedMessage m) =>
        http.Response.bytes(m.writeToBuffer(), 200);
    final path = request.url.path;
    final collection = RegExp(r'^/v1/collections/([^/]+)/').firstMatch(path);
    final id = collection?.group(1);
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

  /// A signed-in device with its own database.
  ({ProviderContainer container, Repositories repos}) device(String id) {
    final repos = Repositories(openTestDatabase());
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(repos.db),
        devicePreferencesProvider.overrideWithValue(
          MemoryDevicePreferences({
            'sync.server': 'https://sync.test',
            'sync.account': 'account',
            'sync.device': id,
          }),
        ),
        syncHttpClientProvider.overrideWithValue(MockClient(server.handle)),
      ],
    );
    addTearDown(container.dispose);
    return (container: container, repos: repos);
  }

  Future<void> sync(ProviderContainer container) =>
      container.read(syncEngineProvider.notifier).syncNow();

  test('a device pushes; another pulls it all and replaces its own empty '
      'starting collection', () async {
    final a = device('a');
    final seeded = await a.repos.seedCollection();
    final notes = [for (var i = 0; i < 5; i++) await seeded.addNote('n$i')];
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.batches[seeded.id], isNotEmpty);
    expect(await SyncStore(a.repos.db).outboxRows(seeded.id), isEmpty);

    final b = device('b');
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

  test('changes on each device reach the other', () async {
    final a = device('a');
    final seeded = await a.repos.seedCollection();
    final (note, _) = await seeded.addNote('from a');
    await sync(a.container);
    final b = device('b');
    await sync(b.container);

    final field = seeded.noteType.fields.first.id;
    await b.repos.notes.updateNote(note.copyWith(fields: {field: 'from b'}));
    await sync(b.container);
    await sync(a.container);

    expect((await a.repos.notes.note(note.id))!.fields[field], 'from b');
    expect(await SyncStore(a.repos.db).outboxRows(seeded.id), isEmpty);
  });

  test(
    'a push whose answer was lost is sent again as the same batch',
    () async {
      final a = device('a');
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
    final a = device('a');
    await a.repos.seedCollection();

    await sync(a.container);

    expect(a.container.read(syncEngineProvider).error, isA<SyncLocked>());
    expect(server.pushes, isEmpty);
  });

  test('shows local changes waiting to be pushed', () async {
    final a = device('a');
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

  test('a device uploads a snapshot once its batches grow large, and a new '
      'device starts from it', () async {
    server.bigBatches = true;
    final a = device('a');
    final seeded = await a.repos.seedCollection();
    final notes = [for (var i = 0; i < 3; i++) await seeded.addNote('n$i')];
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.compacted['${seeded.id}'], 1);
    final later = await seeded.addNote('after the snapshot');
    await sync(a.container);
    expect(server.compacted['${seeded.id}'], 2);

    final b = device('b');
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
    final a = device('a');
    final seeded = await a.repos.seedCollection();
    await seeded.addNote('hello');
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.snapshots, isEmpty);
  });

  test('a collection deleted from the server is uploaded again, and other '
      'devices pull it all again', () async {
    final a = device('a');
    final seeded = await a.repos.seedCollection();
    final notes = [for (var i = 0; i < 3; i++) await seeded.addNote('n$i')];
    await sync(a.container);
    final b = device('b');
    await sync(b.container);
    final before = server.batches['${seeded.id}']!.length;

    server.delete('${seeded.id}');
    await sync(a.container);
    expect(a.container.read(syncEngineProvider).error, isNull);
    expect(server.batches['${seeded.id}'], isNotEmpty);
    // More pushes take the new copy past B's old sequence number.
    for (var i = 0; i < 4; i++) {
      await seeded.addNote('more $i');
      await sync(a.container);
    }
    expect(server.batches['${seeded.id}']!.length, greaterThan(before));
    // Nothing starts over a second time.
    final pushed = server.batches['${seeded.id}']!.length;
    await sync(a.container);
    expect(server.batches['${seeded.id}'], hasLength(pushed));

    final late = await seeded.addNote('late');
    await sync(a.container);
    await sync(b.container);
    expect(b.container.read(syncEngineProvider).error, isNull);
    for (final (note, _) in [...notes, late]) {
      expect((await b.repos.notes.note(note.id))?.fields, note.fields);
    }
    final settled = server.batches['${seeded.id}']!.length;
    await sync(b.container);
    await sync(a.container);
    expect(server.batches['${seeded.id}'], hasLength(settled));
  });
}
