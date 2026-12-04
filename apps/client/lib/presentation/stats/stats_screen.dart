import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/review.dart';
import '../../domain/stats.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../../storage/repositories/browse_repository.dart' show CardFilter;
import '../browse/browse_screen.dart' show treeOrder;
import '../browse/card_state_mark.dart';
import '../components/empty_state.dart';
import '../components/icons.dart';
import '../components/indicators.dart';
import '../components/menu.dart';
import '../components/panel.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../notes/note_editor_screen.dart' show decksProvider;
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

/// The statistics of a collection, or of a deck and its subdecks.
// shortcut: the deck's subtree is read once; moving decks shows on the next
// visit. Watch the decks too if that turns out to matter.
final statsProvider = StreamProvider.autoDispose
    .family<Stats, (CollectionId, DeckId?)>((ref, key) async* {
      final (collectionId, deckId) = key;
      // Watch everything before the first await: the Ref may be disposed after.
      final repository = ref.watch(collectionRepositoryProvider);
      final stats = ref.watch(statsRepositoryProvider);
      final collection = (await ref.watch(collectionsProvider.future))
          .firstWhere((c) => c.id == collectionId);
      final decks = deckId == null
          ? null
          : await repository.deckSubtree(deckId);
      yield* stats.watch(collection, deckIds: decks);
    });

/// How far back the activity chart and retention look.
enum StatsPeriod {
  month(30),
  quarter(90),
  year(365),
  all(null);

  const StatsPeriod(this.days);

  final int? days;
}

/// Statistics of the active collection: today, the cards in each state,
/// retention, streaks, reviews over a period, and a calendar of the past
/// year, laid out as a dashboard that folds to one column on phones.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key, this.deckId});

  /// The deck to show at first, or null for the whole collection.
  final DeckId? deckId;

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  late DeckId? _deckId = widget.deckId;
  var _period = StatsPeriod.month;

  @override
  void didUpdateWidget(StatsScreen old) {
    super.didUpdateWidget(old);
    if (widget.deckId != old.deckId) _deckId = widget.deckId;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collection = ref.watch(activeCollectionProvider(l10n)).value;
    final decks = collection == null
        ? null
        : ref.watch(decksProvider(collection)).value;
    final tree = decks == null
        ? const <(Deck, int)>[]
        : treeOrder(decks, (d) => d.id, (d) => d.parentId, (d) => d.name);
    // A deck that went away shows the whole collection.
    final deckId = tree.any((e) => e.$1.id == _deckId) ? _deckId : null;
    final statsLoad = collection == null
        ? null
        : ref.watch(statsProvider((collection, deckId)));
    final stats = statsLoad?.value;
    final failed = statsLoad != null && statsLoad.hasError && stats == null;
    return Screen(
      title: l10n.statsTitle,
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              // Wider at a large text size, up to the whole window.
              constraints: BoxConstraints(
                maxWidth: MediaQuery.textScalerOf(context).scale(1280),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.sm,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      MenuChip<DeckId?>(
                        semanticLabel: l10n.statsDeck,
                        choices: [
                          Choice(null, l10n.browseAllDecks),
                          for (final (deck, depth) in tree)
                            Choice(
                              deck.id,
                              '${'    ' * depth}${deck.name}',
                              shortLabel: deck.name,
                            ),
                        ],
                        selected: deckId,
                        onSelected: (id) => setState(() => _deckId = id),
                      ),
                      SegmentedChoice(
                        choices: [
                          Choice(StatsPeriod.month, l10n.statsPeriodMonth),
                          Choice(StatsPeriod.quarter, l10n.statsPeriodQuarter),
                          Choice(StatsPeriod.year, l10n.statsPeriodYear),
                          Choice(StatsPeriod.all, l10n.statsPeriodAll),
                        ],
                        selected: _period,
                        onSelected: (p) => setState(() => _period = p),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.md),
                  AnimatedSwitcher(
                    duration: Motion.enabled(context)
                        ? Motion.standard
                        : Duration.zero,
                    child: failed
                        ? LoadError(
                            onRetry: () => ref.invalidate(
                              statsProvider((collection!, deckId)),
                            ),
                          )
                        : stats == null
                        ? const _Loading()
                        : _Body(stats: stats, period: _period),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Content widths at which the dashboard spreads out.
const _tilesInRow = 760.0;
// Side by side, the cards panel (two fifths) still fits its donut beside
// its legend.
const _chartsSideBySide = 1120.0;

/// Lays [tiles] out four in a row when there is room, else two by two.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final perRow =
          constraints.maxWidth >=
              MediaQuery.textScalerOf(context).scale(_tilesInRow)
          ? 4
          : 2;
      final rows = [
        for (var i = 0; i < tiles.length; i += perRow)
          tiles.sublist(i, math.min(i + perRow, tiles.length)),
      ];
      return Column(
        spacing: Spacing.sm,
        children: [
          for (final row in rows)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Spacing.sm,
                children: [for (final t in row) Expanded(child: t)],
              ),
            ),
        ],
      );
    },
  );
}

