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
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'card_state_mark.dart';

/// A column of the table: one of [BrowseColumn], or a [FieldColumn].
abstract interface class TableColumn {
  /// Names the column in saved layouts.
  String get id;

  /// The range a column's default width, sized to its content, is kept in.
  double get minWidth;
  double get maxWidth;

  /// Aligned to the end, as numbers are.
  bool get end;

  /// Holds text to read, such as a field, rather than metadata: shares the
  /// table's spare room instead of staying at its content's width.
  bool get flexible;

  String label(AppLocalizations l10n);
}

/// A field of the note type the browser is filtered by.
@immutable
class FieldColumn implements TableColumn {
  const FieldColumn(this.field);

  final FieldDefinition field;

  @override
  String get id => 'field:${field.id.value}';

  @override
  double get minWidth => 120;

  @override
  double get maxWidth => 480;

  @override
  bool get end => false;

  @override
  bool get flexible => true;

  @override
  String label(AppLocalizations l10n) => field.name;

  @override
  bool operator ==(Object other) => other is FieldColumn && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

enum BrowseColumn implements TableColumn {
  /// The first field; takes the width the other columns leave.
  sortField(minWidth: 160, maxWidth: 480, flexible: true),
  noteType(minWidth: 90, maxWidth: 240),
  cards(minWidth: 64, maxWidth: 96, end: true),
  card(minWidth: 80, maxWidth: 220),
  deck(minWidth: 90, maxWidth: 260),
  due(minWidth: 120, maxWidth: 200);

  const BrowseColumn({
    required this.minWidth,
    required this.maxWidth,
    this.end = false,
    this.flexible = false,
  });

  @override
  final double minWidth;

  @override
  final double maxWidth;

  @override
  final bool end;

  @override
  final bool flexible;

  @override
  String get id => name;

  /// The narrowest a column can be resized to.
  static const resizeMin = 48.0;

  /// The columns of note rows and of card rows, in order.
  static const forNotes = [sortField, noteType, cards];
  static const forCards = [sortField, card, deck, due, noteType];

  /// Columns hidden until shown from the columns menu.
  static const hiddenForCards = {noteType};

  @override
  String label(AppLocalizations l10n) => switch (this) {
    sortField => l10n.browseColumnSortField,
    noteType => l10n.browseColumnNoteType,
    cards => l10n.browseColumnCards,
    card => l10n.browseColumnCard,
    deck => l10n.browseColumnDeck,
    due => l10n.browseColumnDue,
  };
}

/// Sorting by the column with this [TableColumn.id].
typedef BrowseSort = ({String column, bool ascending});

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

  /// [note]'s cards, named and in the order its note type lists their
  /// templates, each with its state and deck name: a cloze card's name has
  /// its number.
  List<({String name, CardFilter state, String deck})> noteCards(
    BrowsedNote note,
  ) {
    final cards = [
      for (final c in note.cards)
        if (_templates[c.template] case (final t, final s)) (t, s, c),
    ];
    int position((NoteType, StudyCardTemplate, BrowsedNoteCard) c) =>
        c.$1.templates.indexOf(c.$2);
    cards.sort(
      (a, b) => position(a) != position(b)
          ? position(a) - position(b)
          : a.$3.cloze - b.$3.cloze,
    );
    return [
      for (final (_, s, c) in cards)
        (
          name: _cardName(s, c.cloze),
          state: noteCardState(c, now),
          deck: deckNames[c.deck] ?? '',
        ),
    ];
  }

  static String _cardName(StudyCardTemplate s, int cloze) =>
      cloze > 0 ? '${s.name} $cloze' : s.name;

  /// The note type and template of the template with [id].
  (NoteType, StudyCardTemplate)? templateOf(StudyCardTemplateId id) =>
      _templates[id];

  CardFilter? state(Object row) =>
      row is BrowsedCard ? cardStateOf(row, now) : null;

