import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/card_generation.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/import/anki/anki_import_plan.dart';
import 'package:memuki/import/anki/anki_package.dart';

AnkiNoteType _anki(
  List<String> fields,
  List<AnkiTemplate> templates, {
  bool cloze = false,
}) => AnkiNoteType(
  id: 1,
  name: 'Vocab',
  isCloze: cloze,
  css: '',
  sortField: 0,
  fields: fields,
  templates: templates,
);

AnkiTemplate _template(int ord, String name, String front, String back) =>
    AnkiTemplate(ord: ord, name: name, front: front, back: back);

StudyCardTemplate _memuki(String name, String source) => StudyCardTemplate(
  id: StudyCardTemplateId.generate(),
  name: name,
  source: source,
);

NoteType _type(List<String> fields, List<StudyCardTemplate> templates) =>
    NoteType(
      id: NoteTypeId.generate(),
      collectionId: CollectionId.generate(),
      name: 'Target',
      fields: [
        for (final f in fields)
          FieldDefinition(id: FieldDefinitionId.generate(), name: f),
      ],
      templates: templates,
    );

void main() {
  group('NoteTypeMapping', () {
    test('matches fields by name, ignoring case', () {
      final target = _type(['word', 'Meaning'], [_memuki('Card', '')]);
      final mapping = NoteTypeMapping(
        target,
        _anki(['Word', 'Meaning', 'Notes'], [_template(0, 'C', '', '')]),
      );
      expect(mapping.fields, [target.fields[0].id, target.fields[1].id, null]);
    });

    test('matches templates by name, then shown fields, then position', () {
      final recall = _memuki(
        'Recall',
        '{front | {field Meaning}}{back | {field Word}}',
      );
      final recognition = _memuki(
        'Recognition',
        '{front | {field Word}}{back | {field Meaning}}',
      );
      final extra = _memuki('Extra', '');
      final target = _type(['Word', 'Meaning'], [recall, recognition, extra]);
      final mapping = NoteTypeMapping(
        target,
        _anki(
          ['Word', 'Meaning'],
          [
            // Same fields as Recall and Recognition; Recognition by name.
            _template(0, 'recognition', '{{Word}}', '{{Meaning}}'),
            _template(1, 'Card 2', '{{Meaning}}', '{{Word}}'),
            _template(2, 'Card 3', '{{Notes}}', ''),
          ],
        ),
      );
      expect(mapping.templates, [recognition.id, recall.id, extra.id]);
    });

    test('a cloze type maps its one template', () {
      final target = _type(['Text'], [_memuki('Cloze', '')]);
      final mapping = NoteTypeMapping(
        target,
        _anki(
          ['Text'],
          [_template(0, 'Cloze', '{{cloze:Text}}', '')],
          cloze: true,
        ),
      );
      expect(mapping.templates, [target.templates.single.id]);
    });
  });

  test('canMapOnto pairs cloze types with cloze templates only', () {
    final cloze = _type(
      ['Text'],
      [_memuki('Cloze', '{front | {field Text display=cloze}}')],
    );
    final basic = _type(
      ['Front'],
      [_memuki('Card', '{front | {field Front}}')],
    );
    expect(isClozeTemplate(cloze.templates.single), isTrue);
    final planned = PlannedNoteType(
      _anki(
        ['Text'],
        [_template(0, 'Cloze', '{{cloze:Text}}', '')],
        cloze: true,
      ),
      1,
    );
    expect(planned.canMapOnto(cloze), isTrue);
    expect(planned.canMapOnto(basic), isFalse);
  });
}
