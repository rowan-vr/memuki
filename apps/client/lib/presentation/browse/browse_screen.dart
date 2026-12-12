import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HardwareKeyboard, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/empty_state.dart';
import '../components/icons.dart';
import '../components/menu.dart';
import '../components/pressable.dart';
import '../components/resize_handle.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../note_types/note_types_screen.dart';
import '../notes/note_editor_screen.dart';
import '../notes/tag_editor.dart';
import '../routing/router.dart';
import '../shell/native_tab_bar.dart';
import '../shell/native_top_bar.dart';
import '../theme/app_theme.dart';
import '../theme/breakpoints.dart';
import '../theme/memuki_colors.dart';
import '../theme/memuki_type.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'basic_browse_view.dart';
import 'browse_sidebar.dart';
import 'browse_table.dart';
import 'card_state_mark.dart';
import 'selection_actions.dart';

final browseNotesProvider = StreamProvider.autoDispose
    .family<List<BrowsedNote>, BrowseQuery>(
      (ref, query) => ref.watch(browseRepositoryProvider).watchNotes(query),
    );

final browseCardsProvider = StreamProvider.autoDispose
    .family<List<BrowsedCard>, BrowseQuery>(
      (ref, query) => ref.watch(browseRepositoryProvider).watchCards(query),
    );

/// Where the browser's layout is kept on this device: sidebar width,
/// column widths, hidden columns, and sorting.
const browseLayoutKey = 'browse.layout';

/// The order Basic lists notes in on this device.
const browseBasicSortKey = 'browse.basicSort';

/// The orders the Basic browser offers. The last three are of cards only.
enum BasicSort {
  newest,
  oldest,
  alphabetical,
  nextReview,
  mostReviewed,
  mostForgotten;

  bool get ofCards => index >= nextReview.index;
}

const _sidebarDefault = 280.0;
const _sidebarMin = 200.0;
const _sidebarMax = 420.0;
const _editorWidth = 560.0;

/// From this width, the selected note is edited beside the table.
const _editorBesideWidth = 1200.0;

/// How long typing pauses before the search runs, so a broad search does
/// not run again for every key.
const _searchDelay = Duration(milliseconds: 250);

/// A deck for Basic to filter to when it next shows, set from the Decks
/// screen's deck menu.
final browseDeckProvider = NotifierProvider<BrowseDeck, DeckId?>(
  BrowseDeck.new,
);

class BrowseDeck extends Notifier<DeckId?> {
  @override
  DeckId? build() => null;

  void set(DeckId? deck) => state = deck;
}

/// What Basic and Advanced hand each other when switching: the search, the
/// shared filters, what the rows are, and the selection.
typedef BrowseSession = ({
  String text,
  bool cards,
  DeckId? deckId,
  NoteTypeId? noteTypeId,
  TagId? tagId,
  CardFilter? cardFilter,
  Set<Object> selection,
  Object? cursor,
  NoteId? editing,
});

