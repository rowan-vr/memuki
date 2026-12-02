import 'package:flutter/widgets.dart';

import '../../domain/review.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/repositories/browse_repository.dart';
import '../components/icons.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';

/// The state a card shows in the browser: being suspended or buried comes
/// before its scheduling state.
CardFilter cardStateOf(BrowsedCard card, DateTime now) => _stateOf(
  card.state,
  suspended: card.card.suspended,
  buriedUntil: card.card.buriedUntil,
  now: now,
);

/// The state of one of a [BrowsedNote]'s cards, as for [cardStateOf].
CardFilter noteCardState(BrowsedNoteCard card, DateTime now) => _stateOf(
  card.state,
  suspended: card.suspended,
  buriedUntil: card.buriedUntil,
  now: now,
);

CardFilter _stateOf(
  StudyCardState state, {
  required bool suspended,
  required DateTime? buriedUntil,
  required DateTime now,
}) {
  if (suspended) return CardFilter.suspended;
  if (buriedUntil?.isAfter(now) ?? false) return CardFilter.buried;
  return switch (state) {
    StudyCardState.newCard => CardFilter.newCards,
    StudyCardState.learning || StudyCardState.relearning => CardFilter.learning,
    StudyCardState.review => CardFilter.review,
    StudyCardState.burned => CardFilter.burned,
  };
}

String cardStateLabel(AppLocalizations l10n, CardFilter state) =>
    switch (state) {
      CardFilter.newCards => l10n.cardStateNew,
      CardFilter.learning => l10n.cardStateLearning,
      CardFilter.review => l10n.cardStateReview,
      CardFilter.burned => l10n.cardStateBurned,
      CardFilter.suspended => l10n.cardStateSuspended,
      CardFilter.buried => l10n.cardStateBuried,
    };

/// A muted colour per state, from the palette. Review is the ordinary state,
/// so it stays neutral.
Color cardStateColor(MemukiColors colors, CardFilter state) => switch (state) {
  CardFilter.newCards => colors.swatches[MemukiAccent.blue]!.base,
  CardFilter.learning => colors.swatches[MemukiAccent.mustard]!.base,
  CardFilter.review => colors.textFaint,
  CardFilter.burned => colors.burned.base,
  CardFilter.suspended => colors.danger,
  CardFilter.buried => colors.swatches[MemukiAccent.purple]!.base,
};

/// A small mark in a state's colour, always next to the state's name or a
/// date, so colour is never the only sign. Burned cards get the flame used
/// for them elsewhere.
class CardStateMark extends StatelessWidget {
  const CardStateMark(this.state, {super.key});

  final CardFilter state;

  static const size = 16.0;

  @override
  Widget build(BuildContext context) {
    final color = cardStateColor(context.colors, state);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: state == CardFilter.burned
              ? Icon(MemukiIcons.burned, size: 12, color: color)
              : Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
        ),
      ),
    );
  }
}
