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
/// `requires` names is filled, and the card's front shows something. For a
/// cloze template, [cloze] is the number of the card.
bool makesCard(
  List<ContentNode> template,
  Map<String, List<ContentNode>> fields, {
  int cloze = 0,
}) {
  for (final node in template) {
    if (node case MarkNode(key: 'requires', :final args)) {
      for (final name in args) {
        if (isEmptyContent(fields[name] ?? const [])) return false;
      }
    }
  }
  return !isEmptyContent(renderCard(template, fields, cloze: cloze).front);
}

/// A card a note makes: its template, and its cloze number, or 0 when the
/// template is not a cloze.
typedef CardMade = ({StudyCardTemplate template, int cloze});

/// The cards [noteType] makes from a note's field [values], in template
/// order. A template that places a field with `display=cloze` is a cloze
/// template, making a card for each cloze number in those fields; any other
/// makes one card.
List<CardMade> cardsMade(
  NoteType noteType,
  Map<FieldDefinitionId, String> values,
) {
  final fields = fieldsByName(noteType, values);
  return [
    for (final template in noteType.templates)
      ...switch (parseContent(template.source).nodes) {
        final nodes => switch (_clozeFields(nodes)) {
          final names when names.isEmpty => [
            if (makesCard(nodes, fields)) (template: template, cloze: 0),
          ],
          final names => [
            for (final n in clozeNumbers([
              for (final name in names) ...?fields[name],
            ]))
              if (makesCard(nodes, fields, cloze: n))
                (template: template, cloze: n),
          ],
        },
      },
  ];
}

/// Whether [template] is a cloze template: one that places a field with
/// `display=cloze`.
bool isClozeTemplate(StudyCardTemplate template) =>
    _clozeFields(parseContent(template.source).nodes).isNotEmpty;

/// The names of the fields [nodes], a template, places with
/// `display=cloze`, at any depth.
Set<String> _clozeFields(List<ContentNode> nodes) => {
  for (final node in nodes)
    if (node is MarkNode) ...{
      if (node.key == 'field' && node.named['display'] == 'cloze')
        ?node.args.firstOrNull,
      ..._clozeFields(node.content ?? const []),
    },
};
