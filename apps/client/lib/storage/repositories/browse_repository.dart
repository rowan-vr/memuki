import 'package:drift/drift.dart';

import '../../domain/ids.dart';
import '../../domain/review.dart';
import '../../domain/study_card.dart';
import '../converters.dart';
import '../database.dart';
import 'tree_queries.dart';
import 'watch_tables.dart';

/// Card states the browser can filter by. A note matches when one of its
/// cards does.
enum CardFilter { newCards, learning, review, burned, suspended, buried }

/// What to browse. [text] matches the plain text of any field, ignoring
/// case; the deck and tag include those below them.
typedef BrowseQuery = ({
  CollectionId collectionId,
  String text,
  DeckId? deckId,
  NoteTypeId? noteTypeId,
  TagId? tagId,
  CardFilter? cardFilter,
});

/// A note in the browser. [sortText] is the plain text of its first field.
/// [fields] has the plain text of every field, only when the query is
/// filtered by note type, so they can be shown as columns.
typedef BrowsedNote = ({
  NoteId id,
  NoteTypeId noteTypeId,
  String sortText,
  int cardCount,
  Map<FieldDefinitionId, String> fields,
});

/// A card in the browser, with its note's [sortText] and, as for
/// [BrowsedNote], [fields].
typedef BrowsedCard = ({
  StudyCard card,
  StudyCardState state,
  DateTime? due,
  String sortText,
  Map<FieldDefinitionId, String> fields,
});

/// Searches notes and cards for the browser. Newest notes come first, and a
/// note's cards in template order.
class BrowseRepository {
  BrowseRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      _deckTree = TreeQueries(_db, _db.decks, deckIdConverter),
      _tagTree = TreeQueries(_db, _db.tags, tagIdConverter);

  final MemukiDatabase _db;
  final DateTime Function() _now;
  final TreeQueries<DeckId> _deckTree;
  final TreeQueries<TagId> _tagTree;

  late final _sources = <ResultSetImplementation<Object?, Object?>>[
    _db.visibleNotes,
    _db.visibleNoteFields,
    _db.visibleNoteTags,
    _db.visibleStudyCards,
    _db.schedulingStates,
  ];

  Stream<List<BrowsedNote>> watchNotes(BrowseQuery query) =>
      watchTables(_db, _sources, () => notes(query));

  Stream<List<BrowsedCard>> watchCards(BrowseQuery query) =>
      watchTables(_db, _sources, () => cards(query));

  // shortcut: loads every match, about 0.5 s for 30,000 notes (mostly the
  // per-row visibility checks); page or cache visibility if the #59
  // baselines call for it.
  Future<List<BrowsedNote>> notes(BrowseQuery query) async {
    final (noteWhere, cardWhere, variables) = await _filters(query);
    final rows = await _db
        .customSelect(
          'SELECT n.id, n.note_type_id, $_sortText AS sort_text, '
          '(SELECT count(*) FROM study_cards c WHERE c.note_id = n.id '
          'AND EXISTS (SELECT 1 FROM visible_study_cards v WHERE v.id = c.id)'
          ') AS card_count '
          'FROM notes n WHERE $noteWhere '
          '${cardWhere.isEmpty ? '' : 'AND EXISTS (SELECT 1 FROM study_cards c '
                    'WHERE c.note_id = n.id AND $cardWhere)'} '
          'ORDER BY n.id DESC',
          variables: variables,
          readsFrom: _readsFrom,
        )
        .get();
    final fields = await _fields(query, noteWhere, variables);
    return [
      for (final r in rows)
        (
          id: noteIdConverter.fromSql(r.read('id')),
          noteTypeId: noteTypeIdConverter.fromSql(r.read('note_type_id')),
          sortText: r.read<String?>('sort_text') ?? '',
          cardCount: r.read<int>('card_count'),
          fields: fields[noteIdConverter.fromSql(r.read('id'))] ?? const {},
        ),
    ];
  }

  Future<List<BrowsedCard>> cards(BrowseQuery query) async {
    final (noteWhere, cardWhere, variables) = await _filters(query);
    final rows = await _db
        .customSelect(
          'SELECT c.note_id, c.template_id, c.deck_id, c.cloze, c.suspended, '
          'c.buried_until, s.state, s.due, $_sortText AS sort_text '
          'FROM study_cards c JOIN notes n ON n.id = c.note_id '
          'JOIN study_card_templates t ON t.id = c.template_id '
          'LEFT JOIN scheduling_states s ON s.study_card_id = c.id '
          'WHERE $noteWhere AND ${cardWhere.isEmpty ? _visibleCard : cardWhere} '
          'ORDER BY n.id DESC, t.position, c.cloze',
          variables: variables,
          readsFrom: _readsFrom,
        )
        .get();
    final fields = await _fields(query, noteWhere, variables);
    DateTime? time(QueryRow r, String column) => switch (r.read<int?>(column)) {
      final millis? => const UtcMillisConverter().fromSql(millis),
      null => null,
    };
    return [
      for (final r in rows)
        (
          card: StudyCard(
            noteId: noteIdConverter.fromSql(r.read('note_id')),
            templateId: studyCardTemplateIdConverter.fromSql(
              r.read('template_id'),
            ),
            deckId: deckIdConverter.fromSql(r.read('deck_id')),
            cloze: r.read('cloze'),
            suspended: r.read('suspended'),
            buriedUntil: time(r, 'buried_until'),
          ),
          state: switch (r.read<String?>('state')) {
            final state? => StudyCardState.values.byName(state),
            null => StudyCardState.newCard,
          },
          due: time(r, 'due'),
          sortText: r.read<String?>('sort_text') ?? '',
          fields:
              fields[noteIdConverter.fromSql(r.read('note_id'))] ?? const {},
        ),
    ];
  }

