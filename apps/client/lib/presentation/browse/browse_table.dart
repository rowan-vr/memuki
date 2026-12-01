import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../domain/ids.dart';
import '../../domain/note_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/icons.dart';
import '../components/menu.dart';
import '../components/pressable.dart';
import '../components/resize_handle.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/memuki_type.dart';
import '../theme/spacing.dart';
import 'card_state_mark.dart';

enum BrowseColumn {
  /// The first field; takes the width the other columns leave.
  sortField(width: 0, share: 0),
  noteType(width: 150, share: 0.16),
  cards(width: 72, share: 0.07, end: true),
  card(width: 130, share: 0.14),
  deck(width: 160, share: 0.16),
  due(width: 150, share: 0.15);

  const BrowseColumn({
    required this.width,
    required this.share,
    this.end = false,
  });

  /// The narrowest default width.
  final double width;

  /// The part of the table's width the column takes by default when that is
  /// more than [width], so wide windows do not give all their room to the
  /// sort field.
  final double share;

  /// Aligned to the end, as numbers are.
  final bool end;

  static const minWidth = 48.0;

  /// The flexible sort field column never gets narrower than this.
  static const minSortFieldWidth = 160.0;

  /// The columns of note rows and of card rows, in order.
  static const forNotes = [sortField, noteType, cards];
  static const forCards = [sortField, card, deck, due, noteType];

  /// Columns hidden until shown from the columns menu.
  static const hiddenForCards = {noteType};

  String label(AppLocalizations l10n) => switch (this) {
    sortField => l10n.browseColumnSortField,
    noteType => l10n.browseColumnNoteType,
    cards => l10n.browseColumnCards,
    card => l10n.browseColumnCard,
    deck => l10n.browseColumnDeck,
    due => l10n.browseColumnDue,
  };
}

typedef BrowseSort = ({BrowseColumn column, bool ascending});

/// What each row shows in each column, and how it sorts.
class BrowseCells {
  BrowseCells({
    required this.l10n,
    required this.locale,
    required List<NoteType> noteTypes,
    required this.deckNames,
    required this.now,
  }) : _types = {for (final t in noteTypes) t.id: t},
       _templates = {
         for (final t in noteTypes)
           for (final s in t.templates) s.id: (t, s),
       };

  final AppLocalizations l10n;
  final String locale;
  final Map<DeckId, String> deckNames;
  final DateTime now;
  final Map<NoteTypeId, NoteType> _types;
  final Map<StudyCardTemplateId, (NoteType, StudyCardTemplate)> _templates;
  late final _date = DateFormat.yMMMd(locale);

  CardFilter? state(Object row) =>
      row is BrowsedCard ? cardStateOf(row, now) : null;

  String text(Object row, BrowseColumn column) => switch ((row, column)) {
    (final BrowsedNote n, BrowseColumn.sortField) => _title(n.sortText),
    (final BrowsedCard c, BrowseColumn.sortField) => _title(c.sortText),
    (final BrowsedNote n, BrowseColumn.noteType) =>
      _types[n.noteTypeId]?.name ?? '',
    (final BrowsedCard c, BrowseColumn.noteType) =>
      _templates[c.card.templateId]?.$1.name ?? '',
    (final BrowsedNote n, BrowseColumn.cards) => '${n.cardCount}',
    (final BrowsedCard c, BrowseColumn.card) => switch (_templates[c
        .card
        .templateId]) {
      (_, final s)? => c.card.cloze > 0 ? '${s.name} ${c.card.cloze}' : s.name,
      null => '',
    },
    (final BrowsedCard c, BrowseColumn.deck) => deckNames[c.card.deckId] ?? '',
    (final BrowsedCard c, BrowseColumn.due) => switch (cardStateOf(c, now)) {
      CardFilter.learning ||
      CardFilter.review when c.due != null => _date.format(c.due!.toLocal()),
      final state => cardStateLabel(l10n, state),
    },
    _ => '',
  };

  /// Cards waiting for a date sort by it; the others after them, by state.
  Comparable<Object> _key(Object row, BrowseColumn column) => switch ((
    row,
    column,
  )) {
    (final BrowsedNote n, BrowseColumn.cards) => n.cardCount,
    (final BrowsedCard c, BrowseColumn.due) => switch (cardStateOf(c, now)) {
      CardFilter.learning ||
      CardFilter.review when c.due != null => c.due!.millisecondsSinceEpoch,
      final state => 1e15 * (state.index + 1),
    },
    _ => text(row, column).toLowerCase(),
  };

