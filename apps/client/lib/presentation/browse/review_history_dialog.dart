import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ids.dart';
import '../../domain/review.dart';
import '../../domain/review_history.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../storage/providers.dart';
import '../components/dialogs.dart';
import '../study/review_screen.dart' show formatInterval;
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/spacing.dart';

/// Shows a card's reviews, burns, and unburns, newest first. Undone events
/// are struck through; the undos themselves are not listed.
Future<void> showReviewHistory(
  BuildContext context,
  WidgetRef ref,
  StudyCardId cardId,
) async {
  final history = ReviewHistory(
    await ref.read(reviewRepositoryProvider).history(cardId),
  );
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context);
  final events = [
    for (final e in history.events.reversed)
      if (e.kind != ReviewEventKind.undo) e,
  ];
  await showDetails(
    context,
    title: l10n.browseReviewHistory,
    body: events.isEmpty
        ? Text(l10n.historyEmpty, style: context.type.body)
        : Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: events.length,
                separatorBuilder: (_, _) => const SizedBox(height: Spacing.sm),
                itemBuilder: (context, i) => _Event(
                  event: events[i],
                  undone: !history.isInEffect(events[i]),
                ),
              ),
            ),
          ),
  );
}

class _Event extends StatelessWidget {
  const _Event({required this.event, required this.undone});

  final ReviewEvent event;
  final bool undone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final material = MaterialLocalizations.of(context);
    // The time as the reviewing device saw it.
    final local = event.at.add(event.utcOffset);
    final when =
        '${material.formatMediumDate(local)} · '
        '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
    final (what, tone) = switch (event.kind) {
      ReviewEventKind.review => switch (event.grade!) {
        Grade.again => (l10n.gradeAgain, colors.again),
        Grade.hard => (l10n.gradeHard, colors.hard),
        Grade.good => (l10n.gradeGood, colors.good),
        Grade.easy => (l10n.gradeEasy, colors.easy),
      },
      ReviewEventKind.burn => (l10n.historyBurn, colors.burned),
      ReviewEventKind.unburn => (l10n.historyUnburn, colors.burned),
      _ => (l10n.historyReschedule, null),
    };
    final details = [
      _state(l10n, event.stateBefore),
      if (event.dueAfter case final due?)
        l10n.historyNext(formatInterval(l10n, due.difference(event.at))),
      if (event.responseTime case final t?)
        l10n.historySeconds((t.inMilliseconds / 1000).toStringAsFixed(1)),
    ].join(' · ');
    final strike = undone
        ? const TextStyle(decoration: TextDecoration.lineThrough)
        : const TextStyle();
    return Semantics(
      label: undone ? l10n.historyUndone(what) : null,
      child: Opacity(
        opacity: undone ? 0.5 : 1,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Badge(label: what, tone: tone, style: strike),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(when, style: context.type.body.merge(strike)),
                  Text(
                    details,
                    style: context.type.caption
                        .copyWith(color: colors.textMuted)
                        .merge(strike),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _state(AppLocalizations l10n, StudyCardState state) =>
      switch (state) {
        StudyCardState.newCard => l10n.cardStateNew,
        StudyCardState.learning ||
        StudyCardState.relearning => l10n.cardStateLearning,
        StudyCardState.review => l10n.cardStateReview,
        StudyCardState.burned => l10n.cardStateBurned,
      };
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.tone, required this.style});

  final String label;
  final ToneColors? tone;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 84,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: tone?.soft ?? colors.surfaceSunken,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: context.type.label
            .copyWith(color: tone?.onSoft ?? colors.textMuted)
            .merge(style),
      ),
    );
  }
}