  /// The plain text of each live field of the notes matching [noteWhere],
  /// when [query] is filtered by note type; otherwise none.
  Future<Map<NoteId, Map<FieldDefinitionId, String>>> _fields(
    BrowseQuery query,
    String noteWhere,
    List<Variable> variables,
  ) async {
    if (query.noteTypeId == null) return const {};
    final rows = await _db
        .customSelect(
          'SELECT f.note_id, f.field_id, ns.plain_text FROM note_fields f '
          'JOIN note_search ns ON ns.rowid = f.rowid '
          'WHERE f.deleted = 0 AND f.note_id IN '
          '(SELECT n.id FROM notes n WHERE $noteWhere)',
          variables: variables,
          readsFrom: _readsFrom,
        )
        .get();
    final out = <NoteId, Map<FieldDefinitionId, String>>{};
    for (final r in rows) {
      (out[noteIdConverter.fromSql(r.read('note_id'))] ??=
          {})[fieldDefinitionIdConverter.fromSql(r.read('field_id'))] = r
          .read<String>('plain_text');
    }
    return out;
  }

  Set<ResultSetImplementation<Object?, Object?>> get _readsFrom => {
    _db.notes,
    _db.noteFields,
    _db.noteTags,
    _db.studyCards,
    _db.schedulingStates,
    _db.noteSearch,
  };

  static const _visibleCard =
      'EXISTS (SELECT 1 FROM visible_study_cards v WHERE v.id = c.id)';

  /// The indexed plain text of note `n`'s first live field.
  static const _sortText =
      '(SELECT ns.plain_text FROM note_fields f '
      'JOIN field_definitions d ON d.id = f.field_id '
      'JOIN note_search ns ON ns.rowid = f.rowid '
      'WHERE f.note_id = n.id AND f.deleted = 0 AND d.deleted = 0 '
      'ORDER BY d.position LIMIT 1)';

  /// The conditions on note `n`, and on its card `c` (empty without card
  /// filters), with their variables.
  Future<(String, String, List<Variable>)> _filters(BrowseQuery query) async {
    final variables = <Variable>[
      Variable(collectionIdConverter.toSql(query.collectionId)),
    ];
    String add(Object value) {
      variables.add(Variable(value));
      return '?${variables.length}';
    }

    final note = [
      'n.collection_id = ?1',
      'EXISTS (SELECT 1 FROM visible_notes v WHERE v.id = n.id)',
      if (query.noteTypeId case final id?)
        'n.note_type_id = ${add(noteTypeIdConverter.toSql(id))}',
      if (query.tagId case final id?)
        'EXISTS (SELECT 1 FROM visible_note_tags l WHERE l.note_id = n.id '
            'AND l.tag_id IN (${[for (final t in await _tagTree.subtree(id)) add(tagIdConverter.toSql(t))].join(', ')}))',
      if (query.text.trim() case final text when text.isNotEmpty)
        // Uncorrelated, so the index is searched once rather than per note.
        'n.id IN (SELECT f.note_id FROM note_search ns '
            'JOIN note_fields f ON f.rowid = ns.rowid '
            'WHERE ${_like(text, add)} AND f.deleted = 0 '
            'AND EXISTS (SELECT 1 FROM visible_field_definitions d '
            'WHERE d.id = f.field_id))',
    ];

    final millis = const UtcMillisConverter().toSql;
    final state =
        '(SELECT coalesce((SELECT s.state FROM scheduling_states s '
        "WHERE s.study_card_id = c.id), 'newCard'))";
    final card = [
      if (query.deckId case final id?)
        'c.deck_id IN (${[for (final d in await _deckTree.subtree(id)) add(deckIdConverter.toSql(d))].join(', ')})',
      if (query.cardFilter case final filter?)
        switch (filter) {
          CardFilter.newCards => "$state = 'newCard'",
          CardFilter.learning => "$state IN ('learning', 'relearning')",
          CardFilter.review => "$state = 'review'",
          CardFilter.burned => "$state = 'burned'",
          CardFilter.suspended => 'c.suspended',
          CardFilter.buried =>
            'c.buried_until > ${add(millis(_now().toUtc()))}',
        },
    ];
    if (card.isNotEmpty) card.add(_visibleCard);
    return (note.join(' AND '), card.join(' AND '), variables);
  }

  /// Matches `ns.plain_text` containing [text]. LIKE ignores case for
  /// ASCII; an ESCAPE clause stops the index from being used, so it is only
  /// added when [text] has wildcard characters.
  static String _like(String text, String Function(Object) add) {
    if (!text.contains(RegExp(r'[%_\\]'))) {
      return 'ns.plain_text LIKE ${add('%$text%')}';
    }
    final escaped = text.replaceAllMapped(
      RegExp(r'[%_\\]'),
      (m) => '\\${m[0]}',
    );
    return "ns.plain_text LIKE ${add('%$escaped%')} ESCAPE '\\'";
  }
}