/// Searches the notes or cards of the active collection by the text of their
/// fields, filtered by deck, note type, tag, and card state. Basic sits in
/// the app shell; [advanced] covers the whole window, starting from
/// [session]. The filters are chips above the table, which always show what is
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
  const BrowseScreen({super.key, this.advanced = false, this.session});

  final bool advanced;
  final BrowseSession? session;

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
  /// Switching hands over the search, filters, selection, and the note in
  /// the editor. The note type filter never applies to Basic.
  late final bool _basic = !widget.advanced;

  /// Phones keep to Basic: Advanced's table needs a wider screen.
  bool get _phone => NativeTabBar.isPhone(context);

  /// Bumped when Advanced hands back to Basic, so the editor reloads a note
  /// that may have changed meanwhile.
  int _restores = 0;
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

  /// The active collection and its decks and tags, as last built, for the
  /// actions on a selection.
  CollectionId? _collection;
  List<(Deck, int)> _deckTree = const [];
  List<(Tag, int)> _tagTree = const [];

  /// What the selection acts on, once loaded, and the load for the
  /// selection and rows [_targetOf].
  SelectionTarget? _target;
  Future<SelectionTarget>? _targetLoad;
  (Set<Object>, List<Object>)? _targetOf;

  bool get _apple =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// What applies in the current mode: both show notes or cards; Basic is
  /// unfiltered by note type.
  bool get _showCards => _cards;

  /// Basic's order, newest first where the one chosen is of cards only.
  BasicSort get _activeBasicSort =>
      _basicSort.ofCards && !_cards ? BasicSort.newest : _basicSort;
  NoteTypeId? get _activeNoteType => _basic ? null : _noteTypeId;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(devicePreferencesProvider);
    if (widget.session case final session?) _restore(session);
    if (_basic) _takeDeck(ref.read(browseDeckProvider));
    _basicSort =
        BasicSort.values
            .where((s) => s.name == prefs.getString(browseBasicSortKey))
            .firstOrNull ??
        BasicSort.newest;
    _loadLayout();
  }

  /// Filters to the deck asked for from elsewhere, once.
  void _takeDeck(DeckId? deck) {
    if (deck == null) return;
    _deckId = deck;
    // Cleared after this frame, as providers cannot change while building.
    Future.microtask(() => ref.read(browseDeckProvider.notifier).set(null));
  }

  BrowseSession get _session => (
    text: _search.text,
    cards: _cards,
    deckId: _deckId,
    noteTypeId: _noteTypeId,
    tagId: _tagId,
    cardFilter: _cardFilter,
    selection: _selection,
    cursor: _cursor,
    editing: _editing,
  );

  void _restore(BrowseSession session) {
    _search.text = session.text;
    _text = session.text;
    _cards = session.cards;
    _deckId = session.deckId;
    _noteTypeId = session.noteTypeId;
    _tagId = session.tagId;
    _cardFilter = session.cardFilter;
    _selection = session.selection;
    _cursor = session.cursor;
    _anchor = session.cursor;
    _editing = session.editing;
    // The rows may be of the other kind now.
    _loaded = const [];
    _rows = const [];
  }

  /// Opens Advanced over the whole window, or goes back to Basic, handing
  /// over what shows.
  Future<void> _setMode(bool basic) async {
    if (basic == _basic || !await _discardEdits()) return;
    if (!mounted) return;
    if (basic) {
      // Advanced opened directly has no Basic beneath it to go back to.
      context.canPop()
          ? context.pop(_session)
          : const BrowseRoute().go(context);
      return;
    }
    final back = await AdvancedBrowseRoute($extra: _session)
        .push<BrowseSession>(context);
    if (back != null && mounted) {
      setState(() {
        _restore(back);
        _restores++;
      });
    }
  }

  /// Shows note rows or card rows. The editor stays open.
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
      _cardFilter != null;

  /// Clears the search and the filters the current mode shows.
  void _clearFilters() {
    _clearSearch();
    setState(() {
      _deckId = null;
      _tagId = null;
      _cardFilter = null;
      if (!_basic) _noteTypeId = null;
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

  /// Whether to go ahead with closing the editor, asking first when it has
  /// unsaved changes.
  Future<bool> _discardEdits() async {
    if (!_editorDirty.value) return true;
    final l10n = AppLocalizations.of(context);
    final discard = await confirm(
      context,
      title: l10n.noteTypeDiscardTitle,
      message: l10n.noteEditorDiscardBody,
      confirm: l10n.noteTypeDiscard,
    );
    if (!discard || !mounted) return false;
    _editorDirty.value = false;
    return true;
  }

  /// Selects [keys], asking first when that takes away an editor with
  /// unsaved changes. One row opens its note beside the table; none or
  /// several close it.
  Future<void> _setSelection(
    Set<Object> keys, {
    required Object? cursor,
    Object? anchor,
  }) async {
    final next = keys.length == 1 ? _noteOf(keys.single) : null;
    if (next != _editing && !await _discardEdits()) return;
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
      final card = switch (_rowsByKey[key]) {
        final BrowsedCard c => c.card,
        _ => null,
      };
      final template = card?.templateId.value;
      final cloze = card?.cloze ?? 0;
      _basic
          ? BrowseNoteRoute(
              id: note.value,
              template: template,
              cloze: cloze,
            ).push<void>(context)
          : AdvancedBrowseNoteRoute(
              id: note.value,
              template: template,
              cloze: cloze,
            ).push<void>(context);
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

  /// The selected rows that are still shown: an action can take rows out
  /// of the filter.
  List<Object> get _selectedRows => [
    for (final key in _selection) ?_rowsByKey[key],
  ];

  /// Loads what the selection acts on, again when the selection or the
  /// rows change. A changed selection drops what was loaded for the last
  /// one at once; changed rows keep it until the new load is in.
  Future<SelectionTarget>? _loadTarget() {
    final of = _targetOf;
    if (of != null &&
        identical(of.$1, _selection) &&
        identical(of.$2, _loaded)) {
      return _targetLoad;
    }
    if (of == null || !identical(of.$1, _selection)) _target = null;
    _targetOf = (_selection, _loaded);
    final rows = _selectedRows;
    if (rows.isEmpty) return _targetLoad = null;
    final load = _targetLoad = SelectionTarget.load(ref, rows);
    load.then((target) {
      if (mounted && identical(_targetLoad, load)) {
        setState(() => _target = target);
      }
    });
    return load;
  }

  SelectionActions? _actions(SelectionTarget? target) {
    final collection = _collection;
    if (collection == null || target == null) return null;
    return SelectionActions(
      context: context,
      ref: ref,
      collectionId: collection,
      target: target,
      decks: _deckTree,
      tags: _tagTree,
      onDeleted: () {
        if (!mounted) return;
        _editorDirty.value = false;
        setState(() {
          _editing = null;
          _selection = {};
        });
      },
    );
  }

  /// Opens the actions on the selection at [position]. A row right-clicked
  /// outside the selection is selected alone first.
  Future<void> _contextMenu(int index, Offset position) async {
    final key = _keyOf(_rows[index]);
    if (!_selection.contains(key)) {
      await _setSelection({key}, cursor: key);
      if (!_selection.contains(key) || !mounted) return;
    }
    final selection = _selection;
    final actions = _actions(await _loadTarget());
    if (actions == null || !mounted || !identical(selection, _selection)) {
      return;
    }
    showMenuAt(
      context,
      position,
      actions.menuItems(several: _selection.length > 1),
    );
  }

  /// Opens the actions on the selection from the keyboard, at the row the
  /// keyboard is on.
  void _keyboardMenu() {
    final index = _rows.indexWhere((r) => _keyOf(r) == _cursor);
    final box = _cursorRowKey.currentContext?.findRenderObject() as RenderBox?;
    if (index < 0 || box == null || !_selection.contains(_cursor)) return;
    _contextMenu(index, box.localToGlobal(Offset(Spacing.lg, box.size.height)));
  }

  @override
  Widget build(BuildContext context) {
    if (_basic) {
      ref.listen(
        browseDeckProvider,
        (_, deck) => setState(() => _takeDeck(deck)),
      );
    }
    final l10n = AppLocalizations.of(context);
    final collection = ref.watch(activeCollectionProvider(l10n)).value;
    if (collection == null) {
      return Screen(title: l10n.navBrowse, body: const SizedBox.shrink());
    }
    final loadedDecks = ref.watch(decksProvider(collection)).value;
    final loadedTypes = ref.watch(noteTypesProvider(collection)).value;
    final loadedTags = ref.watch(tagsProvider(collection)).value;
    // Filters left from another collection, or on something since deleted,
    // show everything instead; checked only once each list has loaded.
    if (loadedDecks != null && !loadedDecks.any((d) => d.id == _deckId)) {
      _deckId = null;
    }
    if (loadedTypes != null && !loadedTypes.any((t) => t.id == _noteTypeId)) {
      _noteTypeId = null;
    }
    if (loadedTags != null && !loadedTags.any((t) => t.id == _tagId)) {
      _tagId = null;
    }
    final decks = loadedDecks ?? const [];
    final types = loadedTypes ?? const [];
    final tags = loadedTags ?? const [];
    final deckTree = treeOrder(
      decks,
      (d) => d.id,
      (d) => d.parentId,
      (d) => d.name,
    );
    final tagTree = treeOrder(
      tags,
      (t) => t.id,
      (t) => t.parentId,
      (t) => t.name,
    );
    _collection = collection;
    _deckTree = deckTree;
    _tagTree = tagTree;
    final width = MediaQuery.sizeOf(context).width;
    final wide = WindowSize.fromWidth(width) == WindowSize.expanded;
    final beside = width >= _editorBesideWidth;

    final BrowseQuery query = (
      collectionId: collection,
      text: _text,
      deckId: _deckId,
      noteTypeId: _activeNoteType,
      tagId: _tagId,
      cardFilter: _cardFilter,
    );
    final AsyncValue<List<Object>> loading = _showCards
        ? ref.watch(browseCardsProvider(query))
        : ref.watch(browseNotesProvider(query));
    final failed = loading.hasError && !loading.isLoading;
    final List<Object>? loaded = failed ? const [] : loading.value;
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
    final Object order = _basic
        ? (_showCards, _activeBasicSort)
        : (_showCards, sort);
    // Sorted again only when the rows or the order change, not for every
    // selection.
    if (!identical(source, _loaded) || order != _rowsSortedBy) {
      _loaded = source;
      _rowsSortedBy = order;
      _rows = !_basic
          ? cells.sorted(source, sort, columns)
          : switch (_activeBasicSort) {
              BasicSort.newest => source,
              BasicSort.oldest => source.reversed.toList(),
              BasicSort.alphabetical => cells.sorted(source, (
                column: BrowseColumn.sortField.id,
                ascending: true,
              ), columns),
              BasicSort.nextReview => cells.sorted(source, (
                column: BrowseColumn.due.id,
                ascending: true,
              ), columns),
              BasicSort.mostReviewed => _byMost(source, (c) => c.reviewCount),
              BasicSort.mostForgotten => _byMost(source, (c) => c.lapses),
            };
      _rowsByKey = {for (final r in _rows) _keyOf(r): r};
    }

    _loadTarget();
    final card = switch (_selection.length == 1
        ? _rowsByKey[_selection.single]
        : null) {
      final BrowsedCard c => (c.card.templateId, c.card.cloze),
      _ => null,
    };
    final panel = !beside
        ? null
        : _selection.length > 1
        ? SelectionPanel(
            count: _selectedRows.length,
            cards: _showCards,
            actions: _actions(_target),
            onClear: () => _setSelection({}, cursor: null),
          )
        : switch (_editing) {
            final note? => NoteEditorScreen(
              key: ValueKey((note, _restores)),
              id: note,
              // The card opened, previewed first.
              card: card,
              dirty: _editorDirty,
              onDeleted: () => setState(() {
                _editing = null;
                _selection = {};
              }),
              onClose: () => _setSelection({}, cursor: null),
            ),
            null => null,
          };

    // Basic picks its deck from a chip instead.
    final sidebar = wide && !_basic;
    final titleBar = _TitleBar(onBack: _basic ? null : () => _setMode(true));

    // A workspace rather than a page: no app bar across the top. The title
    // and back button head the sidebar, or the toolbar without one; on a
    // phone, the phone's own top bar.
    final page = Scaffold(
      backgroundColor: context.colors.background,
      body: SafeArea(
        // On a phone, the tab bar is the bottom edge.
        bottom: _phone,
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
            const SingleActivator(LogicalKeyboardKey.contextMenu):
                _keyboardMenu,
            const SingleActivator(LogicalKeyboardKey.f10, shift: true):
                _keyboardMenu,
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
                  // Each pane is its own Tab group, finished before the next.
                  SizedBox(
                    width: _sidebarWidth,
                    child: FocusTraversalGroup(
                      child: ColoredBox(
                        color: context.colors.surface,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                Spacing.sm,
                                _barTop,
                                Spacing.sm,
                                0,
                              ),
                              child: titleBar,
                            ),
                            Expanded(
                              child: BrowseSidebar(
                                decks: deckTree,
                                noteTypes: types,
                                tags: tagTree,
                                deckId: _deckId,
                                noteTypeId: _activeNoteType,
                                tagId: _tagId,
                                cardFilter: _cardFilter,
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
                                  _cardFilter = null;
                                  if (!_basic) _noteTypeId = null;
                                }),
                              ),
                            ),
                          ],
                        ),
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
                  child: FocusTraversalGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _toolbar(
                          context,
                          deckTree,
                          types,
                          tagTree,
                          loaded,
                          title: !sidebar && !_phone ? titleBar : null,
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
                            child: BasicBrowseView(
                              rows: _rows,
                              cells: cells,
                              untitled: l10n.browseUntitled,
                              isSelected: (i) =>
                                  _selection.contains(_keyOf(_rows[i])),
                              cursor: _rows.indexWhere(
                                (r) => _keyOf(r) == _cursor,
                              ),
                              cursorKey: _cursorRowKey,
                              onTap: (i) => _tap(i, beside: beside),
                              onContextMenu: _contextMenu,
                              empty: failed
                                  ? LoadError(
                                      onRetry: () => ref.invalidate(
                                        _showCards
                                            ? browseCardsProvider(query)
                                            : browseNotesProvider(query),
                                      ),
                                    )
                                  : loaded == null
                                  ? null
                                  : _empty(context),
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
                              onContextMenu: _contextMenu,
                              onSort: _sortBy,
                              onResize: (column, width) => setState(
                                () => _widths[column.id] = width.clamp(
                                  BrowseColumn.resizeMin,
                                  600,
                                ),
                              ),
                              onResized: _saveLayout,
                              empty: failed
                                  ? LoadError(
                                      onRetry: () => ref.invalidate(
                                        _showCards
                                            ? browseCardsProvider(query)
                                            : browseNotesProvider(query),
                                      ),
                                    )
                                  : loaded == null
                                  ? null
                                  : _empty(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (panel != null) ...[
                  VerticalDivider(width: 1, color: context.colors.border),
                  SizedBox(
                    width: _editorWidth,
                    child: FocusTraversalGroup(child: panel),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (!_phone) return page;
    return NativeTopBar(
      spec: TopBarSpec(
        title: l10n.navBrowse,
        onBack: _basic ? null : () => _setMode(true),
      ),
      child: page,
    );
  }

  Widget _toolbar(
    BuildContext context,
    List<(Deck, int)> decks,
    List<NoteType> types,
    List<(Tag, int)> tags,
    List<Object>? loaded, {
    required Widget? title,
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
        // Measured in text-sized units, so a large text size picks the
        // narrower layouts too.
        final width =
            constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1);
        final compact = width < 720;
        final tight = width < 600;
        // On a phone, or at a large text size: the title and switches above
        // a search as wide as the screen.
        final stacked = width < 560;
        final searchField = TextInput(
          controller: _search,
          label: l10n.browseSearch,
          icon: MemukiIcons.search,
          focusNode: _searchFocus,
          onChanged: _typed,
          onClear: _search.text.isEmpty ? null : _clearSearch,
          clearLabel: l10n.browseClearSearch,
          shortcut: stacked ? null : (_apple ? '⌘F' : 'Ctrl+F'),
        );
        // Accented: what the rows are.
        Widget rowKindSwitch({required bool menu}) => menu
            ? MenuChip<bool>(
                height: _controlHeight(context),
                semanticLabel: l10n.browseShow,
                tone: colors.accent,
                choices: rowKinds,
                selected: _cards,
                onSelected: _setCards,
              )
            : Semantics(
                label: l10n.browseShow,
                child: SegmentedChoice<bool>(
                  height: _controlHeight(context),
                  tone: colors.accent,
                  choices: rowKinds,
                  selected: _cards,
                  onSelected: _setCards,
                ),
              );
        // Neutral, unlike the accented notes/cards switch beside it: it
        // changes the whole browser, not what the rows are. A menu where the
        // line is too narrow for both labels.
        final modeSwitch = compact || stacked
            ? MenuChip<bool>(
                height: _controlHeight(context),
                semanticLabel: l10n.browseMode,
                tone: colors.accent,
                choices: modes,
                selected: _basic,
                onSelected: _setMode,
              )
            : Semantics(
                label: l10n.browseMode,
                child: SegmentedChoice<bool>(
                  height: _controlHeight(context),
                  tone: colors.accent,
                  choices: modes,
                  selected: _basic,
                  onSelected: _setMode,
                ),
              );
        // On a phone the filters stay on one line, scrolling sideways.
        Widget filterLine(Wrap filters) => stacked
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(spacing: Spacing.sm, children: filters.children),
              )
            : filters;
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
              if (stacked) ...[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: Spacing.sm,
                  children: [
                    ?title,
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.sm,
                      children: [
                        if (!_basic) rowKindSwitch(menu: true),
                        if (!_phone) modeSwitch,
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.sm),
                searchField,
              ] else
                Row(
                  children: [
                    if (title != null) ...[
                      title,
                      const SizedBox(width: Spacing.md),
                    ],
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: _basic ? 800 : 600,
                          ),
                          child: searchField,
                        ),
                      ),
                    ),
                    if (!_basic) ...[
                      const SizedBox(width: Spacing.md),
                      rowKindSwitch(menu: tight),
                    ],
                    if (!_phone) ...[
                      const SizedBox(width: Spacing.md),
                      modeSwitch,
                    ],
                  ],
                ),
              const SizedBox(height: Spacing.md - 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: filterLine(
                      Wrap(
                        spacing: Spacing.sm,
                        runSpacing: Spacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (_basic) ...[
                            _RowKindTabs(
                              label: l10n.browseShow,
                              choices: rowKinds,
                              selected: _cards,
                              onSelected: _setCards,
                            ),
                            SizedBox(
                              height: _chipHeight(context) - 12,
                              child: VerticalDivider(
                                width: Spacing.md,
                                color: colors.border,
                              ),
                            ),
                          ],
                          MenuChip<DeckId?>(
                            height: _chipHeight(context),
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
                              height: _chipHeight(context),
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
                              height: _chipHeight(context),
                              semanticLabel: l10n.browseTag,
                              tone: active(_tagId),
                              choices: [
                                // One Filters control in Basic, with the tags
                                // in it.
                                Choice(
                                  null,
                                  _basic
                                      ? l10n.browseAnyTag
                                      : l10n.browseAllTags,
                                  shortLabel: _basic
                                      ? l10n.browseFilters
                                      : null,
                                ),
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
                            height: _chipHeight(context),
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
                  ),
                  const SizedBox(width: Spacing.md),
                  SizedBox(
                    height: _chipHeight(context),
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
                        const SizedBox(width: Spacing.xs),
                        if (_basic)
                          _basicSortMenu(l10n, labelled: !stacked)
                        else
                          columnsMenu,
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

  /// Card [rows] with the most of [count] first, in their order otherwise.
  static List<Object> _byMost(
    List<Object> rows,
    int Function(BrowsedCard card) count,
  ) {
    final indexed = rows.indexed.toList()
      ..sort((a, b) {
        final most = count(b.$2 as BrowsedCard) - count(a.$2 as BrowsedCard);
        return most != 0 ? most : a.$1 - b.$1;
      });
    return [for (final (_, row) in indexed) row];
  }

  /// Basic's order, quiet beside the count: muted, and only its icon on a
  /// phone.
  Widget _basicSortMenu(AppLocalizations l10n, {required bool labelled}) {
    final labels = {
      BasicSort.newest: l10n.browseSortNewest,
      BasicSort.oldest: l10n.browseSortOldest,
      BasicSort.alphabetical: l10n.browseSortAlphabetical,
      if (_cards) ...{
        BasicSort.nextReview: l10n.browseSortNextReview,
        BasicSort.mostReviewed: l10n.browseSortMostReviewed,
        BasicSort.mostForgotten: l10n.browseSortMostForgotten,
      },
    };
    return Menu(
      items: [
        for (final MapEntry(key: sort, value: label) in labels.entries)
          MenuItem(
            label: label,
            selected: sort == _activeBasicSort,
            onPressed: () => _setBasicSort(sort),
          ),
      ],
      builder: (context, toggle) => Pressable(
        onPressed: toggle,
        semanticLabel: '${l10n.browseSort}: ${labels[_activeBasicSort]}',
        borderRadius: BorderRadius.circular(Radii.xs),
        builder: (context, state) {
          final colors = context.colors;
          final fg = state.hovered || state.pressed
              ? colors.text
              : colors.textMuted;
          return Container(
            height: _chipHeight(context),
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
            decoration: BoxDecoration(
              color: state.hovered || state.pressed
                  ? colors.surfaceSunken
                  : null,
              borderRadius: BorderRadius.circular(Radii.xs),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(MemukiIcons.sort, size: 16, color: fg),
                if (labelled) ...[
                  const SizedBox(width: Spacing.xs + 2),
                  Text(
                    labels[_activeBasicSort]!,
                    style: context.type.label
                        .weight(FontWeight.w500)
                        .copyWith(color: fg),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unfiltered = !_filtered;
    return EmptyState(
      icon: unfiltered ? MemukiIcons.library : MemukiIcons.search,
      title: unfiltered ? l10n.browseEmptyTitle : l10n.browseNoMatchesTitle,
      body: unfiltered ? l10n.browseEmpty : l10n.browseNoMatches,
      actions: [
        if (unfiltered)
          Button(
            label: l10n.homeAddNote,
            icon: MemukiIcons.add,
            onPressed: () => const NewNoteRoute().go(context),
          )
        else
          QuietButton(label: l10n.browseClearFilters, onPressed: _clearFilters),
      ],
    );
  }
}

/// Where the first line of the sidebar and toolbar starts, so it lines up
/// with the header of the editor beside them.
const _barTop = Spacing.sm;

/// Heights of the toolbar's controls: the search line, and the filter line.
/// Both grow with the text size.
double _controlHeight(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(40);
double _chipHeight(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(34);

/// The browser's title, after a back button when [onBack] is given.
/// Compact, as a desktop window's header is.
class _TitleBar extends StatelessWidget {
  const _TitleBar({this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final radius = BorderRadius.circular(Radii.xs);
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(40),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onBack case final onBack?) ...[
            Pressable(
              onPressed: onBack,
              semanticLabel: MaterialLocalizations.of(context)
                  .backButtonTooltip,
              borderRadius: radius,
              builder: (context, state) => Container(
                width: MediaQuery.textScalerOf(context).scale(32),
                height: MediaQuery.textScalerOf(context).scale(32),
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
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                l10n.navBrowse,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.bodyStrong,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// [items] in tree order, each after its parent and siblings by name, with
/// their depth. Items whose parent is missing are roots.
List<(T, int)> treeOrder<T, I>(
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

/// Notes or cards, as tabs: what the rows are, underlined in the accent.
/// The underline slides between them, as the segmented switches' thumb does.
/// The tabs move at once and report the choice once the slide is done, so
/// building the other rows does not hold up the slide.
class _RowKindTabs extends StatefulWidget {
  const _RowKindTabs({
    required this.label,
    required this.choices,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final List<Choice<bool>> choices;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  State<_RowKindTabs> createState() => _RowKindTabsState();
}

class _RowKindTabsState extends State<_RowKindTabs> {
  late bool _shown = widget.selected;
  Timer? _report;

  @override
  void didUpdateWidget(_RowKindTabs old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected && _report == null) {
      _shown = widget.selected;
    }
  }

  @override
  void dispose() {
    _report?.cancel();
    super.dispose();
  }

  void _select(bool value) {
    setState(() => _shown = value);
    _report?.cancel();
    _report = Timer(Motion.standard, () {
      _report = null;
      if (_shown != widget.selected) widget.onSelected(_shown);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final choices = widget.choices;
    final selected = _shown;
    return Semantics(
      label: widget.label,
      container: true,
      child: SlidingIndicator(
        count: choices.length,
        selected: choices.indexWhere((c) => c.value == selected),
        indicator: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: 2,
            width: double.infinity,
            child: ColoredBox(color: colors.accent.base),
          ),
        ),
        builder: (context, anchor) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, choice) in choices.indexed)
              anchor(
                i,
                Pressable(
                  onPressed: () => _select(choice.value),
                  selected: choice.value == selected,
                  semanticLabel: choice.label,
                  builder: (context, state) => Container(
                    height: _chipHeight(context),
                    padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
                    alignment: Alignment.center,
                    child: AnimatedDefaultTextStyle(
                      duration: Motion.quick,
                      curve: Motion.settle,
                      style: context.type.label.copyWith(
                        color: choice.value == selected || state.hovered
                            ? colors.text
                            : colors.textMuted,
                      ),
                      child: Text(choice.label),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
