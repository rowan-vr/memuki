import '../../domain/card_generation.dart';
import '../../domain/content/content_parser.dart';
import '../../domain/content/field_references.dart';
import '../../domain/ids.dart';
import '../../domain/note_type.dart';
import 'anki_package.dart';

/// What an Anki import will do, as the import wizard edits it: the decks it
/// creates, which note types it imports, and the fields each card shows.
class AnkiImportPlan {
  AnkiImportPlan(this.package) {
    final counts = <int, int>{};
    for (final card in package.cards) {
      final deck = deckOf(card);
      counts[deck] = (counts[deck] ?? 0) + 1;
    }
    decks = [
      for (final deck in package.decks)
        if (!deck.isFiltered &&
            ((counts[deck.id] ?? 0) > 0 || _hasCardsBelow(deck, counts)))
          PlannedDeck(deck, counts[deck.id] ?? 0),
    ]..sort((a, b) => a.deck.name.compareTo(b.deck.name));

    final notes = <int, int>{};
    for (final note in package.notes) {
      notes[note.noteTypeId] = (notes[note.noteTypeId] ?? 0) + 1;
    }
    noteTypes = [
      for (final type in package.noteTypes)
        if ((notes[type.id] ?? 0) > 0) PlannedNoteType(type, notes[type.id]!),
    ];
  }

  final AnkiPackage package;

  /// Decks that hold cards, or have subdecks that do, by full name. Filtered
  /// decks are left out: their cards go to their original decks.
  late final List<PlannedDeck> decks;

  /// Note types that have notes.
  late final List<PlannedNoteType> noteTypes;

  /// The deck [card] belongs to: its original deck while it is in a filtered
  /// one.
  static int deckOf(AnkiCard card) =>
      card.originalDeckId != 0 ? card.originalDeckId : card.deckId;

  Iterable<PlannedNoteType> get included => noteTypes.where((t) => t.include);

  /// The notes, cards and reviews of the included note types.
  ({int notes, int cards, int reviews}) get totals {
    final types = {for (final t in included) t.type.id: t};
    final notes = {for (final n in package.notes) n.id: ?types[n.noteTypeId]};
    // Cards on templates a mapping leaves out are not imported.
    bool imported(PlannedNoteType t, AnkiCard c) => switch (t.mapping) {
      null => true,
      final m =>
        m.templates.elementAtOrNull(t.type.isCloze ? 0 : c.ord) != null,
    };
    final cards = {
      for (final c in package.cards)
        if (notes[c.noteId] case final t? when imported(t, c)) c.id,
    };
    return (
      notes: notes.length,
      cards: cards.length,
      reviews: package.reviews.where((r) => cards.contains(r.cardId)).length,
    );
  }

  bool _hasCardsBelow(AnkiDeck deck, Map<int, int> counts) => package.decks.any(
    (d) =>
        !d.isFiltered &&
        d.name.startsWith('${deck.name}::') &&
        (counts[d.id] ?? 0) > 0,
  );
}

class PlannedDeck {
  const PlannedDeck(this.deck, this.cards);

  final AnkiDeck deck;

  /// Cards directly in this deck, not in its subdecks.
  final int cards;
}

/// An Anki note type and how it is imported. Edited in place by the wizard.
class PlannedNoteType {
  PlannedNoteType(this.type, this.notes)
    : layouts = [for (final t in type.templates) CardLayout.suggested(type, t)];

  final AnkiNoteType type;
  final int notes;

  /// Whether its notes are imported; skipped types bring nothing.
  bool include = true;

  /// The Memuki note type its notes go to, or null to import it as a new
  /// one.
  NoteTypeMapping? mapping;

  /// Whether [target] can take its notes: a cloze type only onto a type
  /// with a cloze template, any other only onto one without.
  bool canMapOnto(NoteType target) =>
      target.templates.any(isClozeTemplate) == type.isCloze;

  /// One per Anki card template, in order.
  final List<CardLayout> layouts;
}

/// The fields one card template shows on its front and back.
class CardLayout {
  CardLayout(this.name, this.front, this.back);

  /// The fields the Anki template names on each side; a field named on both
  /// shows on the front only. A type whose templates name no field it has,
  /// such as one that builds its card with a script, gets its first field
  /// on the front and the rest on the back.
  factory CardLayout.suggested(AnkiNoteType type, AnkiTemplate template) {
    final front = _named(template.front, type.fields);
    final back = _named(template.back, type.fields)..removeAll(front);
    if (front.isEmpty) {
      return CardLayout(
        template.name,
        {type.fields.first},
        {...type.fields.skip(1)},
      );
    }
    return CardLayout(template.name, front, back);
  }

  final String name;
  final Set<String> front;
  final Set<String> back;

  /// Field names [template] shows, such as `Word` in `{{Word}}` or
  /// `{{furigana:Word}}`; conditions such as `{{#Word}}` show nothing.
  static Set<String> _named(String template, List<String> fields) {
    final names = {
      for (final m in RegExp(r'\{\{([^#^/{}][^{}]*)\}\}').allMatches(template))
        m[1]!.split(':').last.trim(),
    };
    return {
      for (final f in fields)
        if (names.contains(f)) f,
    };
  }
}

/// Where a mapped Anki note type's notes go: an existing Memuki note type,
/// or a built-in one the import creates, and the field and card template
/// each Anki field and card template goes to. Edited in place by the wizard.
class NoteTypeMapping {
  /// Fields matched by name, ignoring case. Card templates matched by name,
  /// then by showing the same fields, then by position.
  NoteTypeMapping(this.target, AnkiNoteType anki, {this.create = false})
    : fields = [
        for (final name in anki.fields)
          target.fields
              .where((f) => f.name.toLowerCase() == name.toLowerCase())
              .firstOrNull
              ?.id,
      ],
      templates = _matchTemplates(target, anki);

  static List<StudyCardTemplateId?> _matchTemplates(
    NoteType target,
    AnkiNoteType anki,
  ) {
    final used = <StudyCardTemplateId>{};
    StudyCardTemplateId? pick(bool Function(int i, StudyCardTemplate t) test) {
      for (final (i, t) in target.templates.indexed) {
        if (!used.contains(t.id) && test(i, t)) {
          used.add(t.id);
          return t.id;
        }
      }
      return null;
    }

    Set<String> lower(Iterable<String> names) => {
      for (final n in names) n.toLowerCase(),
    };
    final shown = {
      for (final t in target.templates)
        t.id: lower(fieldReferences(parseContent(t.source).nodes)),
    };
    final ankiTemplates = anki.isCloze
        ? anki.templates.take(1)
        : anki.templates;
    return [
      for (final (i, t) in ankiTemplates.indexed)
        if (lower(CardLayout._named(t.front + t.back, anki.fields))
            case final fields)
          pick((_, x) => x.name.toLowerCase() == t.name.toLowerCase()) ??
              pick(
                (_, x) =>
                    fields.isNotEmpty &&
                    shown[x.id]!.length == fields.length &&
                    shown[x.id]!.containsAll(fields),
              ) ??
              pick((j, _) => j == i),
    ];
  }

  final NoteType target;

  /// Whether the import creates [target], a built-in type.
  final bool create;

  /// By Anki field position: the field its values go to, or null to drop
  /// them. Fields going to the same field are joined by line breaks.
  final List<FieldDefinitionId?> fields;

  /// By Anki card template position: the template its cards become, or null
  /// to leave those cards and their history out.
  final List<StudyCardTemplateId?> templates;
}
