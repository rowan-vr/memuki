import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/services/storage_usage_service.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/repositories/media_repository.dart';
import 'package:path/path.dart' as p;

import '../helpers/test_database.dart';

void main() {
  late Directory support;
  late Repositories repos;
  late MediaRepository media;
  late StorageUsageService service;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('memuki-storage');
    addTearDown(() => support.delete(recursive: true));
    repos = Repositories(openTestDatabase());
    media = MediaRepository(
      repos.db,
      await IoMediaStore.open(Directory(p.join(support.path, 'media'))),
    );
    service = StorageUsageService(repos.db, media, () async => support);
  });

  Stream<List<int>> bytes(int n, [int seed = 0]) =>
      Stream.value(List.filled(n, seed));

  test('measures the database, media, and leftover copies', () async {
    await File(p.join(support.path, 'memuki.sqlite')).writeAsBytes([1, 2, 3]);
    await File(p.join(support.path, 'memuki.sqlite-wal')).writeAsBytes([4]);
    await File(p.join(support.path, 'memuki-v13-1796794305509.sqlite'))
        .writeAsBytes(List.filled(10, 0));
    final restore = Directory(p.join(support.path, 'before-restore-1'));
    await File(p.join(restore.path, 'memuki.sqlite')).create(recursive: true);
    await File(p.join(restore.path, 'memuki.sqlite')).writeAsBytes([0, 0]);
    await File(p.join(support.path, 'shared_preferences.json')).create();
    final seeded = await repos.seedCollection();
    await media.addMedia(seeded.id, bytes(5), name: 'a.png');

    final usage = await service.usage();
    expect(usage.databaseBytes, 4);
    expect(usage.mediaBytes, 5);
    expect(usage.leftovers, hasLength(2));
    expect(usage.leftoverBytes, 12);

    await service.removeLeftovers(usage.leftovers);
    // Removing again (a second press) is not an error.
    await service.removeLeftovers(usage.leftovers);
    final after = await service.usage();
    expect(after.leftovers, isEmpty);
    expect(await restore.exists(), isFalse);
  });

  test(
    'splits media by deck, marks shared files, and finds unused ones',
    () async {
      final seeded = await repos.seedCollection();
      final verbs = await seeded.addDeck('Verbs');
      final gone = await seeded.addDeck('Gone');
      await media.addMedia(seeded.id, bytes(100, 1), name: 'shared.mp3');
      await media.addMedia(seeded.id, bytes(10, 2), name: 'own.png');
      await media.addMedia(seeded.id, bytes(7, 3), name: 'template.png');
      final orphan = await media.addMedia(
        seeded.id,
        bytes(3, 4),
        name: 'x.mp3',
      );
      final deleted = await media.addMedia(
        seeded.id,
        bytes(50, 5),
        name: 'd.mp3',
      );
      await seeded.addNote('{audio shared.mp3}');
      await seeded.addNote(
        '{audio shared.mp3} {image own.png}',
        deckId: verbs.id,
      );
      await seeded.addNote('{audio d.mp3}', deckId: gone.id);
      final type = seeded.noteType;
      await repos.noteTypes.updateNoteType(
        type.copyWith(
          templates: [
            for (final t in type.templates)
              t.copyWith(source: '${t.source}\n{image template.png}'),
          ],
        ),
      );
      await repos.collections.deleteDeck(gone.id);

      final c = (await service.usage()).collections.single;
      expect(c.files, 5);
      expect(c.bytes, 170);
      expect(
        [for (final d in c.decks) (d.name, d.bytes, d.files, d.shared)],
        [('Verbs', 110, 2, true), (seeded.deck.name, 100, 1, true)],
      );
      // The deleted deck's media counts as unused; the template's doesn't.
      expect(c.unused.toSet(), {orphan.hash, deleted.hash});
      expect(c.unusedBytes, 53);
      expect(await service.unusedMedia(seeded.id), {orphan.hash, deleted.hash});

      expect(await service.deleteUnused(seeded.id), 2);
      final file = File(
        p.join(support.path, 'media', '${seeded.id}', deleted.hash.value),
      );
      expect(await file.exists(), isFalse);
      final after = (await service.usage()).collections.single;
      expect(after.unused, isEmpty);
      expect(after.files, 3);
    },
  );
}
