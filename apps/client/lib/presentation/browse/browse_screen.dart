import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HardwareKeyboard, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/menu.dart';
import '../components/resize_handle.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../note_types/note_types_screen.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/breakpoints.dart';
import '../theme/memuki_colors.dart';
import '../theme/spacing.dart';
import 'browse_sidebar.dart';
import 'browse_table.dart';
import 'card_state_mark.dart';

final browseNotesProvider = StreamProvider.autoDispose
    .family<List<BrowsedNote>, BrowseQuery>(
      (ref, query) => ref.watch(browseRepositoryProvider).watchNotes(query),
    );

final browseCardsProvider = StreamProvider.autoDispose
    .family<List<BrowsedCard>, BrowseQuery>(
      (ref, query) => ref.watch(browseRepositoryProvider).watchCards(query),
    );

final tagsProvider = StreamProvider.family<List<Tag>, CollectionId>(
  (ref, collection) => ref.watch(tagRepositoryProvider).watchTags(collection),
);

/// Where the browser's layout is kept on this device: sidebar width,
/// column widths, hidden columns, and sorting.
const browseLayoutKey = 'browse.layout';

const _sidebarDefault = 280.0;
const _sidebarMin = 200.0;
const _sidebarMax = 420.0;
const _editorWidth = 560.0;

/// From this width, the selected note is edited beside the table.
const _editorBesideWidth = 1200.0;

/// How long typing pauses before the search runs, so a broad search does
/// not run again for every key.
const _searchDelay = Duration(milliseconds: 250);

