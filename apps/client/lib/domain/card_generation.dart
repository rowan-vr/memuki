import 'content/card_renderer.dart';
import 'content/content_node.dart';
import 'content/content_parser.dart';
import 'ids.dart';
import 'note_type.dart';

/// A note's field [values], keyed by field ID, as content keyed by field
/// name, as templates refer to them. Values of fields [noteType] no longer
/// has are left out.
Map<String, List<ContentNode>> fieldsByName(
  NoteType noteType,
  Map<FieldDefinitionId, String> values,
) => {
  for (final field in noteType.fields)
    field.name: parseContent(values[field.id] ?? '').nodes,
};

/// Whether [template] makes a card from [fields], by name: every field its
/// `requires` names is filled, and the card's front shows something.
bool makesCard(
  List<ContentNode> template,
  Map<String, List<ContentNode>> fields,
) {
  for (final node in template) {
    if (node case MarkNode(key: 'requires', :final args)) {
      for (final name in args) {
        if (isEmptyContent(fields[name] ?? const [])) return false;
      }
    }
  }
  return !isEmptyContent(renderCard(template, fields).front);
}

/// The templates of [noteType] that make a card from a note's field
/// [values], in order.
List<StudyCardTemplate> cardTemplates(
  NoteType noteType,
  Map<FieldDefinitionId, String> values,
) {
  final fields = fieldsByName(noteType, values);
  return [
    for (final template in noteType.templates)
      if (makesCard(parseContent(template.source).nodes, fields)) template,
  ];
}
