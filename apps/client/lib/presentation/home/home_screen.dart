import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/stats.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../scheduler/study_queue.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/icons.dart';
import '../components/indicators.dart';
import '../components/panel.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../decks/decks_screen.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../settings/sync_account_sections.dart';
import '../stats/stats_screen.dart';
import '../study/review_screen.dart';
import '../theme/app_theme.dart';
import '../theme/breakpoints.dart';
import '../theme/motion.dart';
import '../theme/spacing.dart';

/// How many reviews a collection has had today.
final reviewedTodayProvider = StreamProvider.autoDispose
    .family<int, CollectionId>((ref, collectionId) async* {
      // Watch everything before the first await: the Ref may be disposed after.
      final stats = ref.watch(statsRepositoryProvider);
      final collection = (await ref.watch(collectionsProvider.future))
          .where((c) => c.id == collectionId)
          .firstOrNull;
      // Gone, such as a new device's starting collection that sync replaced:
      // Home switches to another one.
      if (collection == null) {
        yield 0;
        return;
      }
      yield* stats.watchReviewedToday(collection);
    });

/// A collection's latest study sessions, newest first.
final recentSessionsProvider = StreamProvider.autoDispose
    .family<List<StudySession>, CollectionId>(
      (ref, collection) =>
          ref.watch(statsRepositoryProvider).watchSessions(collection),
    );

