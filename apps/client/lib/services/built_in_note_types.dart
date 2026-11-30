import '../domain/content/content_node.dart';
import '../domain/content/content_writer.dart';
import '../domain/ids.dart';
import '../domain/note_type.dart';
import '../l10n/generated/app_localizations.dart';

/// A note type offered ready-made: its [name], what it is for, and a way
/// to make it in a collection, with new IDs each time.
typedef BuiltInNoteType = ({
  String name,
  String description,
  NoteType Function(CollectionId collection) build,
});

/// The note types offered ready-made, named in the language of [l10n].
/// New collections start with them.
List<BuiltInNoteType> builtInNoteTypes(AppLocalizations l10n) => [
  (
    name: l10n.builtInBasic,
    description: l10n.builtInBasicDescription,
    build: (collection) => _frontBack(collection, l10n.builtInBasic, l10n, [
      (l10n.noteTypeDefaultCard(1), reverse: false),
    ]),
  ),
  (
    name: l10n.builtInReverse,
    description: l10n.builtInReverseDescription,
    build: (collection) => _frontBack(collection, l10n.builtInReverse, l10n, [
      (l10n.builtInReverseForward, reverse: false),
      (l10n.builtInReverseBackward, reverse: true),
    ]),
  ),
  (
    name: l10n.builtInTyped,
    description: l10n.builtInTypedDescription,
    build: (collection) {
      final front = _field(l10n.noteTypeDefaultFront, required: true);
      final back = _field(l10n.noteTypeDefaultBack, required: true);
      final typed = MarkNode('type', args: [back.name]);
      return NoteType(
        id: NoteTypeId.generate(),
        collectionId: collection,
        name: l10n.builtInTyped,
        fields: [front, back],
        templates: [
          _template(
            l10n.noteTypeDefaultCard(1),
            front: [_place(front, 'prompt'), typed],
            back: [typed],
          ),
        ],
        duplicateCheck: front.id,
      );
    },
  ),
  (
    name: l10n.builtInCloze,
    description: l10n.builtInClozeDescription,
    build: (collection) {
      final text = _field(l10n.builtInClozeText, required: true);
      final extra = _field(l10n.builtInClozeExtra);
      final clozed = MarkNode(
        'field',
        args: [text.name],
        named: const {'display': 'cloze', 'role': 'answer'},
      );
      return NoteType(
        id: NoteTypeId.generate(),
        collectionId: collection,
        name: l10n.builtInCloze,
        fields: [text, extra],
        templates: [
          _template(
            l10n.builtInCloze,
            front: [clozed],
            back: [
              clozed,
              MarkNode(
                'if',
                args: [extra.name],
                content: [_place(extra, 'example')],
              ),
            ],
          ),
        ],
        duplicateCheck: text.id,
      );
    },
  ),
  (
    name: l10n.builtInVocabulary,
    description: l10n.builtInVocabularyDescription,
    build: (collection) {
      final word = _field(l10n.builtInWord, required: true);
      final reading = _field(l10n.builtInReading);
      final meaning = _field(l10n.builtInMeaning);
      final example = _field(l10n.builtInExample);
      return NoteType(
        id: NoteTypeId.generate(),
        collectionId: collection,
        name: l10n.builtInVocabulary,
        fields: [word, reading, meaning, example],
        templates: [
          _template(
            l10n.builtInRecognition,
            front: [_place(word, 'prompt')],
            back: [
              _place(reading, 'reading'),
              _place(meaning, 'answer'),
              MarkNode(
                'if',
                args: [example.name],
                content: [_place(example, 'example')],
              ),
            ],
          ),
        ],
        duplicateCheck: word.id,
      );
    },
  ),
];

/// A note type with a required Front and a Back, and a card for each of
/// [cards], asking with the back when it is a reverse card.
NoteType _frontBack(
  CollectionId collection,
  String name,
  AppLocalizations l10n,
  List<(String, {bool reverse})> cards,
) {
  final front = _field(l10n.noteTypeDefaultFront, required: true);
  final back = _field(l10n.noteTypeDefaultBack);
  return NoteType(
    id: NoteTypeId.generate(),
    collectionId: collection,
    name: name,
    fields: [front, back],
    templates: [
      for (final (card, :reverse) in cards)
        _template(
          card,
          front: [_place(reverse ? back : front, 'prompt')],
          back: [_place(reverse ? front : back, 'answer')],
        ),
    ],
    duplicateCheck: front.id,
  );
}

FieldDefinition _field(String name, {bool required = false}) => FieldDefinition(
  id: FieldDefinitionId.generate(),
  name: name,
  isRequired: required,
);

/// A template with [front] and [back], each a list of lines.
StudyCardTemplate _template(
  String name, {
  required List<ContentNode> front,
  required List<ContentNode> back,
}) {
  List<ContentNode> lines(List<ContentNode> nodes) => [
    for (final (i, node) in nodes.indexed) ...[
      if (i > 0) const TextNode('\n'),
      node,
    ],
  ];
  return StudyCardTemplate(
    id: StudyCardTemplateId.generate(),
    name: name,
    source: writeContent([
      MarkNode('front', content: lines(front)),
      const TextNode('\n'),
      MarkNode('back', content: lines(back)),
    ]),
  );
}

/// [field] placed with [role].
MarkNode _place(FieldDefinition field, String role) =>
    MarkNode('field', args: [field.name], named: {'role': role});