/// Placeholders in the dashboard's shape while the statistics load.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Skeleton(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Spacing.md,
      children: [
        _TileGrid(
          tiles: [
            for (var i = 0; i < 4; i++)
              const Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Spacing.sm,
                  children: [
                    SkeletonBar(width: 0.5, height: 12),
                    SkeletonBar(width: 0.3, height: 24),
                    SkeletonBar(width: 0.7, height: 12),
                  ],
                ),
              ),
          ],
        ),
        const Panel(
          child: SizedBox(
            height: 240,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Spacing.md,
              children: [
                SkeletonBar(width: 0.2, height: 18),
                Expanded(child: SkeletonBar(height: double.infinity)),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.stats, required this.period});

  final Stats stats;
  final StatsPeriod period;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final from = period.days == null
        ? null
        : DateTime.utc(
            stats.today.year,
            stats.today.month,
            stats.today.day - period.days! + 1,
          );
    final inPeriod = stats.since(from).toList();
    final todays = stats.todays;
    final rate = retention(inPeriod);
    final measured = inPeriod.fold(0, (n, d) => n + d.ofReviewCards);
    final range = switch (period) {
      StatsPeriod.month => l10n.statsRangeMonth,
      StatsPeriod.quarter => l10n.statsRangeQuarter,
      StatsPeriod.year => l10n.statsRangeYear,
      StatsPeriod.all => l10n.statsRangeAll,
    };
    final bucket = _Bucket.of(period, inPeriod);

    final reviews = _Section(
      title: l10n.statsActivity,
      range: range,
      trailing: switch (bucket) {
        _Bucket.day => l10n.statsActivityPerDay,
        _Bucket.week => l10n.statsActivityPerWeek,
        _Bucket.month => l10n.statsActivityPerMonth,
      },
      child: _Activity(
        days: inPeriod,
        from: from ?? inPeriod.firstOrNull?.date ?? stats.today,
        today: stats.today,
        bucket: bucket,
      ),
    );
    final cards = _Section(
      title: l10n.statsCards,
      trailing: l10n.statsCardsTotal(stats.cards.total),
      child: _CardDonut(cards: stats.cards),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TileGrid(
          tiles: [
            _Tile(
              label: l10n.statsReviewedToday,
              value: '${todays?.reviews ?? 0}',
              detail: l10n.statsTimeSpent(
                studyDuration(l10n, todays?.time ?? Duration.zero),
              ),
            ),
            _Tile(
              label: l10n.statsDueToday,
              value: '${stats.cards.due}',
              detail: l10n.statsDueBody,
            ),
            _Tile(
              label: l10n.statsRetention,
              range: range,
              value: rate == null ? '–' : '${(rate * 100).round()}%',
              detail: rate == null
                  ? l10n.statsRetentionNone
                  : l10n.statsRetentionBody(measured),
            ),
            _Tile(
              label: l10n.statsStreak,
              value: l10n.statsDays(stats.currentStreak),
              detail: l10n.statsLongest(l10n.statsDays(stats.longestStreak)),
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        LayoutBuilder(
          builder: (context, constraints) =>
              // Stacked at a large text size, so each chart has the width.
              constraints.maxWidth >=
                  MediaQuery.textScalerOf(context).scale(_chartsSideBySide)
              ? SizedBox(
                  // Grows with the text size, which the legends and labels need.
                  height: MediaQuery.textScalerOf(context).scale(340),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Spacing.md,
                    children: [
                      Expanded(flex: 3, child: reviews),
                      Expanded(flex: 2, child: cards),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Spacing.md,
                  children: [
                    // Narrow: the header and legend wrap at a large text size, so the
                    // whole box grows with it.
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(320),
                      child: reviews,
                    ),
                    cards,
                  ],
                ),
        ),
        const SizedBox(height: Spacing.md),
        _Section(
          title: l10n.statsCalendar,
          child: _Calendar(days: stats.days, today: stats.today),
        ),
      ],
    );
  }
}

/// [d] as time spent studying, such as "12 min" or "< 1 min".
String studyDuration(AppLocalizations l10n, Duration d) =>
    d > Duration.zero && d.inMinutes < 1
    ? l10n.statsUnderMinute
    : d.inMinutes < 60
    ? l10n.durationMinutes(d.inMinutes)
    : l10n.durationHours((d.inMinutes / 60).round());

/// Marks a figure that follows the selected period, in the accent the
/// period choice is in, so it reads apart from the collection's current
/// figures.
class _RangeTag extends StatelessWidget {
  const _RangeTag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.accent;
    return Tooltip(
      message: AppLocalizations.of(context).statsRangeHint,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.xs + 2),
        decoration: BoxDecoration(
          color: accent.soft,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(MemukiIcons.calendar, size: 12, color: accent.onSoft),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.caption.copyWith(color: accent.onSoft),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A figure with what it counts above and a detail below.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.value,
    required this.detail,
    this.range,
  });

  final String label;
  final String value;
  final String detail;

  /// The period the figure follows, if it follows one.
  final String? range;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Spacing.xs,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                label,
                style: context.type.label.copyWith(color: colors.textMuted),
              ),
              if (range case final range?) _RangeTag(range),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          Text(value, style: context.type.title.copyWith(color: colors.text)),
          const SizedBox(height: 2),
          Text(
            detail,
            style: context.type.caption.copyWith(color: colors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// A panel with a heading, a period tag when it follows the period, and a
/// note at the end. In a bounded height, [child] takes the rest of it.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.trailing,
    this.range,
  });

  final String title;
  final String? trailing;
  final String? range;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final header = Row(
      spacing: Spacing.sm,
      children: [
        Expanded(
          child: Wrap(
            spacing: Spacing.sm,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(title, style: context.type.heading),
              if (range case final range?) _RangeTag(range),
            ],
          ),
        ),
        if (trailing case final trailing?)
          Text(
            trailing,
            style: context.type.caption.copyWith(
              color: context.colors.textMuted,
            ),
          ),
      ],
    );
    return Panel(
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            const SizedBox(height: Spacing.md),
            if (constraints.hasBoundedHeight) Expanded(child: child) else child,
          ],
        ),
      ),
    );
  }
}