/// Home: what there is to study today, and the notes changed most recently.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final collection = ref.watch(activeCollectionProvider(l10n)).value;
    final sessions = collection == null
        ? const <StudySession>[]
        : ref.watch(recentSessionsProvider(collection)).value ??
              const <StudySession>[];
    final decks = collection == null
        ? const <Deck>[]
        : ref.watch(decksProvider(collection)).value ?? const <Deck>[];
    final starts = readStudyStarts(ref.read(devicePreferencesProvider));
    return Screen(
      maxWidth: PageWidth.standard,
      title: l10n.navHome,
      scrollsUnderBars: true,
      body: PullToSync(
        child: ListView(
          padding: pagePadding(context),
          children: [
            PageWidth(
              maxWidth: PageWidth.standard,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Without the rail, which says so, sync's problems show here.
                  if (WindowSize.of(context) == WindowSize.compact)
                    const SyncTroubleRow(spacing: Spacing.xl),
                  if (collection != null)
                    Entrance(child: _Today(collection: collection)),
                  if (sessions.isNotEmpty) ...[
                    const SizedBox(height: Spacing.xl),
                    SectionHeader(title: l10n.homeRecentSessions),
                    RowGroup(
                      children: [
                        for (final session in sessions)
                          _SessionRow(
                            session: session,
                            decks: decks,
                            starts: starts,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the collection has to study today across its decks, how many
/// reviews were done today, and a button to study the first deck with cards
/// left.
class _Today extends ConsumerWidget {
  const _Today({required this.collection});

  final CollectionId collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final decks = ref.watch(decksProvider(collection)).value;
    final queues = ref.watch(deckQueuesProvider(collection)).value;
    final updating = ref.watch(deckQueuesUpdatingProvider(collection));
    final reviewed = ref.watch(reviewedTodayProvider(collection)).value;
    // A deck's queue counts the decks below it, so only the top ones add up.
    final top = [
      for (final deck in decks ?? const <Deck>[])
        if (deck.parentId == null) deck,
    ]..sort((a, b) => a.name.compareTo(b.name));
    final topQueues = [
      for (final deck in top)
        if (queues?[deck.id] case final study?) (deck, study.queue),
    ];
    int total(int Function(StudyQueue) count) =>
        topQueues.fold(0, (sum, e) => sum + count(e.$2));
    bool ready(Deck deck) => queues?[deck.id]?.queue.next != null;
    // The deck last studied while it has cards ready, else the one with the
    // most to study.
    final last = switch (ref.watch(recentSessionsProvider(collection)).value) {
      [final session, ...] => _sessionDeck(
        session,
        decks ?? const [],
        readStudyStarts(ref.read(devicePreferencesProvider)),
      ),
      _ => null,
    };
    int size(StudyQueue q) => q.newCount + q.learningCount + q.reviewCount;
    final next = last != null && ready(last)
        ? last
        : topQueues
              .where((e) => e.$2.next != null)
              .fold<(Deck, StudyQueue)?>(
                null,
                (best, e) =>
                    best == null || size(e.$2) > size(best.$2) ? e : best,
              )
              ?.$1;
    final counts = [
      (l10n.cardStateNew, total((q) => q.newCount), colors.accent.base),
      (
        l10n.cardStateLearning,
        total((q) => q.learningCount),
        colors.again.base,
      ),
      (l10n.cardStateReview, total((q) => q.reviewCount), colors.good.base),
    ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.homeToday, style: context.type.heading),
          const SizedBox(height: Spacing.md),
          AnimatedSwitcher(
            duration: Motion.enabled(context) ? Motion.standard : Duration.zero,
            child: queues == null
                ? Skeleton(
                    child: Row(
                      children: [
                        for (var i = 0; i < 3; i++)
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: Spacing.xs,
                              children: [
                                SkeletonBar(width: 0.4, height: 12),
                                SkeletonBar(width: 0.25, height: 24),
                              ],
                            ),
                          ),
                      ],
                    ),
                  )
                : Skeleton(
                    // Not the loading skeleton, so the switcher fades between.
                    key: const ValueKey('counts'),
                    pulsing: updating,
                    child: Row(
                      children: [
                        for (final (label, count, color) in counts)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  style: context.type.label.copyWith(
                                    color: colors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: Spacing.xs),
                                Text(
                                  '$count',
                                  style: context.type.title.copyWith(
                                    color: count == 0
                                        ? colors.textFaint
                                        : color,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: Spacing.sm),
          Text(
            queues != null && next == null
                ? l10n.homeAllDone
                : l10n.homeReviewedToday(reviewed ?? 0),
            style: context.type.caption.copyWith(color: colors.textMuted),
          ),
          if (next != null) ...[
            const SizedBox(height: Spacing.lg),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Button(
                label: l10n.decksStudy(next.name),
                icon: MemukiIcons.study,
                onPressed: () =>
                    StudyRoute(id: next.id.value).push<void>(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The deck [session] was studied from: the one its review was started from
/// on this device, when that holds every card reviewed, else the lowest deck
/// that does.
Deck? _sessionDeck(
  StudySession session,
  List<Deck> decks,
  List<({DeckId deck, DateTime at})> starts,
) {
  final common = _commonDeck(session.deckIds, decks);
  // The latest start shortly before the first review.
  final started = starts
      .where(
        (s) =>
            !s.at.isAfter(session.start) &&
            session.start.difference(s.at) <= const Duration(minutes: 30),
      )
      .lastOrNull;
  final byId = {for (final d in decks) d.id: d};
  for (var d = common; d != null; d = byId[d.parentId]) {
    if (d.id == started?.deck) return d;
  }
  return common;
}

/// The lowest deck holding all of [ids], or null when only the whole
/// collection does.
Deck? _commonDeck(Set<DeckId> ids, List<Deck> decks) {
  final byId = {for (final d in decks) d.id: d};
  List<Deck> path(DeckId id) {
    final path = <Deck>[];
    for (var d = byId[id]; d != null; d = byId[d.parentId]) {
      path.insert(0, d);
    }
    return path;
  }

  final paths = [for (final id in ids) path(id)];
  if (paths.any((p) => p.isEmpty)) return null;
  Deck? common;
  for (var i = 0; ; i++) {
    if (paths.any((p) => i >= p.length || p[i].id != paths.first[i].id)) {
      return common;
    }
    common = paths.first[i];
  }
}

/// A study session: the deck it covered, when, how many reviews and how
/// long, and the share recalled; studies that deck again.
class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.session,
    required this.decks,
    required this.starts,
  });

  final StudySession session;
  final List<Deck> decks;

  /// The decks reviews were started from on this device (see
  /// [readStudyStarts]).
  final List<({DeckId deck, DateTime at})> starts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final deck = _sessionDeck(session, decks, starts);
    final name = deck?.name ?? l10n.browseAllDecks;
    final start = session.start.toLocal();
    final days = DateUtils.dateOnly(DateTime.now())
        .difference(DateUtils.dateOnly(start))
        .inDays;
    final time = TimeOfDay.fromDateTime(start).format(context);
    final when = switch (days) {
      0 => l10n.homeSessionToday(time),
      1 => l10n.homeSessionYesterday(time),
      < 7 => '${DateFormat.E(locale).format(start)} $time',
      _ => DateFormat.MMMd(locale).format(start),
    };
    final colors = context.colors;
    return ListRow(
      title: session.burned ? l10n.studyBurnedTitle(name) : name,
      subtitle: l10n.homeSessionDetail(
        when,
        session.reviews,
        studyDuration(l10n, session.time),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: Spacing.sm,
        children: [
          Text(
            l10n.homeSessionRecalled(
              (session.recalled * 100 / session.reviews).round(),
            ),
            style: context.type.label.copyWith(
              color: colors.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Icon(MemukiIcons.forward, size: 20, color: colors.textMuted),
        ],
      ),
      // Studies the same deck again; a session across top-level decks has
      // no one deck, so it opens the deck list instead.
      onTap: () => deck == null
          ? const DecksRoute().go(context)
          : StudyRoute(
              id: deck.id.value,
              burned: session.burned,
            ).push<void>(context),
    );
  }
}
