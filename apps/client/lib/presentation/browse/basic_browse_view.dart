import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/card_generation.dart';
import '../../domain/content/card_renderer.dart';
import '../../domain/content/content_node.dart';
import '../../domain/content/content_parser.dart';
import '../../domain/content/mark_kinds.dart';
import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../../domain/review.dart';
import '../../domain/review_history.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/icons.dart';
import '../components/indicators.dart';
import '../components/pressable.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/memuki_type.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'browse_table.dart';
import 'card_state_mark.dart';

/// The Basic browser's rows as tiles in a grid whose columns follow the
/// width. Notes are about content: what each teaches, what that means, and
/// the cards it is studied as; below [gridFrom] they are a list. Cards are
/// about progress: each card's question and answer, state, next review, and
/// review record; they stay tiles, one across on a phone.
class BasicBrowseView extends StatelessWidget {
  const BasicBrowseView({
    super.key,
    required this.rows,
    required this.cells,
    required this.untitled,
    required this.isSelected,
    required this.cursor,
    required this.cursorKey,
    required this.onTap,
    this.empty,
  });

  /// [BrowsedNote]s or [BrowsedCard]s, typed as the browser's rows.
  final List<Object> rows;

  /// For deck and card names.
  final BrowseCells cells;

  /// Shown for a note whose first field is empty.
  final String untitled;
  final bool Function(int index) isSelected;

  /// The entry the keyboard is on, which gets [cursorKey], or -1.
  final int cursor;
  final GlobalKey cursorKey;
  final ValueChanged<int> onTap;

  /// Shown in place of the entries when there are none.
  final Widget? empty;

  /// Below this width the notes are a list, one under another.
  static const gridFrom = 560.0;

  /// The narrowest a grid tile gets, and the most columns: a few readable
  /// tiles across rather than as many as fit.
  static const _tileWidth = 300.0;
  static const _maxColumns = 4;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.colors.border)),
    ),
    child: rows.isEmpty
        // No [empty] yet means the rows are still loading.
        ? empty ?? const _Skeleton()
        : LayoutBuilder(
            builder: (context, constraints) {
              final cards = rows.first is BrowsedCard;
              if (!cards && constraints.maxWidth < gridFrom) {
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: Spacing.lg),
                  itemCount: rows.length,
                  itemBuilder: (context, i) => _item(context, i, grid: false),
                );
              }
              // Rows of tiles built as they scroll in, each as tall as its
              // fullest tile, so text wraps rather than being cut short.
              // Columns follow the width, fewer beside the editor.
              const gap = Spacing.md;
              final room = constraints.maxWidth - 2 * Spacing.md;
              final columns = ((room + gap) / (_tileWidth + gap)).floor().clamp(
                1,
                _maxColumns,
              );
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.md,
                  Spacing.md,
                  Spacing.md,
                  Spacing.lg,
                ),
                itemCount: (rows.length / columns).ceil(),
                itemBuilder: (context, row) => Padding(
                  padding: const EdgeInsets.only(bottom: gap),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < columns; c++) ...[
                          if (c > 0) const SizedBox(width: gap),
                          Expanded(
                            child: row * columns + c < rows.length
                                ? _item(context, row * columns + c, grid: true)
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
  );

  Widget _item(BuildContext context, int i, {required bool grid}) {
    if (rows[i] case final BrowsedCard card) {
      return _CardTile(
        key: i == cursor ? cursorKey : ValueKey(card.card.id),
        card: card,
        cells: cells,
        // Reloaded rows refetch what tiles show, so edits appear.
        generation: identityHashCode(rows),
        untitled: untitled,
        selected: isSelected(i),
        onTap: () => onTap(i),
      );
    }
    final note = rows[i] as BrowsedNote;
    final key = i == cursor ? cursorKey : ValueKey(note.id);
    final cards = cells.noteCards(note);
    final noteType = cells.text(note, BrowseColumn.noteType);
    return grid
        ? _Tile(
            key: key,
            note: note,
            noteType: noteType,
            cards: cards,
            untitled: untitled,
            selected: isSelected(i),
            onTap: () => onTap(i),
          )
        : _Entry(
            key: key,
            note: note,
            noteType: noteType,
            cards: cards,
            untitled: untitled,
            selected: isSelected(i),
            onTap: () => onTap(i),
          );
  }
}