/// The cards in each state as a donut, with a legend of counts and shares.
/// Hovering a slice or its legend row names it in the middle.
class _CardDonut extends StatefulWidget {
  const _CardDonut({required this.cards});

  final CardCounts cards;

  @override
  State<_CardDonut> createState() => _CardDonutState();
}

class _CardDonutState extends State<_CardDonut> {
  int? _hovered;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final cards = widget.cards;
    final total = cards.total;
    final parts = [
      (CardFilter.newCards, cards.newCards),
      (CardFilter.learning, cards.learning),
      (CardFilter.review, cards.review),
      (CardFilter.burned, cards.burned),
      (CardFilter.suspended, cards.suspended),
    ];
    String share(int n) => l10n.statsShare(
      total == 0 ? '0' : (n / total * 100).toStringAsFixed(n == total ? 0 : 1),
    );
    final shown = [
      for (final (i, (_, n)) in parts.indexed)
        if (n > 0) i,
    ];
    final hovered = _hovered;
    final animate = Motion.enabled(context);

    final donut = SizedBox.square(
      dimension: 168,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            duration: animate ? Motion.standard : Duration.zero,
            curve: Motion.settle,
            PieChartData(
              sectionsSpace: total == 0 || shown.length == 1 ? 0 : 2,
              centerSpaceRadius: 56,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  final i = response?.touchedSection?.touchedSectionIndex;
                  final next =
                      event.isInterestedForInteractions && i != null && i >= 0
                      ? shown[i]
                      : null;
                  if (next != _hovered) setState(() => _hovered = next);
                },
              ),
              sections: total == 0
                  ? [
                      PieChartSectionData(
                        value: 1,
                        color: colors.surfaceSunken,
                        radius: 22,
                        showTitle: false,
                      ),
                    ]
                  : [
                      for (final i in shown)
                        PieChartSectionData(
                          value: parts[i].$2.toDouble(),
                          color: cardStateColor(colors, parts[i].$1),
                          radius: hovered == i ? 26 : 22,
                          showTitle: false,
                        ),
                    ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                hovered == null ? '$total' : '${parts[hovered].$2}',
                style: context.type.title.copyWith(color: colors.text),
              ),
              Text(
                hovered == null
                    ? (total == 0
                          ? l10n.statsCardsEmpty
                          : l10n
                                .statsCardsTotal(total)
                                .replaceFirst('$total ', ''))
                    : '${cardStateLabel(l10n, parts[hovered].$1)} · '
                          '${share(parts[hovered].$2)}',
                textAlign: TextAlign.center,
                style: context.type.caption.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ],
      ),
    );

    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (state, n)) in parts.indexed)
          MouseRegion(
            onEnter: (_) => setState(() => _hovered = n > 0 ? i : null),
            onExit: (_) => setState(() => _hovered = null),
            child: AnimatedContainer(
              duration: Motion.quick,
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.sm,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: hovered == i ? colors.surfaceSunken : null,
                borderRadius: BorderRadius.circular(Radii.xs),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: cardStateColor(colors, state),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Text(
                      cardStateLabel(l10n, state),
                      style: context.type.body.copyWith(color: colors.text),
                    ),
                  ),
                  Text(
                    '$n',
                    style: context.type.label.copyWith(color: colors.text),
                  ),
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(56),
                    child: Text(
                      share(n),
                      textAlign: TextAlign.end,
                      style: context.type.caption.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(400)
          ? Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                donut,
                const SizedBox(width: Spacing.lg),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.textScalerOf(context).scale(280),
                    ),
                    child: legend,
                  ),
                ),
              ],
            )
          : Column(spacing: Spacing.md, children: [donut, legend]),
    );
  }
}

