import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/card_generation.dart';
import 'package:memuki/domain/content/card_renderer.dart';
import 'package:memuki/domain/content/content_parser.dart';
import 'package:memuki/domain/content/content_writer.dart';
import 'package:memuki/domain/content/template_layout.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/l10n/generated/app_localizations_en.dart';
import 'package:memuki/services/built_in_note_types.dart';

void main() {
  final builtIns = builtInNoteTypes(AppLocalizationsEn());
  final collection = CollectionId.generate();

  test('each is a valid note type, editable visually', () {
    expect(builtIns.map((b) => b.name), [
      'Basic',
      'Basic + reverse',
      'Typed answer',
      'Cloze',
      'Vocabulary',
    ]);
    for (final builtIn in builtIns) {
      final type = builtIn.build(collection);
      expect(type.name, builtIn.name);
      expect(type.collectionId, collection);
      expect(type.duplicateCheck, type.fields.first.id);
      expect(type.fields.first.isRequired, isTrue);
      for (final template in type.templates) {
        expect(type.missingFields(template), isEmpty);
        expect(
          TemplateLayout.read(parseContent(template.source).nodes),
          isNotNull,
          reason: '${type.name}: ${template.name}',
        );
      }
    }
  });

  test('each build has new IDs', () {
    final a = builtIns.first.build(collection);
    final b = builtIns.first.build(collection);
    expect(a.id, isNot(b.id));
    expect(a.fields.first.id, isNot(b.fields.first.id));
  });

  test('Basic + reverse asks each way', () {
    final type = builtIns[1].build(collection);
    final [front, back] = type.fields;
    final values = {front.id: 'cat', back.id: '猫'};
    final fields = fieldsByName(type, values);
    String asks(int card) => writeContent(
      renderCard(parseContent(type.templates[card].source).nodes, fields).front,
    );
    expect(cardsMade(type, values), hasLength(2));
    expect(asks(0), contains('cat'));
    expect(asks(0), isNot(contains('猫')));
    expect(asks(1), contains('猫'));
    expect(asks(1), isNot(contains('cat')));
  });

  test('Vocabulary shows its example only when there is one', () {
    final type = builtIns[4].build(collection);
    final [word, reading, meaning, example] = type.fields;
    final source = parseContent(type.templates.single.source).nodes;
    String back(Map<FieldDefinitionId, String> values) =>
        writeContent(renderCard(source, fieldsByName(type, values)).back);
    final values = {word.id: '猫', reading.id: 'ねこ', meaning.id: 'cat'};
    expect(back(values), contains('cat'));
    expect(back(values), isNot(contains('role=example')));
    expect(back({...values, example.id: 'an example'}), contains('an example'));
  });

  test('Typed answer asks to type the back, and compares it on the back', () {
    final type = builtIns[2].build(collection);
    final [front, back] = type.fields;
    final card = renderCard(
      parseContent(type.templates.single.source).nodes,
      fieldsByName(type, {front.id: 'cat', back.id: '猫'}),
    );
    expect(writeContent(card.front), contains('{type'));
    expect(writeContent(card.back), contains('猫'));
    expect(type.templates.single.fieldNames, {'Front', 'Back'});
  });
}
