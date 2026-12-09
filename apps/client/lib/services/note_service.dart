import '../domain/card_generation.dart';
import '../domain/collection.dart';
import '../domain/content/content_parser.dart';
import '../domain/content/mark_kinds.dart';
import '../domain/ids.dart';
import '../domain/note.dart';
import '../domain/note_type.dart';
import '../domain/study_card.dart';
import '../storage/database.dart';
import '../storage/repositories/collection_repository.dart';
import '../storage/repositories/note_repository.dart';
import '../storage/repositories/note_type_repository.dart';
import '../storage/repositories/study_card_repository.dart';
import 'built_in_note_types.dart';

/// Saves notes and note types with the cards they make, in one
/// transaction.
///
/// A note has a card for each template that makes one from its values (see
/// [cardsMade]). A card it no longer qualifies for is removed, keeping
/// its review history, and comes back with it when the note qualifies
/// again. A note that would make no cards keeps the ones it has, so it is
/// never hidden by an edit.
class NoteService {
  NoteService({
    required this._db,
    required this._collections,
    required this._noteTypes,
    required this._notes,
    required this._cards,
  });

  final MemukiDatabase _db;
  final CollectionRepository _collections;
  final NoteTypeRepository _noteTypes;
  final NoteRepository _notes;
  final StudyCardRepository _cards;

  /// Creates [note] with its cards in [deckId].
  Future<void> createNote(Note note, DeckId deckId) =>
      _db.transaction(() async {
        await _notes.createNote(note);
        await _sync(note, await _noteType(note.noteTypeId), deckId);
      });

  /// Saves [note], adding the cards it now makes to the deck of its others
  /// and removing those it no longer makes.
  Future<void> updateNote(Note note) => _db.transaction(() async {
    await _notes.updateNote(note);
    await _sync(note, await _noteType(note.noteTypeId), null);
  });

  /// Saves [noteType], and gives each of its notes the cards it now makes.
  Future<void> saveNoteType(NoteType noteType) => _db.transaction(() async {
    // Read before saving, while cards of removed templates still show
    // which deck a note's cards are in.
    final notes = await _notes.notesOfType(noteType.id);
    final decks = {
      for (final note in notes)
        note.id: (await _cards.cardsOfNote(note.id)).firstOrNull?.deckId,
    };
    await _noteTypes.updateNoteType(noteType);
    for (final note in notes) {
      await _sync(note, noteType, decks[note.id]);
    }
  });

  /// Gives notes the cards they make now, after a sync brought in changes to
  /// their note types or to them that were made against another version of
  /// the note type. [work] lists the notes by note type; null for all of
  /// the type's notes.
  Future<void> syncCards(Map<NoteTypeId, Set<NoteId>?> work) =>
      _db.transaction(() async {
        for (final MapEntry(key: typeId, value: only) in work.entries) {
          final noteType = await _noteTypes.noteType(typeId);
          if (noteType == null) continue; // deleted
          final notes = [
            for (final n in await _notes.notesOfType(typeId))
              if (only == null || only.contains(n.id)) n,
          ];
          final cards = <NoteId, List<StudyCard>>{};
          // Chunks stay under SQLite's limit on query variables.
          for (var i = 0; i < notes.length; i += 5000) {
            final ids = notes.skip(i).take(5000).map((n) => n.id);
            for (final c in await _cards.cardsOfNotes(ids)) {
              (cards[c.noteId] ??= []).add(c);
            }
          }
          final add = <StudyCard>[];
          final remove = <StudyCardId>[];
          for (final note in notes) {
            final (a, r) = _diff(note, noteType, cards[note.id] ?? [], null);
            add.addAll(a);
            remove.addAll(r);
          }
          if (add.isNotEmpty) await _cards.createCards(add);
          for (final id in remove) {
            await _cards.deleteCard(id);
          }
        }
      });