/// How many days one bar of the activity chart covers.
enum _Bucket {
  day,
  week,
  month;

  /// Days up to three months, weeks up to a year, months beyond.
  static _Bucket of(StatsPeriod period, List<ReviewDay> days) {
    switch (period) {
      case StatsPeriod.month || StatsPeriod.quarter:
        return day;
      case StatsPeriod.year:
        return week;
      case StatsPeriod.all:
        final span = days.isEmpty
            ? 0
            : days.last.date.difference(days.first.date).inDays;
        return span <= 90
            ? day
            : span <= 365
            ? week
            : month;
    }
  }

  /// The first day of the bar holding [date].
  DateTime startOf(DateTime date) => switch (this) {
    day => date,
    week => DateTime.utc(date.year, date.month, date.day - date.weekday + 1),
    month => DateTime.utc(date.year, date.month),
  };

  DateTime next(DateTime start) => switch (this) {
    day => DateTime.utc(start.year, start.month, start.day + 1),
    week => DateTime.utc(start.year, start.month, start.day + 7),
    month => DateTime.utc(start.year, start.month + 1),
  };
}

/// A round step for an axis of [max], so it gets about four lines.
double _niceStep(int max) {
  if (max <= 4) return 1;
  final raw = max / 4;
  final magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  for (final f in [1, 2, 2.5, 5, 10]) {
    if (f * magnitude >= raw) return f * magnitude;
  }
  return 10 * magnitude;
}

/// Reviews per bar from [from] to [today], stacked by grade from Again at
/// the bottom to Easy at the top, with a legend and a tooltip per bar.
class _Activity extends StatelessWidget {
  const _Activity({
    required this.days,
    required this.from,
    required this.today,
    required this.bucket,
  });

