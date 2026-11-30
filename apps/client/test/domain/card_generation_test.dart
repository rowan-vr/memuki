import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/card_generation.dart';
import 'package:memuki/domain/content/content_parser.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note_type.dart';

void main() {
  final word = FieldDefinition(id: FieldDefinitionId.generate(), name: 'Word');
  final meaning = FieldDefinition(
    id: FieldDefinitionId.generate(),
    name: 'Meaning',
  );
  StudyCardTemplate template(String name, String source) => StudyCardTemplate(
    id: StudyCardTemplateId.generate(),
    name: name,
    source: source,
  );
  final recognition = template(
    'Recognition',
    '{front | {field Word}}\n{back | {field Meaning}}',
  );
  final recall = template(
    'Recall',
    '{front | {field Meaning}}\n{back | {field Word}}\n{requires Word}',
  );
  final noteType = NoteType(
    id: NoteTypeId.generate(),
    collectionId: CollectionId.generate(),
    name: 'Words',
    fields: [word, meaning],
    templates: [recognition, recall],
  );

  bool makes(String source, Map<String, String> fields) => makesCard(
    parseContent(source).nodes,
    {for (final e in fields.entries) e.key: parseContent(e.value).nodes},
  );

  test('a card needs a front that shows something', () {
    expect(makes('{front | {field A}}{back |}', {'A': '猫'}), isTrue);
    expect(makes('{front | {field A}}{back |}', {'A': ' '}), isFalse);
    expect(makes('{front | {field A}}{back |}', {}), isFalse);
    expect(makes('{front | Q}{back |}', {}), isTrue);
    expect(makes('{back | {field A}}', {'A': '猫'}), isFalse);
  });

  test('a card needs every field it requires filled', () {
    const source = '{front | Q}{back |}{requires A B}';
    expect(makes(source, {'A': 'a', 'B': 'b'}), isTrue);
    expect(makes(source, {'A': 'a', 'B': ''}), isFalse);
    expect(makes(source, {'A': 'a'}), isFalse);
  });

  test('cardTemplates lists the templates a note makes cards from', () {
    expect(cardTemplates(noteType, {word.id: '猫', meaning.id: 'cat'}), [
      recognition,
      recall,
    ]);
    expect(cardTemplates(noteType, {meaning.id: 'cat'}), isEmpty);
    expect(cardTemplates(noteType, {word.id: '猫'}), [recognition]);
  });

  test('fieldsByName keys values by field name, and fills missing ones', () {
    final fields = fieldsByName(noteType, {word.id: '{em | 猫}'});
    expect(fields.keys, ['Word', 'Meaning']);
    expect(fields['Word'], parseContent('{em | 猫}').nodes);
    expect(fields['Meaning'], isEmpty);
  });
}