  /// [rows] in the order of [sort]; as they are, newest note first, when
  /// null.
  List<Object> sorted(List<Object> rows, BrowseSort? sort) {
    if (sort == null) return rows;
    final keyed = [for (final r in rows) (r, _key(r, sort.column))];
    // List.sort is not stable; the index keeps equal rows in their order.
    final indexed = keyed.indexed.toList()
      ..sort((a, b) {
        final c = Comparable.compare(a.$2.$2, b.$2.$2);
        return c != 0 ? (sort.ascending ? c : -c) : a.$1.compareTo(b.$1);
      });
    return [for (final (_, (row, _)) in indexed) row];
  }

  String _title(String text) =>
      text.trim().isEmpty ? l10n.browseUntitled : text.trim();
}

/// The results as a table: a header that stays put, with columns that sort
/// when clicked and resize when their edge is dragged, and one line per row.
class BrowseTable extends StatelessWidget {
  const BrowseTable({
    super.key,
    required this.rows,
    required this.columns,
    required this.hidden,
    required this.widths,
    required this.sort,
    required this.cells,
    required this.isSelected,
    required this.cursor,
    required this.cursorKey,
    required this.onTap,
    required this.onSort,
    required this.onResize,
    required this.onResized,
    required this.onToggleColumn,
    this.empty,
  });

  final List<Object> rows;

  /// Every column of this kind of row, shown or not.
  final List<BrowseColumn> columns;
  final Set<BrowseColumn> hidden;
  final Map<BrowseColumn, double> widths;
  final BrowseSort? sort;
  final BrowseCells cells;
  final bool Function(int index) isSelected;

  /// The row the keyboard is on, which gets [cursorKey] so it can be
  /// scrolled to, or -1.
  final int cursor;
  final GlobalKey cursorKey;
  final ValueChanged<int> onTap;
  final ValueChanged<BrowseColumn> onSort;

  /// Called with the width a column is dragged to.
  final void Function(BrowseColumn column, double width) onResize;
  final VoidCallback onResized;
  final ValueChanged<BrowseColumn> onToggleColumn;

  /// Shown in place of the rows when there are none.
  final Widget? empty;

  static const _bar = 3.0;