typedef _Card = ({String name, CardFilter state, String deck});

/// One line of [text]: line breaks and runs of spaces become one space.
String _line(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// The decks of [cards], each once, in card order.
List<String> _decksOf(List<_Card> cards) => [
  ...{
    for (final c in cards)
      if (c.deck.isNotEmpty) c.deck,
  },
];

/// What a note says, after what it teaches: muted, but brighter than
/// metadata.
Color _secondary(MemukiColors colors) =>
    Color.lerp(colors.textMuted, colors.text, 0.3)!;

/// A note as a tile of the grid: what it teaches, large, over what it means,
/// with its note type at the top and its cards and decks along the bottom.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.note,
    required this.noteType,
    required this.cards,
    required this.untitled,
    required this.selected,
    required this.onTap,
  });

  final BrowsedNote note;
  final String noteType;
  final List<_Card> cards;
  final String untitled;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = context.type;
    final title = _line(note.sortText);
    final preview = _line(note.previewText);
    final decks = _decksOf(cards);
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      onPressed: onTap,
      selected: selected,
      borderRadius: radius,
      builder: (context, state) {
        final hovered = state.hovered || state.pressed;
        return AnimatedContainer(
          duration: Motion.quick,
          padding: const EdgeInsets.all(Spacing.md),
          decoration: BoxDecoration(
            color: selected
                ? colors.accent.soft
                : hovered
                ? colors.surfaceRaised
                : colors.surface,
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? colors.accent.base
                  : hovered
                  ? colors.textFaint
                  : colors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title.isEmpty ? untitled : title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: type.title.copyWith(
                        color: selected
                            ? colors.accent.onSoft
                            : title.isEmpty
                            ? colors.textMuted
                            : null,
                      ),
                    ),
                  ),
                  if (noteType.isNotEmpty) ...[
                    const SizedBox(width: Spacing.sm),
                    Padding(
                      // Level with the first line of the title.
                      padding: const EdgeInsets.only(top: 7),
                      child: _NoteType(noteType),
                    ),
                  ],
                ],
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: Spacing.xs),
                Text(
                  preview,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  // Brighter than other secondary text: it is what the note
                  // means.
                  style: type.label
                      .weight(FontWeight.w400)
                      .copyWith(
                        fontSize: 15,
                        height: 22 / 15,
                        color: Color.lerp(colors.textMuted, colors.text, 0.55),
                      ),
                ),
              ],
              // Metadata sits at the bottom, under the content.
              const Spacer(),
              if (cards.isNotEmpty) ...[
                const SizedBox(height: Spacing.md),
                _CardLabels(cards, shown: 5, decks: decks),
              ],
              if (decks.isNotEmpty) ...[
                const SizedBox(height: Spacing.sm),
                _Decks(decks),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// A note's note type, as quiet metadata.
class _NoteType extends StatelessWidget {
  const _NoteType(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 140),
    child: Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.type.caption.copyWith(
        fontSize: 13,
        color: _secondary(context.colors),
      ),
    ),
  );
}

/// The decks a note's cards are in: the first two by name and a count of
/// the rest, all of them named in the tooltip.
class _Decks extends StatelessWidget {
  const _Decks(this.decks);

  final List<String> decks;

  static const _named = 2;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = [
      ...decks.take(_named),
      if (decks.length > _named) '+${decks.length - _named}',
    ].join(' · ');
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(MemukiIcons.decks, size: 14, color: colors.textMuted),
        const SizedBox(width: Spacing.xs),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.caption.copyWith(color: _secondary(colors)),
          ),
        ),
      ],
    );
    return decks.length > _named
        ? Tooltip(message: decks.join('\n'), child: row)
        : row;
  }
}

