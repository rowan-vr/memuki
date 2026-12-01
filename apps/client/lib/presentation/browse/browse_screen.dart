import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/note_type.dart';
import '../../domain/review.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/menu.dart';
import '../components/pressable.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../note_types/note_types_screen.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/breakpoints.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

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

const _sidebarWidth = 240.0;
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
/// Keys: ↑ and ↓ move through the rows when the editor is beside the table,
/// Ctrl+F (⌘F) goes to the search box, and Escape clears the search when it
/// has focus and otherwise closes the editor.
class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key});

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _tableFocus = FocusNode();
  final _selectedRow = GlobalKey();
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
  NoteId? _selected;

  /// In card rows, the card selected; its note is [_selected].
  StudyCardId? _selectedCard;

  /// The rows last shown, kept while a changed query loads.
  List<Object> _shown = const [];

  @override
  void dispose() {
    _searchTimer?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _tableFocus.dispose();
    _editorDirty.dispose();
    super.dispose();
  }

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

  void _clearFilters() {
    _clearSearch();
    setState(() {
      _deckId = null;
      _noteTypeId = null;
      _tagId = null;
      _cardFilter = null;
    });
  }

  /// Selects the row [step] rows from the selected one, or the first row.
  void _move(int step) {
    final rows = [
      for (final row in _shown)
        switch (row) {
          final BrowsedNote note => (note.id, null),
          final BrowsedCard card => (card.card.noteId, card.card.id),
          _ => null,
        },
    ].nonNulls.toList();
    if (rows.isEmpty) return;
    final at = rows.indexWhere(_isSelected);
    final (note, card) =
        rows[at < 0 ? 0 : (at + step).clamp(0, rows.length - 1)];
    _open(note, card: card, beside: true);
  }

  bool _isSelected((NoteId, StudyCardId?) row) =>
      row.$1 == _selected && row.$2 == _selectedCard;

  void _escape() {
    if (_searchFocus.hasFocus && _search.text.isNotEmpty) {
      _clearSearch();
    } else if (_selected != null) {
      _select(null);
    }
  }

  Future<void> _open(
    NoteId id, {
    StudyCardId? card,
    required bool beside,
  }) async {
    if (!beside) {
      await BrowseNoteRoute(id: id.value).push<void>(context);
      return;
    }
    if (_isSelected((id, card))) return;
    await _select(id, card: card);
  }

  /// Shows [id] in the editor beside the table, or none, asking first when
  /// the editor has unsaved changes. Another [card] of the same note keeps
  /// the editor as it is.
  Future<void> _select(NoteId? id, {StudyCardId? card}) async {
    if (id != _selected && _editorDirty.value) {
      final l10n = AppLocalizations.of(context);
      final discard = await confirm(
        context,
        title: l10n.noteTypeDiscardTitle,
        message: l10n.noteEditorDiscardBody,
        confirm: l10n.noteTypeDiscard,
      );
      if (!discard || !mounted) return;
    }
    if (id != _selected) _editorDirty.value = false;
    setState(() {
      _selected = id;
      _selectedCard = card;
    });
    // Keeps the arrow keys moving through the table after a click.
    _tableFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_selectedRow.currentContext case final row?) {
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
    final filters = _Filters(
      decks: _tree(decks, (d) => d.id, (d) => d.parentId, (d) => d.name),
      types: types,
      tags: _tree(tags, (t) => t.id, (t) => t.parentId, (t) => t.name),
    );
    final width = MediaQuery.sizeOf(context).width;
    final sidebar = WindowSize.fromWidth(width) == WindowSize.expanded;
    final beside = width >= _editorBesideWidth;
    final selected = _selected;
    final apple =
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return Screen(
      title: l10n.navBrowse,
      body: CallbackShortcuts(
        bindings: {
          SingleActivator(
            LogicalKeyboardKey.keyF,
            control: !apple,
            meta: apple,
          ): _searchFocus.requestFocus,
          const SingleActivator(LogicalKeyboardKey.escape): _escape,
          // Text fields handle arrows themselves, so these only arrive from
          // outside them.
          if (beside) ...{
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
          },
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
                  child: _sidebar(context, filters),
                ),
                VerticalDivider(width: 1, color: context.colors.border),
              ],
              Expanded(
                child: _table(context, collection, filters, beside: beside),
              ),
              if (beside && selected != null) ...[
                VerticalDivider(width: 1, color: context.colors.border),
                SizedBox(
                  width: _editorWidth,
                  child: NoteEditorScreen(
                    key: ValueKey(selected),
                    id: selected,
                    dirty: _editorDirty,
                    onDeleted: () => setState(() {
                      _selected = null;
                      _selectedCard = null;
                    }),
                    onClose: () => _select(null),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sidebar(BuildContext context, _Filters filters) {
    final l10n = AppLocalizations.of(context);
    final none =
        _deckId == null &&
        _noteTypeId == null &&
        _tagId == null &&
        _cardFilter == null;
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.sm,
        Spacing.md,
        Spacing.sm,
        Spacing.xs,
      ),
      child: Text(
        title,
        style: context.type.caption.copyWith(color: context.colors.textMuted),
      ),
    );
    final items = [
      _SidebarItem(
        label: l10n.browseWholeCollection,
        icon: MemukiIcons.library,
        selected: none,
        onTap: () => setState(() {
          _deckId = null;
          _noteTypeId = null;
          _tagId = null;
          _cardFilter = null;
        }),
      ),
      heading(l10n.navDecks),
      for (final (deck, depth) in filters.decks)
        _SidebarItem(
          label: deck.name,
          depth: depth,
          selected: _deckId == deck.id,
          onTap: () =>
              setState(() => _deckId = _deckId == deck.id ? null : deck.id),
        ),
      heading(l10n.settingsNoteTypes),
      for (final type in filters.types)
        _SidebarItem(
          label: type.name,
          selected: _noteTypeId == type.id,
          onTap: () => setState(
            () => _noteTypeId = _noteTypeId == type.id ? null : type.id,
          ),
        ),
      if (filters.tags.isNotEmpty) ...[
        heading(l10n.browseSectionTags),
        for (final (tag, depth) in filters.tags)
          _SidebarItem(
            label: tag.name,
            icon: MemukiIcons.tag,
            depth: depth,
            selected: _tagId == tag.id,
            onTap: () =>
                setState(() => _tagId = _tagId == tag.id ? null : tag.id),
          ),
      ],
      heading(l10n.browseSectionStates),
      for (final filter in CardFilter.values)
        _SidebarItem(
          label: _filterLabel(l10n, filter),
          selected: _cardFilter == filter,
          onTap: () => setState(
            () => _cardFilter = _cardFilter == filter ? null : filter,
          ),
        ),
    ];
    return ListView.builder(
      padding: const EdgeInsets.all(Spacing.sm),
      itemCount: items.length,
      itemBuilder: (context, i) => items[i],
    );
  }

  /// The filter chips, set by the sidebar too.
  List<Widget> _chips(BuildContext context, _Filters filters) {
    final l10n = AppLocalizations.of(context);
    return [
      MenuChip<DeckId?>(
        semanticLabel: l10n.browseDeck,
        choices: [
          Choice(null, l10n.browseAllDecks),
          for (final (deck, depth) in filters.decks)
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
        choices: [
          Choice(null, l10n.browseAllNoteTypes),
          for (final type in filters.types) Choice(type.id, type.name),
        ],
        selected: _noteTypeId,
        onSelected: (id) => setState(() => _noteTypeId = id),
      ),
      if (filters.tags.isNotEmpty)
        MenuChip<TagId?>(
          semanticLabel: l10n.browseTag,
          choices: [
            Choice(null, l10n.browseAllTags),
            for (final (tag, depth) in filters.tags)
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
        choices: [
          Choice(null, l10n.browseAnyState),
          for (final filter in CardFilter.values)
            Choice(filter, _filterLabel(l10n, filter)),
        ],
        selected: _cardFilter,
        onSelected: (filter) => setState(() => _cardFilter = filter),
      ),
    ];
  }

  Widget _table(
    BuildContext context,
    CollectionId collection,
    _Filters filters, {
    required bool beside,
  }) {
    final l10n = AppLocalizations.of(context);
    final BrowseQuery query = (
      collectionId: collection,
      text: _text,
      deckId: _deckId,
      noteTypeId: _noteTypeId,
      tagId: _tagId,
      cardFilter: _cardFilter,
    );
    final unfiltered =
        query.text.trim().isEmpty &&
        _deckId == null &&
        _noteTypeId == null &&
        _tagId == null &&
        _cardFilter == null;
    final List<Object>? loaded = _cards
        ? ref.watch(browseCardsProvider(query)).value
        : ref.watch(browseNotesProvider(query)).value;
    final rows = _shown = loaded ?? _shown;
    final typesById = {for (final t in filters.types) t.id: t};
    final deckNames = {for (final (d, _) in filters.decks) d.id: d.name};
    // Announced when it changes, so a search is heard to have done something.
    final count = Semantics(
      liveRegion: true,
      child: Text(
        loaded == null ? '' : l10n.browseCount(rows.length),
        style: context.type.caption.copyWith(color: context.colors.textMuted),
      ),
    );
    final selectedIndex = !beside || _selected == null
        ? -1
        : rows.indexWhere(
            (row) => switch (row) {
              final BrowsedNote note => _isSelected((note.id, null)),
              final BrowsedCard card => _isSelected((
                card.card.noteId,
                card.card.id,
              )),
              _ => false,
            },
          );

    final columns = _cards
        ? [
            (l10n.browseColumnSortField, 3, false),
            (l10n.browseColumnCard, 2, false),
            (l10n.browseColumnDeck, 2, false),
            (l10n.browseColumnDue, 2, false),
          ]
        : [
            (l10n.browseColumnSortField, 4, false),
            (l10n.browseColumnNoteType, 2, false),
            (l10n.browseColumnCards, 1, true),
          ];
    List<_Cell> cells(List<String> texts) => [
      for (final (i, (_, flex, end)) in columns.indexed)
        (text: texts[i], flex: flex, end: end),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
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
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Semantics(
                    label: l10n.browseShow,
                    child: SegmentedChoice<bool>(
                      choices: [
                        Choice(false, l10n.browseNotes),
                        Choice(true, l10n.browseCards),
                      ],
                      selected: _cards,
                      onSelected: (cards) => setState(() {
                        _cards = cards;
                        // Note rows select by note alone.
                        if (!cards) _selectedCard = null;
                        _shown = const [];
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
                      spacing: Spacing.sm,
                      runSpacing: Spacing.sm,
                      children: _chips(context, filters),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  count,
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          child: _TableRow(
            cells: cells([for (final (title, _, _) in columns) title]),
            header: true,
          ),
        ),
        Divider(height: 1, color: context.colors.border),
        Expanded(
          child: loaded != null && rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(Spacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        unfiltered ? l10n.browseEmpty : l10n.browseNoMatches,
                        style: context.type.body.copyWith(
                          color: context.colors.textMuted,
                        ),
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
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.xs,
                    Spacing.md,
                    Spacing.lg,
                  ),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final row = switch (rows[i]) {
                      final BrowsedNote note => _TableRow(
                        key: ValueKey(note.id),
                        cells: cells([
                          _title(l10n, note.sortText),
                          typesById[note.noteTypeId]?.name ?? '',
                          '${note.cardCount}',
                        ]),
                        selected: beside && _isSelected((note.id, null)),
                        onTap: () => _open(note.id, beside: beside),
                      ),
                      final BrowsedCard card => _TableRow(
                        key: ValueKey(card.card.id),
                        cells: cells([
                          _title(l10n, card.sortText),
                          _templateName(typesById, card) ?? '',
                          deckNames[card.card.deckId] ?? '',
                          _due(context, card),
                        ]),
                        selected:
                            beside &&
                            _isSelected((card.card.noteId, card.card.id)),
                        onTap: () => _open(
                          card.card.noteId,
                          card: card.card.id,
                          beside: beside,
                        ),
                      ),
                      _ => const SizedBox.shrink(),
                    };
                    return i == selectedIndex
                        ? KeyedSubtree(key: _selectedRow, child: row)
                        : row;
                  },
                ),
        ),
      ],
    );
  }
}

/// What the filters offer: the deck and tag trees in order with their
/// depth, and the note types.
class _Filters {
  _Filters({required this.decks, required this.types, required this.tags});

  final List<(Deck, int)> decks;
  final List<NoteType> types;
  final List<(Tag, int)> tags;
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

String _title(AppLocalizations l10n, String text) =>
    text.trim().isEmpty ? l10n.browseUntitled : text.trim();

String? _templateName(Map<NoteTypeId, NoteType> types, BrowsedCard card) {
  for (final type in types.values) {
    for (final template in type.templates) {
      if (template.id == card.card.templateId) {
        return card.card.cloze > 0
            ? '${template.name} ${card.card.cloze}'
            : template.name;
      }
    }
  }
  return null;
}

String _filterLabel(AppLocalizations l10n, CardFilter filter) =>
    switch (filter) {
      CardFilter.newCards => l10n.cardStateNew,
      CardFilter.learning => l10n.cardStateLearning,
      CardFilter.review => l10n.cardStateReview,
      CardFilter.burned => l10n.cardStateBurned,
      CardFilter.suspended => l10n.cardStateSuspended,
      CardFilter.buried => l10n.cardStateBuried,
    };

/// When [card] is due, or its state when it is not waiting for a date.
String _due(BuildContext context, BrowsedCard card) {
  final l10n = AppLocalizations.of(context);
  if (card.card.suspended) return l10n.cardStateSuspended;
  if (card.card.buriedUntil?.isAfter(DateTime.now()) ?? false) {
    return l10n.cardStateBuried;
  }
  final due = card.due;
  return switch (card.state) {
    StudyCardState.newCard => l10n.cardStateNew,
    StudyCardState.burned => l10n.cardStateBurned,
    _ when due != null => DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(due.toLocal()),
    StudyCardState.review => l10n.cardStateReview,
    _ => l10n.cardStateLearning,
  };
}

/// A table cell's text, its share of the row's width, and whether it is
/// aligned to the end, as numbers are.
typedef _Cell = ({String text, int flex, bool end});

/// One line of the results table, or its [header].
class _TableRow extends StatelessWidget {
  const _TableRow({
    super.key,
    required this.cells,
    this.header = false,
    this.selected = false,
    this.onTap,
  });

  final List<_Cell> cells;
  final bool header;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.accent;
    final style = header
        ? context.type.caption.copyWith(color: colors.textMuted)
        : context.type.body;
    Widget content(bool hovered) => AnimatedContainer(
      duration: Motion.quick,
      padding: EdgeInsets.symmetric(
        horizontal: Spacing.sm,
        vertical: context.layout.dense(header ? Spacing.xs : Spacing.xs + 2),
      ),
      decoration: BoxDecoration(
        color: selected
            ? accent.soft
            : hovered
            ? colors.surfaceSunken
            : null,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Row(
        children: [
          // Selection is shown by more than colour.
          if (!header)
            Container(
              width: 3,
              height: 16,
              margin: const EdgeInsetsDirectional.only(end: Spacing.sm - 3),
              decoration: BoxDecoration(
                color: selected ? accent.base : null,
                borderRadius: BorderRadius.circular(2),
              ),
            )
          else
            const SizedBox(width: Spacing.sm),
          for (final (i, cell) in cells.indexed) ...[
            if (i > 0) const SizedBox(width: Spacing.md),
            Expanded(
              flex: cell.flex,
              child: Text(
                cell.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: cell.end ? TextAlign.end : TextAlign.start,
                style: i == 0 || header
                    ? style
                    : style.copyWith(color: colors.textMuted),
              ),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return content(false);
    return Pressable(
      onPressed: onTap,
      selected: selected,
      borderRadius: BorderRadius.circular(Radii.sm),
      builder: (context, state) => content(state.hovered || state.pressed),
    );
  }
}

/// A filter in the sidebar, indented by its [depth] in a tree. Selecting
/// it again clears it.
class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.depth = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onPressed: onTap,
      selected: selected,
      borderRadius: BorderRadius.circular(Radii.sm),
      builder: (context, state) => AnimatedContainer(
        duration: Motion.quick,
        padding: EdgeInsetsDirectional.fromSTEB(
          Spacing.sm + depth * Spacing.md,
          context.layout.dense(Spacing.xs + 2),
          Spacing.sm,
          context.layout.dense(Spacing.xs + 2),
        ),
        decoration: BoxDecoration(
          color: selected
              ? colors.accent.soft
              : state.hovered || state.pressed
              ? colors.surfaceSunken
              : null,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: colors.textMuted),
              const SizedBox(width: Spacing.sm),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: selected
                    ? context.type.bodyStrong.copyWith(
                        color: colors.accent.onSoft,
                      )
                    : context.type.body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