  final List<ReviewDay> days;
  final DateTime from;
  final DateTime today;
  final _Bucket bucket;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final materialL10n = MaterialLocalizations.of(context);
    final grades = [
      (Grade.again, l10n.gradeAgain, colors.again.base),
      (Grade.hard, l10n.gradeHard, colors.hard.base),
      (Grade.good, l10n.gradeGood, colors.good.base),
      (Grade.easy, l10n.gradeEasy, colors.easy.base),
    ];
    if (days.isEmpty) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 160),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: Spacing.sm,
            children: [
              Icon(MemukiIcons.stats, size: 28, color: colors.textFaint),
              Text(
                l10n.statsActivityEmpty,
                style: context.type.body.copyWith(color: colors.textMuted),
              ),
            ],
          ),
        ),
      );
    }

    final starts = <DateTime>[];
    for (var s = bucket.startOf(from); !s.isAfter(today); s = bucket.next(s)) {
      starts.add(s);
    }
    final index = {for (final (i, s) in starts.indexed) s: i};
    final totals = List.generate(starts.length, (_) => <Grade, int>{});
    for (final day in days) {
      final i = index[bucket.startOf(day.date)];
      if (i == null) continue;
      day.grades.forEach((g, n) => totals[i][g] = (totals[i][g] ?? 0) + n);
    }
    final max = totals.fold(
      0,
      (m, t) => math.max(m, t.values.fold(0, (a, b) => a + b)),
    );
    final step = _niceStep(max);
    final top = math.max(step, (max / step).ceil() * step);
    String label(DateTime s) => bucket == _Bucket.month
        ? DateFormat.yMMM(Localizations.localeOf(context).toString()).format(s)
        : materialL10n.formatShortMonthDay(s);
    final axis = context.type.caption.copyWith(color: colors.textMuted);
    final animate = Motion.enabled(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Spacing.md,
          runSpacing: 4,
          children: [
            for (final (_, name, color) in grades)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Spacing.xs,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Text(name, style: axis),
                ],
              ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Bars fill about two thirds of their slot, from 3 to 18 px.
              final slot = (constraints.maxWidth - 40) / starts.length;
              final width = (slot * 0.66).clamp(3.0, 18.0);
              // Room for about one date label per 72 px.
              final every = math.max(
                1,
                (starts.length / math.max(1, constraints.maxWidth ~/ 72))
                    .ceil(),
              );
              return BarChart(
                duration: animate ? Motion.standard : Duration.zero,
                curve: Motion.settle,
                BarChartData(
                  maxY: top,
                  alignment: starts.length < 8
                      ? BarChartAlignment.spaceAround
                      : BarChartAlignment.spaceBetween,
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      bottom: BorderSide(color: colors.border, width: 1),
                    ),
                  ),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: step,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: colors.border.withValues(alpha: 0.6),
                      strokeWidth: 1,
                      dashArray: const [3, 4],
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: MediaQuery.textScalerOf(context)
                            .scale(36),
                        interval: step,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(value.toInt().toString(), style: axis),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: MediaQuery.textScalerOf(context)
                            .scale(28),
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          // Every few bars counting back from the last, so
                          // the latest always has its date.
                          if ((starts.length - 1 - i) % every != 0) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            meta: meta,
                            space: 6,
                            child: Text(
                              label(starts[i]),
                              maxLines: 1,
                              softWrap: false,
                              style: axis,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => colors.surfaceRaised,
                      tooltipBorder: BorderSide(color: colors.border),
                      tooltipBorderRadius: BorderRadius.circular(Radii.sm),
                      tooltipPadding: const EdgeInsets.symmetric(
                        horizontal: Spacing.sm + 2,
                        vertical: Spacing.sm,
                      ),
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      maxContentWidth: 200,
                      getTooltipItem: (group, _, _, _) {
                        final t = totals[group.x];
                        final sum = t.values.fold(0, (a, b) => a + b);
                        return BarTooltipItem(
                          '${label(starts[group.x])} · $sum',
                          context.type.label.copyWith(color: colors.text),
                          textAlign: TextAlign.start,
                          children: [
                            for (final (g, name, _) in grades.reversed)
                              TextSpan(
                                text: '\n$name  ${t[g] ?? 0}',
                                style: context.type.caption.copyWith(
                                  color: colors.textMuted,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (final (i, t) in totals.indexed)
                      BarChartGroupData(
                        x: i,
                        barRods: [_rod(t, grades, width, colors)],
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// A bar of stacked grades, a surface gap between them, rounded at the
  /// top.
  static BarChartRodData _rod(
    Map<Grade, int> t,
    List<(Grade, String, Color)> grades,
    double width,
    MemukiColors colors,
  ) {
    var y = 0.0;
    final items = <BarChartRodStackItem>[];
    for (final (g, _, color) in grades) {
      final n = (t[g] ?? 0).toDouble();
      if (n == 0) continue;
      items.add(
        BarChartRodStackItem(
          y,
          y + n,
          color,
          borderSide: BorderSide(color: colors.surface, width: 1),
        ),
      );
      y += n;
    }
    return BarChartRodData(
      toY: y,
      width: width,
      color: Colors.transparent,
      rodStackItems: items,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(math.min(4, width / 2)),
      ),
    );
  }
}

/// The past year as weeks of days from Monday, each shaded by how many
/// reviews it had in one hue from faint to full, with month and weekday
/// labels and a tooltip per day. Cells grow to fill a wide panel.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.days, required this.today});

  final List<ReviewDay> days;
  final DateTime today;

  static const _maxWeeks = 53;

  /// The accent's strength for each step; the first stays visible on dark
  /// surfaces.
  static const _alphas = [0.35, 0.55, 0.78, 1.0];
  static const _gap = 3.0;
  static const _labelWidth = 32.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final materialL10n = MaterialLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final byDate = {for (final d in days) d.date: d};
    Color step(int s) => s == 0
        ? colors.surfaceSunken
        : Color.alphaBlend(
            colors.accent.base.withValues(alpha: _alphas[s - 1]),
            colors.surfaceSunken,
          );
    final label = context.type.caption.copyWith(color: colors.textMuted);
    // The label room grows with the text size.
    final scaler = MediaQuery.textScalerOf(context);
    final labelWidth = scaler.scale(_labelWidth);
    final monthsHeight = scaler.scale(18);

    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth - labelWidth;
        // As many recent weeks as fit cells of at least 10 px, up to a year.
        final weeks = math.min(
          _maxWeeks,
          ((room + _gap) / (10 + _gap)).floor(),
        );
        final cell = (room / weeks - _gap).clamp(10.0, 18.0);
        final first = DateTime.utc(
          today.year,
          today.month,
          today.day - today.weekday + 1 - (weeks - 1) * 7,
        );
        final max = byDate.values
            .where((d) => !d.date.isBefore(first))
            .fold(0, (m, d) => math.max(m, d.reviews));
        // Four steps, by the share of the busiest day shown.
        int stepOf(int n) =>
            n == 0 || max == 0 ? 0 : (n / max * 4).ceil().clamp(1, 4);

        Widget box(int s) => Container(
          width: cell,
          height: cell,
          decoration: BoxDecoration(
            color: step(s),
            borderRadius: BorderRadius.circular(math.min(3, cell / 4)),
          ),
        );

        DateTime dateOf(int week, int weekday) => DateTime.utc(
          first.year,
          first.month,
          first.day + week * 7 + weekday,
        );

        // A month's name over the first week that starts in it, unless the
        // last name is too close.
        final months = <int, String>{};
        var lastAt = -10;
        for (var w = 0; w < weeks; w++) {
          final start = dateOf(w, 0);
          final previous = dateOf(w - 1, 0);
          if (w == 0 || start.month != previous.month) {
            if (w - lastAt >= 3) {
              months[w] = DateFormat.MMM(locale).format(start);
              lastAt = w;
            }
          }
        }

        final grid = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: monthsHeight,
              width: weeks * (cell + _gap),
              child: Stack(
                children: [
                  for (final MapEntry(key: w, value: name) in months.entries)
                    Positioned(
                      left: w * (cell + _gap),
                      child: Text(name, style: label),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: _gap,
              children: [
                for (var w = 0; w < weeks; w++)
                  Column(
                    spacing: _gap,
                    children: [
                      for (var d = 0; d < 7; d++)
                        if (dateOf(w, d) case final date
                            when !date.isAfter(today))
                          Tooltip(
                            message: [
                              l10n.statsCalendarCell(
                                byDate[date]?.reviews ?? 0,
                                materialL10n.formatFullDate(date),
                              ),
                              if (byDate[date] case final day?
                                  when day.time > Duration.zero)
                                l10n.statsTimeSpent(
                                  studyDuration(l10n, day.time),
                                ),
                            ].join('\n'),
                            child: box(stepOf(byDate[date]?.reviews ?? 0)),
                          ),
                    ],
                  ),
              ],
            ),
          ],
        );

        // Monday, Wednesday, and Friday, named from a week in the grid.
        final weekdays = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: monthsHeight + 4),
            for (var d = 0; d < 7; d++)
              SizedBox(
                height: cell + _gap,
                child: d.isEven && d < 6
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          DateFormat.E(locale).format(dateOf(0, d)),
                          // Taller than a row at a large text size; the
                          // rows either side have no label.
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          style: label.copyWith(fontSize: 11),
                        ),
                      )
                    : null,
              ),
          ],
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: labelWidth, child: weekdays),
                Expanded(child: grid),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: _gap,
              children: [
                Text(l10n.statsCalendarLess, style: label),
                const SizedBox(width: Spacing.xs),
                for (var s = 0; s <= 4; s++)
                  Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: step(s),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                const SizedBox(width: Spacing.xs),
                Text(l10n.statsCalendarMore, style: label),
              ],
            ),
          ],
        );
      },
    );
  }
}
