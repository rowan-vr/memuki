import 'package:flutter/material.dart';

import '../../domain/ids.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/icons.dart';
import '../components/pressable.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_type.dart';
import '../theme/spacing.dart';

/// The Basic browser's notes: one entry per note, with its sort field, a
/// preview of the field after it, and its deck. Rows are flush, as in the
/// Advanced table, so a range of selected notes reads as one block.
class BrowseNoteList extends StatelessWidget {
  const BrowseNoteList({
    super.key,
    required this.rows,
    required this.deckNames,
    required this.showDeck,
    required this.untitled,
    required this.isSelected,
    required this.cursor,
    required this.cursorKey,
    required this.onTap,
    this.empty,
  });

  /// [BrowsedNote]s, typed as the browser's rows.
  final List<Object> rows;
  final Map<DeckId, String> deckNames;

  /// Whether each entry names its deck, as when no deck is chosen.
  final bool showDeck;

  /// Shown for a note whose first field is empty.
  final String untitled;
  final bool Function(int index) isSelected;

  /// The entry the keyboard is on, which gets [cursorKey], or -1.
  final int cursor;
  final GlobalKey cursorKey;
  final ValueChanged<int> onTap;

  /// Shown in place of the entries when there are none.
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget entry(int i, {Key? key}) => _Entry(
      key: key,
      note: rows[i] as BrowsedNote,
      deck: showDeck ? deckNames[(rows[i] as BrowsedNote).deckId] : null,
      untitled: untitled,
      selected: isSelected(i),
      onTap: () => onTap(i),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: rows.isEmpty
          ? empty ?? const SizedBox.shrink()
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: Spacing.lg),
              // Entries are two lines each, so their height is measured once.
              prototypeItem: entry(0),
              itemCount: rows.length,
              itemBuilder: (context, i) =>
                  entry(i, key: i == cursor ? cursorKey : ValueKey(i)),
            ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.note,
    required this.deck,
    required this.untitled,
    required this.selected,
    required this.onTap,
  });

  final BrowsedNote note;
  final String? deck;
  final String untitled;
  final bool selected;
  final VoidCallback onTap;

  /// One line of [text]: line breaks and runs of spaces become one space.
  static String _line(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = context.type;
    final title = _line(note.sortText);
    final preview = _line(note.previewText);
    final deck = this.deck;
    return Pressable(
      onPressed: onTap,
      selected: selected,
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? colors.accent.soft
              : state.hovered || state.pressed
              ? colors.surface
              : null,
          border: Border(
            bottom: BorderSide(color: colors.border.withValues(alpha: 0.6)),
            // The accent bar marks the selection as well as the tint.
            left: BorderSide(
              color: selected ? colors.accent.base : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Spacing.md - 3,
            context.layout.dense(Spacing.sm - 1),
            Spacing.md,
            context.layout.dense(Spacing.sm - 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? untitled : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: selected
                          ? type.row.copyWith(color: colors.accent.onSoft)
                          : type.row,
                    ),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.label
                          .copyWith(color: colors.textMuted)
                          .weight(FontWeight.w400),
                    ),
                  ],
                ),
              ),
              if (deck != null) ...[
                const SizedBox(width: Spacing.md),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        MemukiIcons.decks,
                        size: 14,
                        color: colors.textFaint,
                      ),
                      const SizedBox(width: Spacing.xs),
                      Flexible(
                        child: Text(
                          deck,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption.copyWith(color: colors.textMuted),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