/// A note in the phone list: what it teaches over what it means, its note
/// type at the end, and its cards and decks under them.
class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.note,
    required this.noteType,
    required this.cards,
    required this.untitled,
    required this.selected,
    required this.onTap,
  });

  final BrowsedNote note;
  final String noteType;
  final List<_Card> cards;
  final String untitled;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = context.type;
    final title = _line(note.sortText);
    final preview = _line(note.previewText);
    final decks = _decksOf(cards);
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
            context.layout.dense(Spacing.sm + 2),
            Spacing.md,
            context.layout.dense(Spacing.sm + 2),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isEmpty ? untitled : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type.body
                          .weight(FontWeight.w500)
                          .copyWith(
                            color: selected
                                ? colors.accent.onSoft
                                : title.isEmpty
                                ? colors.textMuted
                                : null,
                          ),
                    ),
                    if (preview.isNotEmpty)
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: type.label
                            .weight(FontWeight.w400)
                            .copyWith(color: _secondary(colors)),
                      ),
                    if (cards.isNotEmpty) ...[
                      const SizedBox(height: Spacing.xs + 2),
                      _CardLabels(cards, shown: 3, decks: decks),
                    ],
                    if (decks.isNotEmpty) ...[
                      const SizedBox(height: Spacing.xs),
                      _Decks(decks),
                    ],
                  ],
                ),
              ),
              if (noteType.isNotEmpty) ...[
                const SizedBox(width: Spacing.sm),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: _NoteType(noteType),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A note's cards as labels, coloured by state, the first [shown] and a
/// count of the rest. They wrap, never cut short. Where the note's cards
/// are in more than one of [decks], each names its deck in its tooltip.
class _CardLabels extends StatelessWidget {
  const _CardLabels(this.cards, {required this.shown, required this.decks});

  final List<_Card> cards;
  final int shown;
  final List<String> decks;

  @override
  Widget build(BuildContext context) {
    final more = cards.length > shown + 1;
    return Wrap(
      spacing: Spacing.xs,
      runSpacing: Spacing.xs,
      children: [
        for (final card in more ? cards.take(shown) : cards)
          _CardLabel(
            card.name,
            state: card.state,
            deck: decks.length > 1 ? card.deck : null,
          ),
        if (more) _CardLabel('+${cards.length - shown}'),
      ],
    );
  }
}

/// A card the note is studied as, such as Recognition or Cloze 2, tinted in
/// its [state]'s colour, which its tooltip and screen reader label name.
class _CardLabel extends StatelessWidget {
  const _CardLabel(this.name, {this.state, this.deck});

  final String name;
  final CardFilter? state;

  /// Named in the tooltip, when the note's cards are in several decks.
  final String? deck;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = this.state;
    final tint = state == null ? null : cardStateColor(colors, state);
    final label = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm - 2,
        vertical: 1,
      ),
      decoration: BoxDecoration(
        color: tint == null
            ? colors.surfaceSunken
            : Color.lerp(colors.surface, tint, 0.16),
        border: Border.all(
          color: tint == null
              ? colors.border
              : Color.lerp(colors.border, tint, 0.55)!,
        ),
        borderRadius: BorderRadius.circular(Radii.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state == CardFilter.burned) ...[
            Icon(MemukiIcons.burned, size: 12, color: tint),
            const SizedBox(width: 2),
          ],
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.caption.copyWith(color: colors.text),
            ),
          ),
        ],
      ),
    );
    if (state == null) return label;
    final stateName = cardStateLabel(AppLocalizations.of(context), state);
    final about = [stateName, ?deck].join(' · ');
    return Tooltip(
      message: about,
      child: Semantics(
        label: '$name: $about',
        excludeSemantics: true,
        child: label,
      ),
    );
  }
}

/// A card's note, for its question and answer, loaded as its tile comes into
/// view. The second part of the key changes when the rows reload.
final _cardNoteProvider = FutureProvider.autoDispose
    .family<Note?, (NoteId, int)>(
      (ref, key) => ref.watch(noteRepositoryProvider).note(key.$1),
    );