  String text(Object row, TableColumn column) => switch ((row, column)) {
    (final BrowsedNote n, final FieldColumn f) => n.fields[f.field.id] ?? '',
    (final BrowsedCard c, final FieldColumn f) => c.fields[f.field.id] ?? '',
    (final BrowsedNote n, BrowseColumn.sortField) => _title(n.sortText),
    (final BrowsedCard c, BrowseColumn.sortField) => _title(c.sortText),
    (final BrowsedNote n, BrowseColumn.noteType) =>
      _types[n.noteTypeId]?.name ?? '',
    (final BrowsedCard c, BrowseColumn.noteType) =>
      _templates[c.card.templateId]?.$1.name ?? '',
    (final BrowsedNote n, BrowseColumn.cards) => '${n.cardCount}',
    (final BrowsedCard c, BrowseColumn.card) =>
      switch (_templates[c.card.templateId]) {
        (_, final s)? => _cardName(s, c.card.cloze),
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
  Comparable<Object> _key(Object row, TableColumn column) => switch ((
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

  /// [rows] in the order of [sort], by one of [columns]; as they are, newest
  /// note first, when null or its column is not there.
  List<Object> sorted(
    List<Object> rows,
    BrowseSort? sort,
    List<TableColumn> columns,
  ) {
    final column = columns.where((c) => c.id == sort?.column).firstOrNull;
    if (sort == null || column == null) return rows;
    final keyed = [for (final r in rows) (r, _key(r, column))];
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
    required this.onContextMenu,
    required this.onSort,
    required this.onResize,
    required this.onResized,
    this.empty,
  });

  final List<Object> rows;

  /// Every column of this kind of row, shown or not.
  final List<TableColumn> columns;

  /// The ids of the columns not shown, and the widths columns were given.
  final Set<String> hidden;
  final Map<String, double> widths;
  final BrowseSort? sort;
  final BrowseCells cells;
  final bool Function(int index) isSelected;

  /// The row the keyboard is on, which gets [cursorKey] so it can be
  /// scrolled to, or -1.
  final int cursor;
  final GlobalKey cursorKey;
  final ValueChanged<int> onTap;

  /// Called with a row and where, globally, it was right-clicked.
  final void Function(int index, Offset position) onContextMenu;
  final ValueChanged<TableColumn> onSort;

  /// Called with the width a column is dragged to.
  final void Function(TableColumn column, double width) onResize;
  final VoidCallback onResized;

  /// Shown in place of the rows when there are none.
  final Widget? empty;

  static const _bar = 3.0;

  /// Space before the first column, matching the toolbar's.
  static const _start = Spacing.md;
  static const _end = Spacing.md;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final shown = [
      for (final c in columns)
        if (!hidden.contains(c.id)) c,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final content = _contentWidths(context, l10n, shown);
        final chrome = _start + _end + (shown.length - 1) * ResizeHandle.width;
        final widths = fitColumns(
          shown,
          available: constraints.maxWidth - chrome,
          content: content,
          chosen: this.widths,
        );
        final table = _build(
          context,
          l10n,
          colors,
          shown,
          (c) => widths[c.id]!,
        );
        final total = widths.values.fold(chrome, (a, b) => a + b);
        if (total <= constraints.maxWidth + 0.5) return table;
        // Wider than the room, as when the editor opens beside columns the
        // user widened: scroll sideways rather than squeeze their widths.
        // Desktop scroll behaviour gives it a scrollbar.
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: total,
            height: constraints.maxHeight,
            child: table,
          ),
        );
      },
    );
  }

  /// How wide each column's header and widest text are, from the first
  /// rows. Measured once per list of rows.
  Map<String, double> _contentWidths(
    BuildContext context,
    AppLocalizations l10n,
    List<TableColumn> shown,
  ) {
    final cache = _measured[rows] ??= {};
    final type = context.type;
    double measure(String text, TextStyle style) => (TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout()).width;
    for (final c in shown) {
      cache[c.id] ??= () {
        // Room for the sort arrow beside the label.
        var widest = measure(c.label(l10n), _headerStyle(type)) + 18;
        for (final row in rows.take(_measureRows)) {
          final mark = cells.state(row) != null && c == BrowseColumn.due
              ? CardStateMark.size + Spacing.xs + 2
              : 0;
          final w = measure(cells.text(row, c), type.row) + mark;
          if (w > widest) widest = w;
        }
        return widest + Spacing.md;
      }();
    }
    return cache;
  }

  static final _measured = Expando<Map<String, double>>();

  // shortcut: sizes columns from the first 200 rows; measure more if long
  // values further down get cut off in practice.
  static const _measureRows = 200;

  static TextStyle _headerStyle(MemukiType type) =>
      type.label.weight(FontWeight.w600);

  Widget _build(
    BuildContext context,
    AppLocalizations l10n,
    MemukiColors colors,
    List<TableColumn> shown,
    double Function(TableColumn) width,
  ) {
    /// The columns laid out the same way in the header and every row, so
    /// they line up.
    List<Widget> layout(
      Widget Function(TableColumn) cell, {
      bool handles = false,
    }) => [
      const SizedBox(width: _start),
      for (final c in shown)
        if (c == shown.first)
          SizedBox(width: width(c), child: cell(c))
        else ...[
          if (handles)
            ResizeHandle(
              semanticLabel: l10n.browseResizeColumn(c.label(l10n)),
              color: Color.lerp(colors.border, colors.textFaint, 0.5),
              // The handle is on the column's start edge: dragging it
              // towards the start widens the column.
              onResize: (dx) => onResize(c, width(c) - dx),
              onResized: onResized,
            )
          else
            const SizedBox(width: ResizeHandle.width),
          SizedBox(
            width: width(c),
            child: Padding(
              // Clear of the boundary line before the column.
              padding: const EdgeInsetsDirectional.only(start: Spacing.sm - 2),
              child: cell(c),
            ),
          ),
        ],
      const SizedBox(width: _end),
    ];

    final header = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.symmetric(horizontal: BorderSide(color: colors.border)),
      ),
      child: SizedBox(
        height: context.layout.dense(40),
        child: Row(
          // Stretched, so the resize handles draw their lines full height.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: layout(
            (c) => _HeaderCell(
              column: c,
              sort: sort?.column == c.id ? sort : null,
              onTap: () => onSort(c),
            ),
            handles: true,
          ),
        ),
      ),
    );

    Widget row(int i, {Key? key}) => GestureDetector(
      key: key,
      onSecondaryTapUp: (details) => onContextMenu(i, details.globalPosition),
      child: _Row(
        odd: i.isOdd,
        selected: isSelected(i),
        onTap: () => onTap(i),
        children: layout((c) => _Cell(row: rows[i], column: c, cells: cells)),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: rows.isEmpty
              ? empty ?? const SizedBox.shrink()
              // One Tab stop for the rows, which the arrow keys and Enter
              // move through, rather than one per row.
              : Focus(
                  child: ExcludeFocus(
                    child: ListView.builder(
                      padding: const EdgeInsets.only(bottom: Spacing.lg),
                      // Rows are one line, so their height is measured once.
                      prototypeItem: row(0),
                      itemCount: rows.length,
                      itemBuilder: (context, i) =>
                          row(i, key: i == cursor ? cursorKey : ValueKey(i)),
                    ),
                  ),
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

  final TableColumn column;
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
        padding: const EdgeInsetsDirectional.only(end: Spacing.xs),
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
                style: BrowseTable._headerStyle(context.type).copyWith(
                  color: sort != null || state.hovered
                      ? colors.text
                      : Color.lerp(colors.textMuted, colors.text, 0.5),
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

/// The button and menu that show or hide [columns].
class BrowseColumnsMenu extends StatelessWidget {
  const BrowseColumnsMenu({
    super.key,
    required this.columns,
    required this.hidden,
    required this.onToggle,
  });

  final List<TableColumn> columns;
  final Set<String> hidden;
  final ValueChanged<TableColumn> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return Menu(
      items: [
        for (final c in columns)
          MenuItem(
            label: c.label(l10n),
            selected: !hidden.contains(c.id),
            onPressed: () => onToggle(c),
          ),
      ],
      builder: (context, toggle) => Pressable(
        onPressed: toggle,
        semanticLabel: l10n.browseColumns,
        borderRadius: BorderRadius.circular(Radii.sm),
        builder: (context, state) => Container(
          width: MediaQuery.textScalerOf(context).scale(34),
          height: MediaQuery.textScalerOf(context).scale(34),
          decoration: BoxDecoration(
            color: state.pressed
                ? colors.border
                : state.hovered
                ? colors.surfaceSunken
                : null,
            borderRadius: BorderRadius.circular(Radii.sm),
          ),
          child: Icon(
            MemukiIcons.columns,
            size: 16,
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
    required this.selected,
    required this.onTap,
    required this.children,
    this.odd = false,
  });

  /// Every other row is a shade apart, so a line is easy to follow across.
  final bool odd;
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
            : odd
            ? Color.lerp(colors.background, colors.surface, 0.35)!
            : Colors.transparent,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(vertical: context.layout.dense(7)),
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
  final TableColumn column;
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

/// Widths for [shown] columns in [available] room. A width the user
/// [chosen] is kept as it is. Metadata columns are as wide as their
/// [content], within their range. Flexible text columns share what is left
/// in proportion to their content, never narrower than their minimum; when
/// that does not fit, the widths add up to more than [available] and the
/// table scrolls sideways.
const _shareBase = 160.0;

Map<String, double> fitColumns(
  List<TableColumn> shown, {
  required double available,
  required Map<String, double> content,
  required Map<String, double> chosen,
}) {
  double fitted(TableColumn c) =>
      (content[c.id] ?? c.minWidth).clamp(c.minWidth, c.maxWidth);
  final out = <String, double>{
    for (final c in shown)
      if (chosen[c.id] case final w?)
        c.id: w
      else if (!c.flexible)
        c.id: fitted(c),
  };
  final open = [
    for (final c in shown)
      if (!out.containsKey(c.id)) c,
  ];
  final room = available - out.values.fold(0.0, (a, b) => a + b);
  // A base added to each share keeps short and long text columns within
  // about a factor of two of each other.
  double share(TableColumn c) => fitted(c) + _shareBase;
  final weight = open.fold(0.0, (a, c) => a + share(c));
  for (final c in open) {
    out[c.id] = (room * share(c) / weight).clamp(c.minWidth, double.infinity);
  }
  return out;
}