  /// Space before the first column, matching the toolbar's.
  static const _start = Spacing.md;
  static const _menuWidth = 32.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final shown = [
      for (final c in columns)
        if (!hidden.contains(c)) c,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        double preferred(BrowseColumn c) =>
            (widths[c] ??
                    (c.share * constraints.maxWidth).clamp(c.width, 1000.0))
                .clamp(BrowseColumn.minWidth, 1000.0);
        final fixed = [
          for (final c in shown)
            if (c != BrowseColumn.sortField) preferred(c),
        ];
        final spare =
            constraints.maxWidth -
            BrowseColumn.minSortFieldWidth -
            _start -
            _menuWidth -
            fixed.length * ResizeHandle.width;
        final total = fixed.fold(0.0, (a, b) => a + b);
        // Too narrow for the widths chosen: shrink them for now, keeping
        // their proportions, so the row never overflows.
        final scale = total > spare && total > 0
            ? (spare / total).clamp(0.0, 1.0)
            : 1.0;
        double width(BrowseColumn c) => preferred(c) * scale;
        return _build(context, l10n, colors, shown, width);
      },
    );
  }

  Widget _build(
    BuildContext context,
    AppLocalizations l10n,
    MemukiColors colors,
    List<BrowseColumn> shown,
    double Function(BrowseColumn) width,
  ) {
    /// The columns laid out the same way in the header and every row, so
    /// they line up.
    List<Widget> layout(
      Widget Function(BrowseColumn) cell, {
      bool handles = false,
    }) => [
      const SizedBox(width: _start),
      for (final c in shown)
        if (c == BrowseColumn.sortField)
          Expanded(child: cell(c))
        else ...[
          if (handles)
            ResizeHandle(
              semanticLabel: l10n.browseResizeColumn(c.label(l10n)),
              line: false,
              // The handle is on the column's start edge: dragging it
              // towards the start widens the column.
              onResize: (dx) => onResize(c, width(c) - dx),
              onResized: onResized,
            )
          else
            const SizedBox(width: ResizeHandle.width),
          SizedBox(width: width(c), child: cell(c)),
        ],
      const SizedBox(width: _menuWidth),
    ];

    final header = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Stack(
        children: [
          Row(
            children: layout(
              (c) => _HeaderCell(
                column: c,
                sort: sort?.column == c ? sort : null,
                onTap: () => onSort(c),
              ),
              handles: true,
            ),
          ),
          PositionedDirectional(
            end: 0,
            top: 0,
            bottom: 0,
            width: _menuWidth,
            child: _ColumnsMenu(
              columns: [
                for (final c in columns)
                  if (c != BrowseColumn.sortField) c,
              ],
              hidden: hidden,
              onToggle: onToggleColumn,
            ),
          ),
        ],
      ),
    );

    Widget row(int i, {Key? key}) => _Row(
      key: key,
      selected: isSelected(i),
      onTap: () => onTap(i),
      children: layout((c) => _Cell(row: rows[i], column: c, cells: cells)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: rows.isEmpty
              ? empty ?? const SizedBox.shrink()
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: Spacing.lg),
                  // Rows are one line, so their height is measured once.
                  prototypeItem: row(0),
                  itemCount: rows.length,
                  itemBuilder: (context, i) =>
                      row(i, key: i == cursor ? cursorKey : ValueKey(i)),
                ),
        ),
      ],
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.column,
    required this.sort,
    required this.onTap,
  });

  final BrowseColumn column;
  final BrowseSort? sort;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final sort = this.sort;
    final label = column.label(l10n);
    return Pressable(
      onPressed: onTap,
      semanticLabel: l10n.browseSortBy(label),
      builder: (context, state) => Padding(
        padding: EdgeInsets.symmetric(vertical: context.layout.dense(7)),
        child: Row(
          mainAxisAlignment: column.end
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.caption
                    .weight(FontWeight.w600)
                    .copyWith(
                      color: sort != null || state.hovered
                          ? colors.text
                          : colors.textMuted,
                    ),
              ),
            ),
            if (sort != null) ...[
              const SizedBox(width: 2),
              Icon(
                sort.ascending ? MemukiIcons.moveUp : MemukiIcons.moveDown,
                size: 13,
                color: colors.accent.base,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ColumnsMenu extends StatelessWidget {
  const _ColumnsMenu({
    required this.columns,
    required this.hidden,
    required this.onToggle,
  });

  final List<BrowseColumn> columns;
  final Set<BrowseColumn> hidden;
  final ValueChanged<BrowseColumn> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return Menu(
      items: [
        for (final c in columns)
          MenuItem(
            label: c.label(l10n),
            selected: !hidden.contains(c),
            onPressed: () => onToggle(c),
          ),
      ],
      builder: (context, toggle) => Pressable(
        onPressed: toggle,
        semanticLabel: l10n.browseColumns,
        builder: (context, state) => Center(
          child: Icon(
            MemukiIcons.columns,
            size: 14,
            color: state.hovered ? colors.text : colors.textMuted,
          ),
        ),
      ),
    );
  }
}

/// A row: flush with its neighbours, so a run of selected rows reads as one
/// block, with the accent bar along it as well as the tint.
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.selected,
    required this.onTap,
    required this.children,
  });

  final bool selected;
  final VoidCallback onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onPressed: onTap,
      selected: selected,
      builder: (context, state) => ColoredBox(
        color: selected
            ? colors.accent.soft
            : state.hovered || state.pressed
            ? colors.surface
            : Colors.transparent,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(vertical: context.layout.dense(6)),
              child: Row(children: children),
            ),
            if (selected)
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: BrowseTable._bar,
                child: ColoredBox(color: colors.accent.base),
              ),
          ],
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.row, required this.column, required this.cells});

  final Object row;
  final BrowseColumn column;
  final BrowseCells cells;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = Text(
      cells.text(row, column),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: column.end ? TextAlign.end : TextAlign.start,
      style: context.type.row.copyWith(
        color: column == BrowseColumn.sortField
            ? colors.text
            : colors.textMuted,
        fontFeatures: column.end ? const [FontFeature.tabularFigures()] : null,
      ),
    );
    final state = column == BrowseColumn.due ? cells.state(row) : null;
    if (state == null) return text;
    return Row(
      children: [
        CardStateMark(state),
        const SizedBox(width: Spacing.xs + 2),
        Expanded(child: text),
      ],
    );
  }
}