/// Searches the notes or cards of the active collection by the text of their
/// fields, filtered by deck, note type, tag, and card state. Covers the whole
/// window. The filters are chips above the table, which always show what is
/// filtered; on wide windows a sidebar of decks, note types, tags, and card
/// states sets them too.
///
/// Rows select as in desktop lists: a click selects one, Ctrl-click (⌘ on
/// macOS) adds or removes one, and Shift-click selects a range. With one
/// selected, the note is edited beside the table; with several, a summary
/// takes its place.
///
/// Keys: ↑ and ↓ move the selection and Shift extends it, Ctrl+A selects
/// every row, Enter opens the selected note on narrow windows, Ctrl+F goes
/// to the search box, and Escape clears the search when it has focus, then a
/// selection of several, then closes the editor.
class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key});

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _tableFocus = FocusNode();
  final _cursorRowKey = GlobalKey();
  final _editorDirty = ValueNotifier(false);
  Timer? _searchTimer;

  /// The search text the table shows, which follows [_search] after
  /// [_searchDelay].
  String _text = '';
  bool _cards = false;
  DeckId? _deckId;
  NoteTypeId? _noteTypeId;
  TagId? _tagId;
  CardFilter? _cardFilter;

  /// The selected rows, by note in note rows and by card in card rows.
  Set<Object> _selection = {};

  /// The row Shift extends a selection from, and the row the keyboard is on.
  Object? _anchor;
  Object? _cursor;

  /// The note in the editor beside the table. It stays open when switching
  /// between note and card rows.
  NoteId? _editing;

  double _sidebarWidth = _sidebarDefault;
  final _widths = <BrowseColumn, double>{};
  final _hidden = <bool, Set<BrowseColumn>>{
    false: {},
    true: {...BrowseColumn.hiddenForCards},
  };
  final _sort = <bool, BrowseSort?>{false: null, true: null};

  /// The rows last loaded, kept while a changed query loads, and them sorted.
  List<Object> _loaded = const [];
  List<Object> _rows = const [];
  BrowseSort? _rowsSortedBy;
  Map<Object, Object> _rowsByKey = const {};

  bool get _apple =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    _loadLayout();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _tableFocus.dispose();
    _editorDirty.dispose();
    super.dispose();
  }

  // Layout

  void _loadLayout() {
    final saved = ref
        .read(devicePreferencesProvider)
        .getString(browseLayoutKey);
    if (saved == null) return;
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      BrowseColumn? column(Object? name) =>
          BrowseColumn.values.where((c) => c.name == name).firstOrNull;
      BrowseSort? sort(Object? value) => switch (value) {
        {'column': final String name, 'ascending': final bool ascending}
            when column(name) != null =>
          (column: column(name)!, ascending: ascending),
        _ => null,
      };
      _sidebarWidth = ((json['sidebar'] as num?)?.toDouble() ?? _sidebarDefault)
          .clamp(_sidebarMin, _sidebarMax);
      for (final MapEntry(:key, :value)
          in (json['widths'] as Map<String, dynamic>? ?? {}).entries) {
        if (column(key) case final c?) _widths[c] = (value as num).toDouble();
      }
      final hidden = json['hidden'] as Map<String, dynamic>? ?? {};
      for (final (cards, name) in [(false, 'notes'), (true, 'cards')]) {
        if (hidden[name] case final List<dynamic> names) {
          _hidden[cards] = {for (final n in names) ?column(n)};
        }
        _sort[cards] = sort((json['sort'] as Map<String, dynamic>?)?[name]);
      }
    } on Object {
      // A layout saved by another version, or damaged: start from the
      // defaults rather than fail to open.
    }
  }

  void _saveLayout() {
    Map<String, Object?> sort(BrowseSort? s) => {
      'column': s?.column.name,
      'ascending': s?.ascending,
    };
    unawaited(
      ref
          .read(devicePreferencesProvider)
          .setString(
            browseLayoutKey,
            jsonEncode({
              'sidebar': _sidebarWidth,
              'widths': {
                for (final MapEntry(:key, :value) in _widths.entries)
                  key.name: value,
              },
              'hidden': {
                'notes': [for (final c in _hidden[false]!) c.name],
                'cards': [for (final c in _hidden[true]!) c.name],
              },
              'sort': {
                if (_sort[false] case final s?) 'notes': sort(s),
                if (_sort[true] case final s?) 'cards': sort(s),
              },
            }),
          ),
    );
  }

  /// Sorts by [column], then the other way, then back to newest first.
  void _sortBy(BrowseColumn column) {
    final current = _sort[_cards];
    setState(() {
      _sort[_cards] = switch (current) {
        (column: final c, ascending: true) when c == column => (
          column: column,
          ascending: false,
        ),
        (column: final c, ascending: false) when c == column => null,
        _ => (column: column, ascending: true),
      };
    });
    _saveLayout();
  }

  // Search and filters

  void _typed(String text) {
    setState(() {}); // Shows or hides the clear button.
    _searchTimer?.cancel();
    _searchTimer = Timer(_searchDelay, () {
      if (mounted) setState(() => _text = text);
    });
  }

  void _clearSearch() {
    _searchTimer?.cancel();
    _search.clear();
    setState(() => _text = '');
  }

  bool get _filtered =>
      _search.text.trim().isNotEmpty ||
      _deckId != null ||
      _noteTypeId != null ||
      _tagId != null ||
      _cardFilter != null;

  void _clearFilters() {
    _clearSearch();
    setState(() {
      _deckId = null;
      _noteTypeId = null;
      _tagId = null;
      _cardFilter = null;
    });
  }

  // Selection

  static Object _keyOf(Object row) => switch (row) {
    final BrowsedNote note => note.id,
    final BrowsedCard card => card.card.id,
    _ => row,
  };

  NoteId? _noteOf(Object key) => switch (_rowsByKey[key]) {
    final BrowsedNote note => note.id,
    final BrowsedCard card => card.card.noteId,
    _ => null,
  };

  /// Selects [keys], asking first when that takes away an editor with
  /// unsaved changes. One row opens its note beside the table; none or
  /// several close it.
  Future<void> _setSelection(
    Set<Object> keys, {
    required Object? cursor,
    Object? anchor,
  }) async {
    final next = keys.length == 1 ? _noteOf(keys.single) : null;
    if (next != _editing && _editorDirty.value) {
      final l10n = AppLocalizations.of(context);
      final discard = await confirm(
        context,
        title: l10n.noteTypeDiscardTitle,
        message: l10n.noteEditorDiscardBody,
        confirm: l10n.noteTypeDiscard,
      );
      if (!discard || !mounted) return;
      _editorDirty.value = false;
    }
    setState(() {
      _selection = keys;
      _cursor = cursor;
      _anchor = anchor ?? cursor;
      _editing = next;
    });
    // Keeps the keys working on the table after a click.
    _tableFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_cursorRowKey.currentContext case final row?) {
        Scrollable.ensureVisible(
          row,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
        Scrollable.ensureVisible(
          row,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
    });
  }

  Set<Object> _range(int from, int to) => {
    for (var i = from < to ? from : to; i <= (from < to ? to : from); i++)
      _keyOf(_rows[i]),
  };

  void _tap(int index, {required bool beside}) {
    final key = _keyOf(_rows[index]);
    final keyboard = HardwareKeyboard.instance;
    final toggle = _apple ? keyboard.isMetaPressed : keyboard.isControlPressed;
    final anchor = _rows.indexWhere((r) => _keyOf(r) == _anchor);
    if (keyboard.isShiftPressed && anchor >= 0) {
      _setSelection(_range(anchor, index), cursor: key, anchor: _anchor);
    } else if (toggle) {
      final keys = {..._selection};
      if (!keys.remove(key)) keys.add(key);
      _setSelection(keys, cursor: key);
    } else if (!beside) {
      _openPage(key);
    } else {
      _setSelection({key}, cursor: key);
    }
  }

  void _openPage(Object key) {
    if (_noteOf(key) case final note?) {
      BrowseNoteRoute(id: note.value).push<void>(context);
    }
  }

  void _move(int step, {required bool extend}) {
    if (_rows.isEmpty) return;
    final at = _rows.indexWhere((r) => _keyOf(r) == _cursor);
    final next = at < 0 ? 0 : (at + step).clamp(0, _rows.length - 1);
    final key = _keyOf(_rows[next]);
    final anchor = _rows.indexWhere((r) => _keyOf(r) == _anchor);
    if (extend && anchor >= 0) {
      _setSelection(_range(anchor, next), cursor: key, anchor: _anchor);
    } else {
      _setSelection({key}, cursor: key);
    }
  }

  void _selectAll() => _setSelection(
    {for (final r in _rows) _keyOf(r)},
    cursor: _cursor,
    anchor: _anchor,
  );

  void _escape() {
    if (_searchFocus.hasFocus && _search.text.isNotEmpty) {
      _clearSearch();
    } else if (_selection.length > 1) {
      _setSelection({}, cursor: null);
    } else if (_editing != null || _selection.isNotEmpty) {
      _setSelection({}, cursor: null);
    }
  }

  void _enter({required bool beside}) {
    if (!beside && _selection.length == 1) _openPage(_selection.single);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collection = ref.watch(activeCollectionProvider(l10n)).value;
    if (collection == null) {
      return Screen(title: l10n.navBrowse, body: const SizedBox.shrink());
    }
    final decks = ref.watch(decksProvider(collection)).value ?? const [];
    final types = ref.watch(noteTypesProvider(collection)).value ?? const [];
    final tags = ref.watch(tagsProvider(collection)).value ?? const [];
    final deckTree = _tree(
      decks,
      (d) => d.id,
      (d) => d.parentId,
      (d) => d.name,
    );
    final tagTree = _tree(tags, (t) => t.id, (t) => t.parentId, (t) => t.name);
    final width = MediaQuery.sizeOf(context).width;
    final sidebar = WindowSize.fromWidth(width) == WindowSize.expanded;
    final beside = width >= _editorBesideWidth;

    final BrowseQuery query = (
      collectionId: collection,
      text: _text,
      deckId: _deckId,
      noteTypeId: _noteTypeId,
      tagId: _tagId,
      cardFilter: _cardFilter,
    );
    final List<Object>? loaded = _cards
        ? ref.watch(browseCardsProvider(query)).value
        : ref.watch(browseNotesProvider(query)).value;
    final cells = BrowseCells(
      l10n: l10n,
      locale: Localizations.localeOf(context).toLanguageTag(),
      noteTypes: types,
      deckNames: {for (final (d, _) in deckTree) d.id: d.name},
      now: DateTime.now(),
    );
    final source = loaded ?? _loaded;
    final sort = _sort[_cards];
    // Sorted again only when the rows or the order change, not for every
    // selection.
    if (!identical(source, _loaded) || sort != _rowsSortedBy) {
      _loaded = source;
      _rowsSortedBy = sort;
      _rows = cells.sorted(source, sort);
      _rowsByKey = {for (final r in _rows) _keyOf(r): r};
    }

    final panel = !beside
        ? null
        : _selection.length > 1
        ? _SelectionSummary(
            count: _selection.length,
            cards: _cards,
            onClear: () => _setSelection({}, cursor: null),
          )
        : switch (_editing) {
            final note? => NoteEditorScreen(
              key: ValueKey(note),
              id: note,
              dirty: _editorDirty,
              onDeleted: () => setState(() {
                _editing = null;
                _selection = {};
              }),
              onClose: () => _setSelection({}, cursor: null),
            ),
            null => null,
          };

    return Screen(
      title: l10n.navBrowse,
      body: CallbackShortcuts(
        bindings: {
          SingleActivator(
            LogicalKeyboardKey.keyF,
            control: !_apple,
            meta: _apple,
          ): _searchFocus.requestFocus,
          SingleActivator(
            LogicalKeyboardKey.keyA,
            control: !_apple,
            meta: _apple,
          ): _selectAll,
          const SingleActivator(LogicalKeyboardKey.escape): _escape,
          const SingleActivator(LogicalKeyboardKey.enter): () =>
              _enter(beside: beside),
          // Text fields handle these keys themselves, so they only arrive
          // from outside them.
          const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
              _move(1, extend: false),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
              _move(-1, extend: false),
          const SingleActivator(
            LogicalKeyboardKey.arrowDown,
            shift: true,
          ): () =>
              _move(1, extend: true),
          const SingleActivator(LogicalKeyboardKey.arrowUp, shift: true): () =>
              _move(-1, extend: true),
        },
        child: Focus(
          focusNode: _tableFocus,
          autofocus: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sidebar) ...[
                SizedBox(
                  width: _sidebarWidth,
                  child: BrowseSidebar(
                    decks: deckTree,
                    noteTypes: types,
                    tags: tagTree,
                    deckId: _deckId,
                    noteTypeId: _noteTypeId,
                    tagId: _tagId,
                    cardFilter: _cardFilter,
                    onDeck: (id) => setState(() => _deckId = id),
                    onNoteType: (id) => setState(() => _noteTypeId = id),
                    onTag: (id) => setState(() => _tagId = id),
                    onCardFilter: (f) => setState(() => _cardFilter = f),
                    onClear: () => setState(() {
                      _deckId = null;
                      _noteTypeId = null;
                      _tagId = null;
                      _cardFilter = null;
                    }),
                  ),
                ),
                ResizeHandle(
                  semanticLabel: l10n.browseResizeSidebar,
                  onResize: (dx) => setState(
                    () => _sidebarWidth = (_sidebarWidth + dx).clamp(
                      _sidebarMin,
                      _sidebarMax,
                    ),
                  ),
                  onResized: _saveLayout,
                ),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _toolbar(context, deckTree, types, tagTree, loaded),
                    Expanded(
                      child: BrowseTable(
                        rows: _rows,
                        columns: _cards
                            ? BrowseColumn.forCards
                            : BrowseColumn.forNotes,
                        hidden: _hidden[_cards]!,
                        widths: _widths,
                        sort: sort,
                        cells: cells,
                        isSelected: (i) =>
                            _selection.contains(_keyOf(_rows[i])),
                        cursor: _rows.indexWhere((r) => _keyOf(r) == _cursor),
                        cursorKey: _cursorRowKey,
                        onTap: (i) => _tap(i, beside: beside),
                        onSort: _sortBy,
                        onResize: (column, delta) => setState(
                          () => _widths[column] =
                              ((_widths[column] ?? column.width) + delta).clamp(
                                BrowseColumn.minWidth,
                                600,
                              ),
                        ),
                        onResized: _saveLayout,
                        onToggleColumn: (column) {
                          setState(() {
                            final hidden = _hidden[_cards]!;
                            if (!hidden.remove(column)) hidden.add(column);
                          });
                          _saveLayout();
                        },
                        empty: loaded == null ? null : _empty(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (panel != null) ...[
                VerticalDivider(width: 1, color: context.colors.border),
                SizedBox(width: _editorWidth, child: panel),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    List<(Deck, int)> decks,
    List<NoteType> types,
    List<(Tag, int)> tags,
    List<Object>? loaded,
  ) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    ToneColors? active(Object? filter) => filter == null ? null : colors.accent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.sm,
        Spacing.md,
        Spacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextInput(
                  controller: _search,
                  label: l10n.browseSearch,
                  icon: MemukiIcons.search,
                  focusNode: _searchFocus,
                  onChanged: _typed,
                  onClear: _search.text.isEmpty ? null : _clearSearch,
                  clearLabel: l10n.browseClearSearch,
                  shortcut: _apple ? '⌘F' : 'Ctrl+F',
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Semantics(
                label: l10n.browseShow,
                child: SegmentedChoice<bool>(
                  tone: colors.accent,
                  choices: [
                    Choice(false, l10n.browseNotes),
                    Choice(true, l10n.browseCards),
                  ],
                  selected: _cards,
                  onSelected: (cards) => setState(() {
                    if (cards == _cards) return;
                    _cards = cards;
                    _loaded = const [];
                    _rows = const [];
                    // Rows are notes or cards; the editor stays open.
                    _selection = {};
                    _cursor = null;
                    _anchor = null;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: Spacing.xs + 2,
                  runSpacing: Spacing.xs + 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    MenuChip<DeckId?>(
                      semanticLabel: l10n.browseDeck,
                      tone: active(_deckId),
                      choices: [
                        Choice(null, l10n.browseAllDecks),
                        for (final (deck, depth) in decks)
                          Choice(
                            deck.id,
                            '${'    ' * depth}${deck.name}',
                            shortLabel: deck.name,
                          ),
                      ],
                      selected: _deckId,
                      onSelected: (id) => setState(() => _deckId = id),
                    ),
                    MenuChip<NoteTypeId?>(
                      semanticLabel: l10n.browseNoteType,
                      tone: active(_noteTypeId),
                      choices: [
                        Choice(null, l10n.browseAllNoteTypes),
                        for (final type in types) Choice(type.id, type.name),
                      ],
                      selected: _noteTypeId,
                      onSelected: (id) => setState(() => _noteTypeId = id),
                    ),
                    if (tags.isNotEmpty)
                      MenuChip<TagId?>(
                        semanticLabel: l10n.browseTag,
                        tone: active(_tagId),
                        choices: [
                          Choice(null, l10n.browseAllTags),
                          for (final (tag, depth) in tags)
                            Choice(
                              tag.id,
                              '${'    ' * depth}${tag.name}',
                              shortLabel: tag.name,
                            ),
                        ],
                        selected: _tagId,
                        onSelected: (id) => setState(() => _tagId = id),
                      ),
                    MenuChip<CardFilter?>(
                      semanticLabel: l10n.browseCardState,
                      tone: active(_cardFilter),
                      choices: [
                        Choice(null, l10n.browseAnyState),
                        for (final state in CardFilter.values)
                          Choice(
                            state,
                            cardStateLabel(l10n, state),
                            shortLabel: cardStateLabel(l10n, state),
                          ),
                      ],
                      selected: _cardFilter,
                      onSelected: (f) => setState(() => _cardFilter = f),
                    ),
                    if (_filtered)
                      QuietButton(
                        label: l10n.browseClearAll,
                        icon: MemukiIcons.close,
                        onPressed: _clearFilters,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              // Announced when it changes, so a search is heard to have done
              // something.
              Semantics(
                liveRegion: true,
                child: Text(
                  loaded == null ? '' : l10n.browseCount(_rows.length),
                  style: context.type.caption.copyWith(
                    color: colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unfiltered = !_filtered;
    return Padding(
      padding: const EdgeInsets.all(Spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            unfiltered ? l10n.browseEmpty : l10n.browseNoMatches,
            style: context.type.body.copyWith(color: context.colors.textMuted),
          ),
          const SizedBox(height: Spacing.md),
          if (unfiltered)
            Button(
              label: l10n.homeAddNote,
              icon: MemukiIcons.add,
              onPressed: () => const NewNoteRoute().go(context),
            )
          else
            QuietButton(
              label: l10n.browseClearFilters,
              onPressed: _clearFilters,
            ),
        ],
      ),
    );
  }
}

/// Takes the editor's place while several rows are selected.
class _SelectionSummary extends StatelessWidget {
  const _SelectionSummary({
    required this.count,
    required this.cards,
    required this.onClear,
  });

  final int count;
  final bool cards;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return ColoredBox(
      color: colors.background,
      child: Padding(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                cards
                    ? l10n.browseSelectedCards(count)
                    : l10n.browseSelectedNotes(count),
                style: context.type.heading,
              ),
            ),
            const SizedBox(height: Spacing.xs),
            Text(
              l10n.browseSelectionHint,
              style: context.type.caption.copyWith(color: colors.textMuted),
            ),
            const SizedBox(height: Spacing.md),
            QuietButton(label: l10n.browseClearSelection, onPressed: onClear),
          ],
        ),
      ),
    );
  }
}

/// [items] in tree order, each after its parent and siblings by name, with
/// their depth. Items whose parent is missing are roots.
List<(T, int)> _tree<T, I>(
  List<T> items,
  I Function(T) id,
  I? Function(T) parent,
  String Function(T) name,
) {
  final ids = {for (final item in items) id(item)};
  final children = <I?, List<T>>{};
  for (final item in items) {
    final p = parent(item);
    (children[ids.contains(p) ? p : null] ??= []).add(item);
  }
  final out = <(T, int)>[];
  void walk(I? parentId, int depth) {
    final level = [...?children[parentId]]
      ..sort((a, b) => name(a).compareTo(name(b)));
    for (final item in level) {
      out.add((item, depth));
      // A cycle in corrupt data has no root, so it is never reached.
      if (depth < 64) walk(id(item), depth + 1);
    }
  }

  walk(null, 0);
  return out;
}