/// How many of a card's reviews in effect it was recalled in, graded above
/// Again, from its review history. Keyed by its review count too, so a new
/// review refetches it.
final _recallProvider = FutureProvider.autoDispose
    .family<({int reviews, int recalled}), (StudyCardId, int)>((
      ref,
      key,
    ) async {
      final history = ReviewHistory(
        await ref.watch(reviewRepositoryProvider).history(key.$1),
      );
      final reviews = [
        for (final event in history.actions)
          if (event.kind == ReviewEventKind.review) event,
      ];
      return (
        reviews: reviews.length,
        recalled: reviews.where((e) => e.grade != Grade.again).length,
      );
    });

/// Reviews a card needs before its recall rate says anything.
const _recallFrom = 5;

/// A card as a tile: its template, state-tinted as in the notes grid, and
/// note type; its question over its answer; then where it is in learning:
/// its state, when it comes back, and its review record.
class _CardTile extends ConsumerWidget {
  const _CardTile({
    super.key,
    required this.card,
    required this.cells,
    required this.generation,
    required this.untitled,
    required this.selected,
    required this.onTap,
  });

  final BrowsedCard card;
  final BrowseCells cells;
  final int generation;
  final String untitled;
  final bool selected;
  final VoidCallback onTap;

  /// The card's front and back as plain text, once its note has loaded.
  (String, String)? _sides(Note? note) {
    final template = cells.templateOf(card.card.templateId);
    if (note == null || template == null) return null;
    final (type, source) = template;
    final rendered = renderCard(
      parseContent(source.source).nodes,
      fieldsByName(type, note.fields),
      cloze: card.card.cloze,
    );
    final kinds = MarkKinds.builtIn;
    return (
      _line(kinds.plainText(_filled(rendered.front))),
      _line(kinds.plainText(_filled(rendered.back))),
    );
  }

