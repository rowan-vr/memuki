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

/// A note in the browser. [sortText] is the plain text of its first field,
/// and [previewText] that of the first non-empty field after it, whatever
/// the note type's fields are.
/// [cards] are the template, deck, cloze number, and state of each of its
/// cards,
/// in no particular order. [fields] has the plain text of every field, only when
/// the query is filtered by note type, so they can be shown as columns.
typedef BrowsedNote = ({
  NoteId id,
  NoteTypeId noteTypeId,
  String sortText,
  String previewText,
  int cardCount,
  List<BrowsedNoteCard> cards,
  Map<FieldDefinitionId, String> fields,
});

/// One of a [BrowsedNote]'s cards.
typedef BrowsedNoteCard = ({
  StudyCardTemplateId template,
  DeckId deck,
  int cloze,
  StudyCardState state,
  bool suspended,
  DateTime? buriedUntil,
});

/// A card in the browser, with its note's [sortText] and, as for
/// [BrowsedNote], [fields].
typedef BrowsedCard = ({
  StudyCard card,
  StudyCardState state,
  DateTime? due,

  /// From its scheduling state, which replays its review events: undone
  /// reviews do not count.
  int reviewCount,
  int lapses,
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

  // shortcut: loads every match, about 0.6 s for 30,000 notes (mostly the
  // per-row visibility checks, then the preview and card names); page, or
  // cache visibility, if the #59 baselines call for it.
  Future<List<BrowsedNote>> notes(BrowseQuery query) async {
    final (noteWhere, cardWhere, variables) = await _filters(query);
    final rows = await _db
        .customSelect(
          // Each note type's first field position, worked out once.
          'WITH first_fields AS MATERIALIZED (SELECT note_type_id, '
          'min(position) AS p FROM field_definitions WHERE deleted = 0 '
          'GROUP BY note_type_id) '
          'SELECT n.id, n.note_type_id, $_sortText AS sort_text, '
          '$_previewText AS preview_text, '
          // Its cards as "template:deck:cloze:state:suspended:buried"
          // items, the ids in hex.
          "(SELECT group_concat(hex(c.template_id) || ':' || hex(c.deck_id) "
          "|| ':' || c.cloze || ':' "
          "|| coalesce(s.state, '') || ':' || c.suspended || ':' "
          "|| coalesce(c.buried_until, '')) "
          'FROM study_cards c LEFT JOIN scheduling_states s '
          'ON s.study_card_id = c.id WHERE c.note_id = n.id '
          'AND EXISTS (SELECT 1 FROM visible_study_cards v WHERE v.id = c.id)'
          ') AS cards '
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
        if (_cards(r.read<String?>('cards')) case final cards)
          (
            id: noteIdConverter.fromSql(r.read('id')),
            noteTypeId: noteTypeIdConverter.fromSql(r.read('note_type_id')),
            sortText: r.read<String?>('sort_text') ?? '',
            previewText: r.read<String?>('preview_text') ?? '',
            cardCount: cards.length,
            cards: cards,
            fields: fields[noteIdConverter.fromSql(r.read('id'))] ?? const {},
          ),
    ];
  }

  /// Template and deck ids by their hex: a collection has few, and each
  /// appears on many notes.
  final _templateIds = <String, StudyCardTemplateId>{};
  final _deckIds = <String, DeckId>{};

  static Uint8List _bytes(String hex) => Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);

  List<BrowsedNoteCard> _cards(String? items) => [
    if (items != null)
      for (final item in items.split(','))
        if (item.split(':') case [
          final template,
          final deck,
          final cloze,
          final state,
          final suspended,
          final buried,
        ])
          (
            template: _templateIds[template] ??= studyCardTemplateIdConverter
                .fromSql(_bytes(template)),
            deck: _deckIds[deck] ??= deckIdConverter.fromSql(_bytes(deck)),
            cloze: int.parse(cloze),
            state: state.isEmpty
                ? StudyCardState.newCard
                : StudyCardState.values.byName(state),
            suspended: suspended == '1',
            buriedUntil: buried.isEmpty
                ? null
                : const UtcMillisConverter().fromSql(int.parse(buried)),
          ),
  ];

  Future<List<BrowsedCard>> cards(BrowseQuery query) async {
    final (noteWhere, cardWhere, variables) = await _filters(query);
    final rows = await _db
        .customSelect(
          'SELECT c.note_id, c.template_id, c.deck_id, c.cloze, c.suspended, '
          'c.buried_until, s.state, s.due, s.review_count, s.lapses, '
          '$_sortText AS sort_text '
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
          reviewCount: r.read<int?>('review_count') ?? 0,
          lapses: r.read<int?>('lapses') ?? 0,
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

  /// The indexed plain text of note `n`'s first non-empty live field after
  /// its first field.
  static const _previewText =
      '(SELECT ns.plain_text FROM note_fields f '
      'JOIN field_definitions d ON d.id = f.field_id '
      'JOIN note_search ns ON ns.rowid = f.rowid '
      'WHERE f.note_id = n.id AND f.deleted = 0 AND d.deleted = 0 '
      "AND ns.plain_text <> '' "
      'AND d.position > (SELECT p FROM first_fields '
      'WHERE first_fields.note_type_id = n.note_type_id) '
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