  /// How many cards saving [noteType] would remove: those of templates it
  /// no longer has, and those its notes would no longer make.
  Future<int> cardsRemovedBy(NoteType noteType) async {
    final templates = {for (final t in noteType.templates) t.id};
    var removed = 0;
    for (final note in await _notes.notesOfType(noteType.id)) {
      final wanted = _wanted(note, noteType);
      for (final card in await _cards.cardsOfNote(note.id)) {
        final gone = !templates.contains(card.templateId);
        if (gone || (wanted.isNotEmpty && !wanted.containsKey(card.id))) {
          removed++;
        }
      }
    }
    return removed;
  }

  /// Whether another note of [note]'s type has the same text in [noteType]'s
  /// duplicate-check field. Marks are ignored, and so is whitespace at the
  /// ends and between words. An empty value is never a duplicate.
  Future<bool> isDuplicate(Note note, NoteType noteType) async {
    final fieldId = noteType.duplicateCheck;
    if (fieldId == null) return false;
    final text = _comparable(note.fields[fieldId] ?? '');
    if (text.isEmpty) return false;
    final values = await _notes.fieldValues(fieldId);
    return values.entries.any(
      (e) => e.key != note.id && _comparable(e.value) == text,
    );
  }

  /// Creates [collection] with [noteTypes] in it, such as the built-in
  /// ones (see [builtInNoteTypes]).
  Future<void> createCollection(
    Collection collection,
    List<BuiltInNoteType> noteTypes,
  ) => _db.transaction(() async {
    await _collections.createCollection(collection);
    for (final noteType in noteTypes) {
      await _noteTypes.createNoteType(noteType.build(collection.id));
    }
  });

  /// The first deck of [collectionId] by name, or else a new one named
  /// [name].
  Future<DeckId> defaultDeck(CollectionId collectionId, String name) =>
      _db.transaction(() async {
        final decks = await _collections.decks(collectionId);
        if (decks.isNotEmpty) return decks.first.id;
        final deck = Deck(
          id: DeckId.generate(),
          collectionId: collectionId,
          name: name,
        );
        await _collections.createDeck(deck);
        return deck.id;
      });

  Future<NoteType> _noteType(NoteTypeId id) async =>
      (await _noteTypes.noteType(id))!;

  /// The cards [note] makes, by ID, with the template and cloze number of
  /// each.
  Map<StudyCardId, CardMade> _wanted(Note note, NoteType noteType) => {
    for (final made in cardsMade(noteType, note.fields))
      StudyCardId.derive(note.id, made.template.id, cloze: made.cloze): made,
  };

  /// Adds the cards [note] makes and does not have, in [deckId] or else the
  /// deck of its other cards, then removes those it does not make.
  Future<void> _sync(Note note, NoteType noteType, DeckId? deckId) async {
    final existing = await _cards.cardsOfNote(note.id);
    final (add, remove) = _diff(note, noteType, existing, deckId);
    // New cards go first: a note whose cards are all removed is hidden.
    if (add.isNotEmpty) await _cards.createCards(add);
    for (final id in remove) {
      await _cards.deleteCard(id);
    }
  }

  /// The cards [note] makes and doesn't have among [existing], in [deckId]
  /// or else the deck of its other cards, and those it has and doesn't
  /// make. A note that makes none keeps its cards.
  (List<StudyCard>, List<StudyCardId>) _diff(
    Note note,
    NoteType noteType,
    List<StudyCard> existing,
    DeckId? deckId,
  ) {
    final wanted = _wanted(note, noteType);
    if (wanted.isEmpty) return (const [], const []);
    final have = {for (final c in existing) c.id};
    return (
      [
        if (deckId ?? existing.firstOrNull?.deckId case final deck?)
          for (final MapEntry(key: id, value: made) in wanted.entries)
            if (!have.contains(id))
              StudyCard(
                noteId: note.id,
                templateId: made.template.id,
                cloze: made.cloze,
                deckId: deck,
              ),
      ],
      [
        for (final card in existing)
          if (!wanted.containsKey(card.id)) card.id,
      ],
    );
  }

  static String _comparable(String value) => MarkKinds.builtIn
      .plainText(parseContent(value).nodes)
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}
