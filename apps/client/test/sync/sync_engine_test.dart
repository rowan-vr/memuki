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
              Collection(id: key, seq: Int64(value.length)),
          ],
        ),
      ),
      ('PUT', _) when path.endsWith('/key') => proto(
        CollectionKey(
          wrappedKey: keys.putIfAbsent(
            id!,
            () => CollectionKey.fromBuffer(request.bodyBytes).wrappedKey,
          ),
        ),
      ),
      ('POST', _) when path.endsWith('/batches') => _push(id!, request),
      ('GET', _) when path.endsWith('/batches') => switch (batches[id]) {
        null => http.Response('no such collection', 404),
        final list => () {
          final after = int.parse(request.url.queryParameters['after']!);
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
}
