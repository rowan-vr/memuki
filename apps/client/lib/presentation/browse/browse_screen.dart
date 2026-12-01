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
import '../components/pressable.dart';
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
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'browse_note_list.dart';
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

/// Which presentation the browser shows on this device, `basic` (the
/// default) or `advanced`, and the order Basic lists notes in.
const browseModeKey = 'browse.mode';
const browseBasicSortKey = 'browse.basicSort';

/// The orders the Basic browser offers.
enum BasicSort { newest, oldest, alphabetical }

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

  /// Basic lists notes simply; Advanced is the full table of notes or cards.
  /// The two share the search, deck and tag filters, the selection, and the
  /// editor. Advanced's own filters, columns, and sorting are kept while
  /// Basic shows, but never apply to it.
  bool _basic = true;
  BasicSort _basicSort = BasicSort.newest;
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

  /// Column widths and the built-in columns hidden in each mode, by id.
  final _widths = <String, double>{};
  final _hidden = <bool, Set<String>>{
    false: {},
    true: {for (final c in BrowseColumn.hiddenForCards) c.id},
  };

  /// Sidebar sections collapsed, by [BrowseSection.name].
  final _collapsedSections = <String>{};

  /// Field columns shown or hidden from the columns menu; the others follow
  /// [_fieldShownByDefault].
  final _fieldShown = <String, bool>{};
  final _sort = <bool, BrowseSort?>{false: null, true: null};

  /// The rows last loaded, kept while a changed query loads, and them sorted.
  List<Object> _loaded = const [];
  List<Object> _rows = const [];
  Object? _rowsSortedBy;
  Map<Object, Object> _rowsByKey = const {};

  bool get _apple =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// What applies in the current mode: Basic shows notes, unfiltered by
  /// note type or card state.
  bool get _showCards => !_basic && _cards;
  NoteTypeId? get _activeNoteType => _basic ? null : _noteTypeId;
  CardFilter? get _activeCardFilter => _basic ? null : _cardFilter;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(devicePreferencesProvider);
    _basic = prefs.getString(browseModeKey) != 'advanced';
    _basicSort =
        BasicSort.values
            .where((s) => s.name == prefs.getString(browseBasicSortKey))
            .firstOrNull ??
        BasicSort.newest;
    _loadLayout();
  }

  /// Switches presentation. A selection of cards becomes one of their notes;
  /// notes stay selected unless Advanced shows cards, where the editor stays
  /// open on the note.
  void _setMode(bool basic) {
    if (basic == _basic) return;
    final wasCards = _showCards;
    setState(() {
      _basic = basic;
      if (wasCards != _showCards) {
        Object? toNote(Object? key) => key == null ? null : _noteOf(key);
        _selection = _showCards
            ? {}
            : {for (final k in _selection) ?_noteOf(k)};
        _cursor = _showCards ? null : toNote(_cursor);
        _anchor = _showCards ? null : toNote(_anchor);
        // The rows change kind; the old ones must not show meanwhile.
        _loaded = const [];
        _rows = const [];
      }
    });
    unawaited(
      ref
          .read(devicePreferencesProvider)
          .setString(browseModeKey, basic ? 'basic' : 'advanced'),
    );
  }

  /// Shows note rows or card rows in Advanced. The editor stays open.
  void _setCards(bool cards) => setState(() {
    if (cards == _cards) return;
    _cards = cards;
    _loaded = const [];
    _rows = const [];
    _selection = {};
    _cursor = null;
    _anchor = null;
  });

  void _setBasicSort(BasicSort sort) {
    setState(() => _basicSort = sort);
    unawaited(
      ref
          .read(devicePreferencesProvider)
          .setString(browseBasicSortKey, sort.name),
    );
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
      _sidebarWidth = ((json['sidebar'] as num?)?.toDouble() ?? _sidebarDefault)
          .clamp(_sidebarMin, _sidebarMax);
      for (final MapEntry(:key, :value)
          in (json['widths'] as Map<String, dynamic>? ?? {}).entries) {
        _widths[key] = (value as num).toDouble();
      }
      for (final MapEntry(:key, :value)
          in (json['fields'] as Map<String, dynamic>? ?? {}).entries) {
        _fieldShown[key] = value as bool;
      }
      _collapsedSections.addAll([
        for (final name in json['collapsed'] as List<dynamic>? ?? const [])
          name as String,
      ]);
      final hidden = json['hidden'] as Map<String, dynamic>? ?? {};
      final sorts = json['sort'] as Map<String, dynamic>? ?? {};
      for (final (cards, name) in [(false, 'notes'), (true, 'cards')]) {
        if (hidden[name] case final List<dynamic> ids) {
          _hidden[cards] = {for (final id in ids) id as String};
        }
        _sort[cards] = switch (sorts[name]) {
          {'column': final String id, 'ascending': final bool ascending} => (
            column: id,
            ascending: ascending,
          ),
          _ => null,
        };
      }
    } on Object {
      // A layout saved by another version, or damaged: start from the
      // defaults rather than fail to open.
    }
  }

  void _saveLayout() {
    Map<String, Object?> sort(BrowseSort s) => {
      'column': s.column,
      'ascending': s.ascending,
    };
    unawaited(
      ref
          .read(devicePreferencesProvider)
          .setString(
            browseLayoutKey,
            jsonEncode({
              'sidebar': _sidebarWidth,
              'widths': _widths,
              'fields': _fieldShown,
              'collapsed': [..._collapsedSections],
              'hidden': {
                'notes': [..._hidden[false]!],
                'cards': [..._hidden[true]!],
              },
              'sort': {
                if (_sort[false] case final s?) 'notes': sort(s),
                if (_sort[true] case final s?) 'cards': sort(s),
              },
            }),
          ),
    );
  }

  /// The selected note type's fields after the first, which is the sort
  /// field, as columns; none without a note type filter.
  List<FieldColumn> _fieldColumns(List<NoteType> types) => [
    for (final field
        in types
                .where((t) => t.id == _noteTypeId)
                .firstOrNull
                ?.fields
                .skip(1) ??
            const <FieldDefinition>[])
      FieldColumn(field),
  ];

  /// The first two field columns are shown until changed in the menu.
  bool _fieldShownByDefault(List<FieldColumn> fields, FieldColumn column) =>
      _fieldShown[column.id] ?? fields.indexOf(column) < 2;

  void _toggleColumn(TableColumn column, List<FieldColumn> fields) {
    setState(() {
      if (column is FieldColumn) {
        _fieldShown[column.id] = !_fieldShownByDefault(fields, column);
      } else {
        final hidden = _hidden[_cards]!;
        if (!hidden.remove(column.id)) hidden.add(column.id);
      }
    });
    _saveLayout();
  }

  /// Sorts by [column], then the other way, then back to newest first.
  void _sortBy(TableColumn column) {
    final current = _sort[_cards];
    final id = column.id;
    setState(() {
      _sort[_cards] = switch (current) {
        (column: final c, ascending: true) when c == id => (
          column: id,
          ascending: false,
        ),
        (column: final c, ascending: false) when c == id => null,
        _ => (column: id, ascending: true),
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
      _activeNoteType != null ||
      _tagId != null ||
      _activeCardFilter != null;

  /// Clears the search and the filters the current mode shows.
  void _clearFilters() {
    _clearSearch();
    setState(() {
      _deckId = null;
      _tagId = null;
      if (!_basic) {
        _noteTypeId = null;
        _cardFilter = null;
      }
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
      noteTypeId: _activeNoteType,
      tagId: _tagId,
      cardFilter: _activeCardFilter,
    );
    final List<Object>? loaded = _showCards
        ? ref.watch(browseCardsProvider(query)).value
        : ref.watch(browseNotesProvider(query)).value;
    final cells = BrowseCells(
      l10n: l10n,
      locale: Localizations.localeOf(context).toLanguageTag(),
      noteTypes: types,
      deckNames: {for (final (d, _) in deckTree) d.id: d.name},
      now: DateTime.now(),
    );
    final fields = _fieldColumns(types);
    final columns = <TableColumn>[
      BrowseColumn.sortField,
      ...fields,
      ...(_cards ? BrowseColumn.forCards : BrowseColumn.forNotes).skip(1),
    ];
    final hidden = {
      ..._hidden[_cards]!,
      for (final f in fields)
        if (!_fieldShownByDefault(fields, f)) f.id,
    };
    final source = loaded ?? _loaded;
    final sort = _sort[_cards];
    final Object order = _basic ? _basicSort : (_showCards, sort);
    // Sorted again only when the rows or the order change, not for every
    // selection.
    if (!identical(source, _loaded) || order != _rowsSortedBy) {
      _loaded = source;
      _rowsSortedBy = order;
      _rows = !_basic
          ? cells.sorted(source, sort, columns)
          : switch (_basicSort) {
              BasicSort.newest => source,
              BasicSort.oldest => source.reversed.toList(),
              BasicSort.alphabetical => cells.sorted(source, (
                column: BrowseColumn.sortField.id,
                ascending: true,
              ), columns),
            };
      _rowsByKey = {for (final r in _rows) _keyOf(r): r};
    }

    final panel = !beside
        ? null
        : _selection.length > 1
        ? _SelectionSummary(
            count: _selection.length,
            cards: _showCards,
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

    // A workspace rather than a page: no app bar across the top. The title
    // and back button head the sidebar, or the toolbar without one.
    return Scaffold(
      backgroundColor: context.colors.background,
      body: SafeArea(
        bottom: false,
        child: CallbackShortcuts(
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
            const SingleActivator(
              LogicalKeyboardKey.arrowUp,
              shift: true,
            ): () =>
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
                    child: ColoredBox(
                      color: context.colors.surface,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Padding(
                            padding: EdgeInsets.fromLTRB(
                              Spacing.sm,
                              _barTop,
                              Spacing.sm,
                              0,
                            ),
                            child: _TitleBar(),
                          ),
                          Expanded(
                            child: BrowseSidebar(
                              basic: _basic,
                              decks: deckTree,
                              noteTypes: types,
                              tags: tagTree,
                              deckId: _deckId,
                              noteTypeId: _activeNoteType,
                              tagId: _tagId,
                              cardFilter: _activeCardFilter,
                              onDeck: (id) => setState(() => _deckId = id),
                              onNoteType: (id) =>
                                  setState(() => _noteTypeId = id),
                              onTag: (id) => setState(() => _tagId = id),
                              onCardFilter: (f) =>
                                  setState(() => _cardFilter = f),
                              collapsed: _collapsedSections,
                              onToggleSection: (section) {
                                setState(() {
                                  if (!_collapsedSections.remove(
                                    section.name,
                                  )) {
                                    _collapsedSections.add(section.name);
                                  }
                                });
                                _saveLayout();
                              },
                              onClear: () => setState(() {
                                _deckId = null;
                                _tagId = null;
                                if (!_basic) {
                                  _noteTypeId = null;
                                  _cardFilter = null;
                                }
                              }),
                            ),
                          ),
                        ],
                      ),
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
                      _toolbar(
                        context,
                        deckTree,
                        types,
                        tagTree,
                        loaded,
                        title: !sidebar,
                        columnsMenu: BrowseColumnsMenu(
                          columns: [
                            for (final c in columns)
                              if (c != BrowseColumn.sortField) c,
                          ],
                          hidden: hidden,
                          onToggle: (column) => _toggleColumn(column, fields),
                        ),
                      ),
                      if (_basic)
                        Expanded(
                          child: BrowseNoteList(
                            rows: _rows,
                            deckNames: cells.deckNames,
                            // The deck is worth showing until one is chosen.
                            showDeck: _deckId == null,
                            untitled: l10n.browseUntitled,
                            isSelected: (i) =>
                                _selection.contains(_keyOf(_rows[i])),
                            cursor: _rows.indexWhere(
                              (r) => _keyOf(r) == _cursor,
                            ),
                            cursorKey: _cursorRowKey,
                            onTap: (i) => _tap(i, beside: beside),
                            empty: loaded == null ? null : _empty(context),
                          ),
                        )
                      else
                        Expanded(
                          child: BrowseTable(
                            rows: _rows,
                            columns: columns,
                            hidden: hidden,
                            widths: _widths,
                            sort: sort,
                            cells: cells,
                            isSelected: (i) =>
                                _selection.contains(_keyOf(_rows[i])),
                            cursor: _rows.indexWhere(
                              (r) => _keyOf(r) == _cursor,
                            ),
                            cursorKey: _cursorRowKey,
                            onTap: (i) => _tap(i, beside: beside),
                            onSort: _sortBy,
                            onResize: (column, width) => setState(
                              () => _widths[column.id] = width.clamp(
                                BrowseColumn.resizeMin,
                                600,
                              ),
                            ),
                            onResized: _saveLayout,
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
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    List<(Deck, int)> decks,
    List<NoteType> types,
    List<(Tag, int)> tags,
    List<Object>? loaded, {
    required bool title,
    required Widget columnsMenu,
  }) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    ToneColors? active(Object? filter) => filter == null ? null : colors.accent;
    final modes = [
      Choice(true, l10n.browseModeBasic),
      Choice(false, l10n.browseModeAdvanced),
    ];
    final rowKinds = [
      Choice(false, l10n.browseNotes),
      Choice(true, l10n.browseCards),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // Too narrow for the switches' labels side by side: they become
        // menus, the view switch first.
        final compact = constraints.maxWidth < (_basic ? 520 : 720);
        final tight = !_basic && constraints.maxWidth < 600;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.md,
            _barTop,
            Spacing.md,
            Spacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (title) ...[
                    const _TitleBar(),
                    const SizedBox(width: Spacing.md),
                  ],
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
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
                    ),
                  ),
                  if (!_basic) ...[
                    const SizedBox(width: Spacing.md),
                    if (tight)
                      MenuChip<bool>(
                        height: _controlHeight,
                        semanticLabel: l10n.browseShow,
                        tone: colors.accent,
                        choices: rowKinds,
                        selected: _cards,
                        onSelected: _setCards,
                      )
                    else
                      Semantics(
                        label: l10n.browseShow,
                        child: SegmentedChoice<bool>(
                          height: _controlHeight,
                          tone: colors.accent,
                          choices: rowKinds,
                          selected: _cards,
                          onSelected: _setCards,
                        ),
                      ),
                  ],
                  const SizedBox(width: Spacing.md),
                  // Neutral, unlike the accented notes/cards switch beside it:
                  // it changes the whole browser, not what the rows are. A menu
                  // where the line is too narrow for both labels.
                  if (compact)
                    MenuChip<bool>(
                      height: _controlHeight,
                      semanticLabel: l10n.browseMode,
                      choices: modes,
                      selected: _basic,
                      onSelected: _setMode,
                    )
                  else
                    Semantics(
                      label: l10n.browseMode,
                      child: SegmentedChoice<bool>(
                        height: _controlHeight,
                        choices: modes,
                        selected: _basic,
                        onSelected: _setMode,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Spacing.md - 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        MenuChip<DeckId?>(
                          height: _chipHeight,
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
                        if (!_basic)
                          MenuChip<NoteTypeId?>(
                            height: _chipHeight,
                            semanticLabel: l10n.browseNoteType,
                            tone: active(_noteTypeId),
                            choices: [
                              Choice(null, l10n.browseAllNoteTypes),
                              for (final type in types)
                                Choice(type.id, type.name),
                            ],
                            selected: _noteTypeId,
                            onSelected: (id) =>
                                setState(() => _noteTypeId = id),
                          ),
                        if (tags.isNotEmpty)
                          MenuChip<TagId?>(
                            height: _chipHeight,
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
                        if (_basic)
                          MenuChip<BasicSort>(
                            height: _chipHeight,
                            semanticLabel: l10n.browseSort,
                            choices: [
                              Choice(BasicSort.newest, l10n.browseSortNewest),
                              Choice(BasicSort.oldest, l10n.browseSortOldest),
                              Choice(
                                BasicSort.alphabetical,
                                l10n.browseSortAlphabetical,
                              ),
                            ],
                            selected: _basicSort,
                            onSelected: _setBasicSort,
                          )
                        else
                          MenuChip<CardFilter?>(
                            height: _chipHeight,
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
                  const SizedBox(width: Spacing.md),
                  SizedBox(
                    height: _chipHeight,
                    child: Row(
                      children: [
                        // Announced when it changes, so a search is heard to have done
                        // something.
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            loaded == null
                                ? ''
                                : _showCards
                                ? l10n.browseCardCount(_rows.length)
                                : l10n.browseNoteCount(_rows.length),
                            style: context.type.row.copyWith(
                              color: colors.textMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (!_basic) ...[
                          const SizedBox(width: Spacing.xs),
                          columnsMenu,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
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

/// Where the first line of the sidebar and toolbar starts, so it lines up
/// with the header of the editor beside them.
const _barTop = Spacing.sm;

/// Heights of the toolbar's controls: the search line, and the filter line.
const _controlHeight = 40.0;
const _chipHeight = 34.0;

/// The browser's title, after a back button when there is somewhere to go
/// back to. Compact, as a desktop window's header is.
class _TitleBar extends StatelessWidget {
  const _TitleBar();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final canGoBack = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final radius = BorderRadius.circular(Radii.xs);
    return SizedBox(
      height: 40,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canGoBack) ...[
            Pressable(
              onPressed: () => Navigator.of(context).maybePop(),
              semanticLabel: MaterialLocalizations.of(context)
                  .backButtonTooltip,
              borderRadius: radius,
              builder: (context, state) => Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: state.pressed
                      ? colors.border
                      : state.hovered
                      ? colors.surfaceSunken
                      : null,
                  borderRadius: radius,
                ),
                child: Icon(
                  MemukiIcons.back,
                  size: 18,
                  color: state.hovered ? colors.text : colors.textMuted,
                ),
              ),
            ),
            const SizedBox(width: Spacing.xs),
          ] else
            const SizedBox(width: Spacing.xs),
          Semantics(
            header: true,
            child: Text(l10n.navBrowse, style: context.type.bodyStrong),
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
