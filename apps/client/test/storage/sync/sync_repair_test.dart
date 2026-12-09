import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/storage/converters.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/sync/sync_repair.dart';

import '../../helpers/test_database.dart';

/// A timestamp from another device, as rows pulled from it carry.
String _remote(int millis) =>
    '${millis.toRadixString(16).padLeft(12, '0')}-0000-00000000000000ff';

void main() {
  late MemukiDatabase db;
  late Repositories repos;
  late SeededCollection seeded;

  setUp(() async {
    db = openTestDatabase();
    repos = Repositories(db);
    seeded = await repos.seedCollection();
  });

  Future<void> sql(String statement, List<Object?> args) =>
      db.customStatement(statement, args);

  Future<Map<String, Uint8List?>> parents(String table) async => {
    for (final r
        in await db
            .customSelect(
              'SELECT name, parent_id FROM $table '
              'WHERE id IN (SELECT id FROM visible_$table)',
            )
            .get())
      r.read<String>('name'): r.read<Uint8List?>('parent_id'),
  };

  test('changes nothing when nothing clashes', () async {
    await seeded.addTag('Kanji');
    await seeded.addNote('猫');
    final outbox = await db.select(db.outbox).get();
    expect(await SyncRepair(db).run(seeded.id), isFalse);
    expect(await db.select(db.outbox).get(), outbox);
  });

  test('merges sibling tags with the same name into the oldest', () async {
    final mine = await seeded.addTag('Kanji');
    final other = await seeded.addTag('other');
    // The older ID survives; IDs made in the same millisecond can sort
    // either way.
    final keep = mine.id.toString().compareTo(other.id.toString()) < 0
        ? mine
        : other;
    final child = await seeded.addTag('Radicals', parentId: other.id);
    final (note, _) = await seeded.addNote('猫');
    await repos.notes.addTagToNotes([note.id], other.id);
    // Pulled: another device named its tag "KANJI".
    await sql('UPDATE tags SET name = ?1, hlc = ?2 WHERE id = ?3', [
      'KANJI',
      _remote(1),
      tagIdConverter.toSql(other.id),
    ]);

    expect(await SyncRepair(db).run(seeded.id), isTrue);

    expect(
      (await repos.tags.tags(seeded.id)).map((t) => t.name.toLowerCase()),
      unorderedEquals(['kanji', 'radicals']),
    );
    expect((await repos.tags.tag(child.id))!.parentId, keep.id);
    expect(
      (await repos.tags.tags(seeded.id)).map((t) => t.id),
      contains(keep.id),
    );
    expect((await repos.notes.tagsOfNotes([note.id]))[note.id], {keep.id});
    expect(await SyncRepair(db).run(seeded.id), isFalse);
  });

  test('merging moved tags merges their clashing children too', () async {
    final a = await seeded.addTag('Kanji');
    final b = await seeded.addTag('b');
    await seeded.addTag('N5', parentId: a.id);
    await seeded.addTag('N5', parentId: b.id);
    await sql('UPDATE tags SET name = ?1, hlc = ?2 WHERE id = ?3', [
      'Kanji',
      _remote(1),
      tagIdConverter.toSql(b.id),
    ]);

    await SyncRepair(db).run(seeded.id);

    expect(
      (await repos.tags.tags(seeded.id)).map((t) => t.name),
      unorderedEquals(['Kanji', 'N5']),
    );
  });

  test('renames fields and templates that share a name, and renumbers '
      'fields that share a position', () async {
    final [front, back] = seeded.noteType.fields;
    await sql(
      'UPDATE field_definitions SET name = ?1, position = 0, hlc = ?2 '
      'WHERE id = ?3',
      ['Front', _remote(1), fieldDefinitionIdConverter.toSql(back.id)],
    );

    expect(await SyncRepair(db).run(seeded.id), isTrue);

    final type = (await repos.noteTypes.noteType(seeded.noteType.id))!;
    // The older ID keeps the name and, with the tie broken by ID, comes
    // first.
    final older = front.id.toString().compareTo(back.id.toString()) < 0
        ? front.id
        : back.id;
    expect(type.fields.map((f) => f.name), ['Front', 'Front (2)']);
    expect(type.fields.first.id, older);
  });

  test('renames a clashing media file, and the notes its device wrote '
      'follow it', () async {
    final collection = collectionIdConverter.toSql(seeded.id);
    Uint8List hash(int n) => Uint8List.fromList(List.filled(32, n));
    await sql(
      'INSERT INTO media_assets (collection_id, hash, mime_type, size_bytes, '
      'original_name, hlc, deleted) VALUES '
      "(?1, ?2, 'image/jpeg', 1, 'cat.jpg', ?4, 0), "
      "(?1, ?3, 'image/jpeg', 1, 'cat.jpg', ?5, 0)",
      [
        collection,
        hash(1),
        hash(2),
        '000000000001-0000-${db.clock.node}',
        _remote(2),
      ],
    );
    final (mine, _) = await seeded.addNote('{image cat.jpg}');
    final (theirs, _) = await seeded.addNote('x');
    await sql(
      'UPDATE note_fields SET value = ?1, hlc = ?2 WHERE note_id = ?3',
      ['x {image cat.jpg}', _remote(3), noteIdConverter.toSql(theirs.id)],
    );

    expect(await SyncRepair(db).run(seeded.id), isTrue);

    final front = seeded.noteType.fields.first.id;
    expect((await repos.notes.note(mine.id))!.fields[front], '{image cat.jpg}');
    expect(
      (await repos.notes.note(theirs.id))!.fields[front],
      'x {image cat-2.jpg}',
    );
    final names = await db
        .customSelect('SELECT original_name FROM media_assets ORDER BY hash')
        .get();
    expect(names.map((r) => r.read<String>('original_name')), [
      'cat.jpg',
      'cat-2.jpg',
    ]);
  });

  test('breaks deck and tag cycles at the member changed last', () async {
    final a = await seeded.addDeck('A');
    final b = await seeded.addDeck('B', parentId: a.id);
    final x = await seeded.addTag('X');
    final y = await seeded.addTag('Y', parentId: x.id);
    // Pulled moves that close each cycle: A under B (changed last), and X
    // under Y with an old timestamp, so Y changed last there.
    await sql('UPDATE decks SET parent_id = ?1, hlc = ?2 WHERE id = ?3', [
      deckIdConverter.toSql(b.id),
      _remote(0xffffffffff00),
      deckIdConverter.toSql(a.id),
    ]);
    await sql('UPDATE tags SET parent_id = ?1, hlc = ?2 WHERE id = ?3', [
      tagIdConverter.toSql(y.id),
      _remote(1),
      tagIdConverter.toSql(x.id),
    ]);
    expect((await parents('decks')).keys, isNot(contains('A')));

    expect(await SyncRepair(db).run(seeded.id), isTrue);

    final decks = await parents('decks');
    expect(decks['A'], isNull);
    expect(decks['B'], deckIdConverter.toSql(a.id));
    final tags = await parents('tags');
    expect(tags['Y'], isNull);
    expect(tags['X'], tagIdConverter.toSql(y.id));
    expect(await SyncRepair(db).run(seeded.id), isFalse);
  });
}