  /// A rendered side with its fields replaced by their values: as a
  /// template mark a field reads as nothing, but rendered it holds the
  /// note's text.
  static List<ContentNode> _filled(List<ContentNode> nodes) => [
    for (final node in nodes)
      ...switch (node) {
        MarkNode(key: 'field', :final content) => _filled(content ?? const []),
        MarkNode(:final content?) => [node.copyWith(content: _filled(content))],
        _ => [node],
      },
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final type = context.type;
    final l10n = AppLocalizations.of(context);
    final state = cells.state(card)!;
    final sides = _sides(
      ref.watch(_cardNoteProvider((card.card.noteId, generation))).value,
    );
    // Until the note loads, or where the front shows no text, the note's
    // first field stands in for the question.
    final question = switch (sides?.$1) {
      final front? when front.isNotEmpty => front,
      _ => _line(card.sortText),
    };
    final answer = sides?.$2 ?? '';
    final noteType = cells.text(card, BrowseColumn.noteType);
    final deck = cells.text(card, BrowseColumn.deck);
    final recall = card.reviewCount < _recallFrom
        ? null
        : ref.watch(_recallProvider((card.card.id, card.reviewCount))).value;
    final record = [
      if (recall != null && recall.reviews >= _recallFrom)
        l10n.browseRecalled((100 * recall.recalled / recall.reviews).round()),
      if (card.lapses > 0) l10n.browseForgotten(card.lapses),
    ].join(' · ');
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      onPressed: onTap,
      selected: selected,
      borderRadius: radius,
      builder: (context, pressState) {
        final hovered = pressState.hovered || pressState.pressed;
        return AnimatedContainer(
          duration: Motion.quick,
          padding: const EdgeInsets.all(Spacing.md),
          decoration: BoxDecoration(
            color: selected
                ? colors.accent.soft
                : hovered
                ? colors.surfaceRaised
                : colors.surface,
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? colors.accent.base
                  : hovered
                  ? colors.textFaint
                  : colors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _CardLabel(
                        cells.text(card, BrowseColumn.card),
                        state: state,
                      ),
                    ),
                  ),
                  if (noteType.isNotEmpty) ...[
                    const SizedBox(width: Spacing.sm),
                    _NoteType(noteType),
                  ],
                ],
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                question.isEmpty ? untitled : question,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: type.heading.copyWith(
                  color: selected
                      ? colors.accent.onSoft
                      : question.isEmpty
                      ? colors.textMuted
                      : null,
                ),
              ),
              if (answer.isNotEmpty) ...[
                const SizedBox(height: Spacing.xs),
                Text(
                  answer,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: type.label
                      .weight(FontWeight.w400)
                      .copyWith(color: _secondary(colors)),
                ),
              ],
              const Spacer(),
              const SizedBox(height: Spacing.md),
              Divider(height: 1, color: colors.border),
              const SizedBox(height: Spacing.sm + 2),
              Row(
                children: [
                  CardStateMark(state),
                  const SizedBox(width: Spacing.xs),
                  Flexible(
                    child: Text(
                      [
                        cardStateLabel(l10n, state),
                        ?_when(l10n, Localizations.localeOf(context), state),
                      ].join(' · '),
                      style: type.label
                          .weight(FontWeight.w500)
                          .copyWith(color: colors.text),
                    ),
                  ),
                ],
              ),
              if (record.isNotEmpty) ...[
                const SizedBox(height: Spacing.xs),
                Text(
                  record,
                  style: type.caption.copyWith(color: _secondary(colors)),
                ),
              ],
              if (deck.isNotEmpty) ...[
                const SizedBox(height: Spacing.sm),
                _Decks([deck]),
              ],
            ],
          ),
        );
      },
    );
  }

  /// When the card comes back, in everyday words, or why it does not.
  String? _when(AppLocalizations l10n, Locale locale, CardFilter state) {
    final now = cells.now;
    switch (state) {
      case CardFilter.newCards:
        return l10n.browseNotStudied;
      case CardFilter.burned:
        return l10n.browseBurnedNote;
      case CardFilter.suspended:
        return l10n.browseSuspendedNote;
      case CardFilter.buried:
        final until = card.card.buriedUntil;
        return until == null
            ? null
            : l10n.browseBuriedUntil(_day(until, locale));
      case CardFilter.learning || CardFilter.review:
        final due = card.due?.toLocal();
        if (due == null) return null;
        final local = now.toLocal();
        final today = DateTime(local.year, local.month, local.day);
        final days = DateTime(
          due.year,
          due.month,
          due.day,
        ).difference(today).inDays;
        if (!due.isAfter(local)) {
          return days < 0 ? l10n.browseOverdue(-days) : l10n.browseDueNow;
        }
        final minutes = due.difference(local).inMinutes;
        if (minutes < 60) {
          return l10n.browseDueInMinutes(minutes < 1 ? 1 : minutes);
        }
        if (days == 0) {
          return l10n.browseDueInHours(due.difference(local).inHours);
        }
        if (days == 1) return l10n.browseDueTomorrow;
        if (days < 30) return l10n.browseDueInDays(days);
        return l10n.browseDueOn(_day(due, locale));
    }
  }

  static String _day(DateTime at, Locale locale) =>
      DateFormat.yMMMd(locale.toLanguageTag()).format(at.toLocal());
}

/// Pulsing placeholder tiles in the grid's layout while the rows load.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tile = Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: colors.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBar(width: 0.4, height: 22),
          SizedBox(height: Spacing.sm),
          SkeletonBar(width: 0.6),
          SizedBox(height: Spacing.lg),
          SkeletonBar(width: 0.25, height: 18),
          SizedBox(height: Spacing.sm),
          SkeletonBar(width: 0.2, height: 12),
        ],
      ),
    );
    return Skeleton(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = Spacing.md;
          final room = constraints.maxWidth - 2 * Spacing.md;
          final columns = constraints.maxWidth < BasicBrowseView.gridFrom
              ? 1
              : ((room + gap) / (BasicBrowseView._tileWidth + gap))
                    .floor()
                    .clamp(1, BasicBrowseView._maxColumns);
          return ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(Spacing.md),
            children: [
              for (var row = 0; row < 3; row++)
                Padding(
                  padding: const EdgeInsets.only(bottom: gap),
                  child: Row(
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) const SizedBox(width: gap),
                        Expanded(child: tile),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
