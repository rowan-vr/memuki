import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/storage/converters.dart';
import 'package:memuki/storage/repositories/repository_exceptions.dart';
import 'package:memuki/storage/sync/hlc.dart';

import '../../helpers/test_database.dart';

void main() {
  late Repositories repos;
  late SeededCollection japanese;

  setUp(() async {
    repos = Repositories(openTestDatabase());
    japanese = await repos.seedCollection();
  });

  test('round-trips fields and templates in order', () async {
    expect(
      await repos.noteTypes.noteType(japanese.noteType.id),
      japanese.noteType,
    );
  });

  test('round-trips field settings, template sources, and the duplicate '
      'check', () async {
    final [front, back] = japanese.noteType.fields;
    final updated = japanese.noteType.copyWith(
      fields: [
        front.copyWith(
          language: 'ja',
          isRequired: true,
          allowedMarks: {'ruby', 'em'},
        ),
        back.copyWith(allowedMarks: {}),
      ],
      templates: [
        japanese.noteType.templates.single.copyWith(
          source: '{front | {field Front}}\n{back | {field Back}}',
        ),
      ],
      duplicateCheck: front.id,
    );
    await repos.noteTypes.updateNoteType(updated);
    expect(await repos.noteTypes.noteType(updated.id), updated);
  });

  test('a duplicate check on a removed field reads as none', () async {
    final [front, back] = japanese.noteType.fields;
    await repos.noteTypes.updateNoteType(
      japanese.noteType.copyWith(duplicateCheck: front.id),
    );
    // As a merge from another device could leave it.
    await repos.noteTypes.updateNoteType(
      japanese.noteType.copyWith(fields: [back], duplicateCheck: null),
    );
    final row = await repos.db
        .customSelect('SELECT hlc FROM note_types')
        .getSingle();
    final hlc = Hlc.parse(row.read<String>('hlc'));
    await repos.db.customStatement(
      'UPDATE note_types SET duplicate_check = ?, hlc = ?',
      [
        fieldDefinitionIdConverter.toSql(front.id),
        Hlc(hlc.millis, hlc.counter + 1, hlc.node).toString(),
      ],
    );
    expect(
      (await repos.noteTypes.noteType(japanese.noteType.id))!.duplicateCheck,
      isNull,
    );
  });

  test('reordering and renaming fields keeps note values', () async {
    final (note, _) = await japanese.addNote('猫');
    final [front, back] = japanese.noteType.fields;
    final updated = japanese.noteType.copyWith(
      fields: [
        back,
        front.copyWith(name: 'Word'),
      ],
    );

    await repos.noteTypes.updateNoteType(updated);

    expect(await repos.noteTypes.noteType(updated.id), updated);
    expect((await repos.notes.note(note.id))!.fields, {front.id: '猫'});
  });

  test('removing a field removes its values from notes', () async {
    final (note, _) = await japanese.addNote('猫');
    final [front, back] = japanese.noteType.fields;
    await repos.noteTypes.updateNoteType(
      japanese.noteType.copyWith(fields: [back]),
    );
    expect((await repos.notes.note(note.id))!.fields, isEmpty);
    expect(front.id, isNot(back.id));
  });

  test('removing a template hides its cards until it is back', () async {
    final (_, card) = await japanese.addNote('猫');
    final template = japanese.noteType.templates.single;
    final other = StudyCardTemplate(
      id: StudyCardTemplateId.generate(),
      name: 'New',
    );
    await repos.noteTypes.updateNoteType(
      japanese.noteType.copyWith(templates: [other]),
    );
    expect(await repos.cards.card(card.id), isNull);

    await repos.noteTypes.updateNoteType(
      japanese.noteType.copyWith(templates: [template, other]),
    );
    expect(await repos.cards.card(card.id), isNotNull);
  });

  test('cannot take over fields of another note type', () async {
    final korean = await repos.seedCollection(name: 'Korean');
    await expectLater(
      repos.noteTypes.updateNoteType(
        japanese.noteType.copyWith(fields: korean.noteType.fields),
      ),
      throwsA(isA<NoteTypeMismatchException>()),
    );
  });

  test('deleting one that notes use is rejected', () async {
    await japanese.addNote('猫');
    await expectLater(
      repos.noteTypes.deleteNoteType(japanese.noteType.id),
      throwsA(isA<EntityInUseException>()),
    );
  });

  test('deleting an unused one leaves a tombstone', () async {
    await repos.noteTypes.deleteNoteType(japanese.noteType.id);
    expect(await repos.noteTypes.noteTypes(japanese.id), isEmpty);
    expect(await repos.noteTypes.noteType(japanese.noteType.id), isNull);
    final row = await repos.db.select(repos.db.noteTypes).getSingle();
    expect(row.deleted, isTrue);
  });

  test('watching emits when a field is renamed', () async {
    final names = repos.noteTypes
        .watchNoteTypes(japanese.id)
        .map((ts) => ts.single.fields.first.name);
    expect(names, emitsThrough('Word'));
    final [front, back] = japanese.noteType.fields;
    await repos.noteTypes.updateNoteType(
      japanese.noteType.copyWith(
        fields: [
          front.copyWith(name: 'Word'),
          back,
        ],
      ),
    );
  });
}
