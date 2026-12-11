import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import '../../domain/card_generation.dart';
import '../../domain/collection.dart';
import '../../domain/content/card_renderer.dart';
import '../../domain/content/content_node.dart';
import '../../domain/content/content_parser.dart';
import '../../domain/ids.dart';
import '../../domain/note_type.dart';
import '../../domain/preset.dart';
import '../../domain/review.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../scheduler/study_day.dart';
import '../../scheduler/study_queue.dart';
import '../../services/providers.dart';
import '../../services/study_queue_service.dart';
import '../../storage/device_preferences.dart';
import '../../storage/providers.dart';
import '../components/buttons.dart';
import '../components/empty_state.dart';
import '../components/icons.dart';
import '../components/indicators.dart';
import '../components/menu.dart';
import '../components/notice.dart';
import '../components/screen.dart';
import '../content/card_view.dart';
import '../content/media.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../settings/review_shortcuts.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';

final _log = Logger('memuki.study');

/// The decks reviews were last started from on this device, with when, as
/// `deckId@utcMillis` entries, newest last.
const studyStartsKey = 'study.starts';

/// How many starts [studyStartsKey] keeps.
const _keptStarts = 30;

/// The starts saved under [studyStartsKey], oldest first.
List<({DeckId deck, DateTime at})> readStudyStarts(DevicePreferences prefs) => [
  for (final entry
      in (prefs.getString(studyStartsKey) ?? '')
          .split(',')
          .where((e) => e.isNotEmpty))
    if (entry.split('@') case [final deck, final millis])
      if (int.tryParse(millis) case final ms?)
        (
          deck: DeckId.parse(deck),
          at: DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
        ),
];

/// [interval] in the largest unit that fits it, such as "10 min", "3 days",
/// or "1.5 yr".
String formatInterval(AppLocalizations l10n, Duration interval) {
  final minutes = (interval.inSeconds / 60).round();
  if (minutes < 60) return l10n.durationMinutes(minutes < 1 ? 1 : minutes);
  final hours = (minutes / 60).round();
  if (hours < 24) return l10n.durationHours(hours);
  final days = (hours / 24).round();
  if (days < 30) return l10n.durationDays(days);
  final months = (days / 30).round();
  if (months < 12) return l10n.durationMonths(months);
  return l10n.durationYears((days / 365).toStringAsFixed(1));
}

/// How long until [due], counted in study days when [due] falls at the start
/// of a study day, so a 2-day interval reads "2 days" even late in the
/// evening. Otherwise, as for steps under a day, the time left.
String formatDue(
  AppLocalizations l10n,
  DateTime due,
  DateTime now,
  StudyDay? day,
) {
  if (day != null && day.startOf(due) == due) {
    final days = due.difference(day.startOf(now)).inDays;
    if (days > 0) return formatInterval(l10n, Duration(days: days));
  }
  return formatInterval(l10n, due.difference(now));
}

/// A card being studied: how it renders, and when each grade would make it
/// due next.
typedef _Shown = ({
  StudyCardId id,
  CollectionId collection,
  RenderedCard card,
  Map<Grade, DateTime?> due,

  /// Whether its preset plays each side's audio as it is shown.
  bool autoplay,
});

/// Studies a deck and the decks below it, one card at a time: the front,
/// then the back once revealed, then a grade.
///
/// The study queue picks each card. Undo takes back this session's grades,
/// latest first, and shows that card again. Space or Enter reveals, then
/// grades Good; 1 to 4 grade; Z undoes; R plays the side's audio again.
/// Each side's audio plays as it is shown, unless the card's preset turns
/// that off.
///
/// When [burned], the session goes through the deck's burned cards instead,
/// those reviewed longest ago first, each once. Passing one keeps it
/// burned; Again returns it to relearning, and so to the normal queue.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key, required this.deckId, this.burned = false});

  final DeckId deckId;
  final bool burned;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final _sessionStart = DateTime.now().toUtc();

  /// The cards graded this session, latest last, for undo.
  final _graded = <StudyCardId>[];

  /// Since the card was shown, for the review's response time.
  final _shownFor = Stopwatch();

  String? _deckName;
  bool _loaded = false;

  /// Loading or grading failed; shown in place of the card.
  bool _failed = false;

  /// What is left today; null in a session of burned cards.
  StudyQueue? _queue;

  /// What the queue is built from, kept up to date after each answer and
  /// read again after anything else.
  QueueSource? _source;

  /// The studied deck, its cards' note types, and their decks' presets,
  /// read again after anything but an answer.
  Deck? _deck;
  final _noteTypes = <NoteTypeId, Future<NoteType?>>{};
  final _presets = <DeckId, Future<Preset>>{};

  /// The card likely to come next, rendered while the current one is
  /// studied, and when.
  ({StudyCardId id, DateTime at, Future<_Shown?> shown})? _ahead;

  /// How long [_ahead] stays usable: its grade previews are as of [at].
  static const _aheadFor = Duration(minutes: 1);

  /// The deck's burned cards not yet graded this session.
  List<StudyCardId> _burned = const [];
  _Shown? _shown;
  bool _revealed = false;
  bool _busy = true;

  /// Reloads when the next learning card falls due, once done.
  Timer? _wake;

  /// Holds the keys, taken back after each step: a button pressed with the
  /// pointer can keep focus and then go away.
  final _focus = FocusNode();

  /// The typed answer, for a card that asks for one.
  final _typed = TextEditingController();
  final _typedFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _rememberStart();
    _load();
  }

  /// Saves which deck this review was started from, for Home's sessions.
  void _rememberStart() {
    final prefs = ref.read(devicePreferencesProvider);
    final entries = [
      ...(prefs.getString(studyStartsKey) ?? '')
          .split(',')
          .where((e) => e.isNotEmpty),
      '${widget.deckId.value}@${_sessionStart.millisecondsSinceEpoch}',
    ];
    unawaited(
      prefs.setString(
        studyStartsKey,
        entries.skip(math.max(0, entries.length - _keptStarts)).join(','),
      ),
    );
  }

  @override
  void deactivate() {
    // After the frame: providers can't change while the tree is built.
    unawaited(Future(_playback.stop));
    super.deactivate();
  }

  @override
  void dispose() {
    _wake?.cancel();
    _focus.dispose();
    _typed.dispose();
    _typedFocus.dispose();
    super.dispose();
  }

  /// Runs [step], showing an error in place of the card when it fails.
  Future<void> _guard(Future<void> Function() step) async {
    try {
      await step();
    } on Object catch (error, stack) {
      _log.severe('Review step failed', error, stack);
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Shows [card], or else the next card of the queue.
  Future<void> _load({StudyCardId? card}) => _guard(() => _show(card: card));

  Future<void> _show({StudyCardId? card, bool reload = true}) async {
    _wake?.cancel();
    final ahead = _ahead;
    _ahead = null;
    if (reload) {
      _source = null;
      _deck = null;
      _noteTypes.clear();
      _presets.clear();
    }
    final deck = _deck ??= await ref
        .read(collectionRepositoryProvider)
        .deck(widget.deckId);
    final service = ref.read(studyQueueServiceProvider);
    final StudyQueue? queue;
    if (widget.burned) {
      queue = null;
    } else {
      if (deck == null) throw StateError('Deck ${widget.deckId} is gone');
      final source = _source ??= await service.load(deck.collectionId);
      queue = source.queueOf(
        widget.deckId,
        now: DateTime.now().toUtc(),
        sessionStart: _sessionStart,
      );
    }
    final graded = _graded.toSet();
    // An answer can only take a burned card out of those not yet graded.
    final burned = [
      for (final id in reload ? await service.burned(widget.deckId) : _burned)
        if (!graded.contains(id)) id,
    ];
    final id = card ?? (widget.burned ? burned.firstOrNull : queue!.next);
    final shown = id == null
        ? null
        : ahead != null &&
              ahead.id == id &&
              DateTime.now().difference(ahead.at) < _aheadFor
        ? await ahead.shown
        : await _render(id);
    if (!mounted) return;
    _typed.clear();
    setState(() {
      _deckName = deck?.name;
      _loaded = true;
      _failed = false;
      _queue = queue;
      _burned = burned;
      _shown = shown;
      _revealed = false;
      _busy = false;
    });
    _shownFor
      ..reset()
      ..start();
    (shown != null && _asksToType(shown.card) ? _typedFocus : _focus)
        .requestFocus();
    if (shown != null && shown.autoplay) {
      _play();
    } else {
      unawaited(_playback.stop());
    }
    final due = queue?.nextDue;
    if (shown == null && due != null) {
      _wake = Timer(due.difference(DateTime.now().toUtc()), _load);
    }
    if (shown != null) _renderAhead(shown.id);
  }

  /// Renders the card that would come next if [current] left the queue,
  /// so it is ready once [current] is answered. Answering can still pick
  /// another card, which is then rendered as usual.
  void _renderAhead(StudyCardId current) {
    final id = widget.burned
        ? _burned.where((id) => id != current).firstOrNull
        : _source
              ?.queueOf(
                widget.deckId,
                now: DateTime.now().toUtc(),
                skip: {current},
                sessionStart: _sessionStart,
              )
              .next;
    if (id == null) return;
    // A failure here shows only if the card is then awaited.
    _ahead = (id: id, at: DateTime.now(), shown: _render(id)..ignore());
  }

  /// Whether [card] has a box to type the answer in on its front.
  static bool _asksToType(RenderedCard card) {
    bool find(List<ContentNode> nodes) => nodes.any(
      (node) =>
          node is MarkNode &&
          (node.key == 'type' || find(node.content ?? const [])),
    );
    return find(card.front);
  }

  Future<_Shown?> _render(StudyCardId id) async {
    final card = await ref.read(studyCardRepositoryProvider).card(id);
    if (card == null) return null;
    final note = await ref.read(noteRepositoryProvider).note(card.noteId);
    if (note == null) return null;
    final type = await _noteTypes.putIfAbsent(
      note.noteTypeId,
      () => ref.read(noteTypeRepositoryProvider).noteType(note.noteTypeId),
    );
    final template = type?.templates
        .where((t) => t.id == card.templateId)
        .firstOrNull;
    if (type == null || template == null) return null;
    final preset = await _presets.putIfAbsent(
      card.deckId,
      () => ref.read(presetRepositoryProvider).effectivePreset(card.deckId),
    );
    return (
      id: id,
      collection: note.collectionId,
      autoplay: preset.version.autoplayAudio,
      card: renderCard(
        parseContent(template.source).nodes,
        fieldsByName(type, note.fields),
        cloze: card.cloze,
      ),
      due: await ref.read(reviewServiceProvider).preview(id),
    );
  }

  void _reveal() {
    final shown = _shown;
    if (shown == null || _busy) return;
    setState(() => _revealed = true);
    _focus.requestFocus();
    if (shown.autoplay) _play(frontToo: false);
  }

  late final _playback = ref.read(audioPlaybackProvider.notifier);

  /// Plays the audio of the side shown: the back once revealed, or the
  /// front when the back has none and [frontToo].
  void _play({bool frontToo = true}) {
    final shown = _shown;
    if (shown == null) return;
    final back = _revealed ? audioNames(shown.card.back) : const <String>[];
    unawaited(
      _playback.play(
        shown.collection,
        back.isNotEmpty || (_revealed && !frontToo)
            ? back
            : audioNames(shown.card.front),
      ),
    );
  }

  Future<void> _grade(Grade grade) async {
    final shown = _shown;
    if (shown == null || !_revealed || _busy) return;
    setState(() => _busy = true);
    _shownFor.stop();
    await _guard(() async {
      final state = await ref
          .read(reviewServiceProvider)
          .review(shown.id, grade, responseTime: _shownFor.elapsed);
      _source?.answered(state, DateTime.now().toUtc());
      _graded.add(shown.id);
      await _show(reload: false);
    });
  }

  /// Takes the card shown out of study with [act], moves on, and offers to
  /// put it back with [revert], showing it again.
  Future<void> _setAside(
    String done,
    Future<void> Function(StudyCardId id) act,
    Future<void> Function(StudyCardId id) revert,
  ) async {
    final shown = _shown;
    if (shown == null || _busy) return;
    setState(() => _busy = true);
    await _guard(() async {
      await act(shown.id);
      await _show();
    });
    if (!mounted) return;
    showNotice(
      context,
      done,
      onUndo: () => _guard(() async {
        await revert(shown.id);
        await _show(card: shown.id);
      }),
    );
  }

  Future<void> _suspend() {
    final repo = ref.read(studyCardRepositoryProvider);
    return _setAside(
      AppLocalizations.of(context).browseSuspendedCards(1),
      (id) => repo.setSuspended([id], true),
      (id) => repo.setSuspended([id], false),
    );
  }

  /// Buries until the next study day starts, as the collection counts days.
  Future<void> _bury() {
    final repo = ref.read(studyCardRepositoryProvider);
    return _setAside(AppLocalizations.of(context).browseBuriedCards(1), (
      id,
    ) async {
      final collection = await ref
          .read(collectionRepositoryProvider)
          .collection(_shown!.collection);
      final now = DateTime.now();
      final until = StudyDay(
        utcOffset: now.timeZoneOffset,
        start: collection?.dayStart ?? StudyDay.defaultStart,
      ).startAfter(now.toUtc(), 1);
      await repo.setBuriedUntil([id], until);
    }, (id) => repo.setBuriedUntil([id], null));
  }

  Future<void> _burn() {
    final reviews = ref.read(reviewServiceProvider);
    return _setAside(
      AppLocalizations.of(context).browseBurnedCards(1),
      (id) => reviews.burnAll([id]),
      reviews.undo,
    );
  }

  /// Opens the card's note over the review, then shows the card as edited.
  Future<void> _edit() async {
    final shown = _shown;
    if (shown == null || _busy) return;
    final card = await ref.read(studyCardRepositoryProvider).card(shown.id);
    if (card == null || !mounted) return;
    _shownFor.stop();
    await editNoteInDialog(context, card.noteId);
    if (!mounted) return;
    final revealed = _revealed;
    await _load(card: shown.id);
    if (mounted && revealed) setState(() => _revealed = true);
  }

  Future<void> _undo() async {
    if (_graded.isEmpty || _busy) return;
    setState(() => _busy = true);
    await _guard(() async {
      final id = _graded.last;
      await ref.read(reviewServiceProvider).undo(id);
      _graded.removeLast();
      await _show(card: id);
    });
  }

  /// Space and Enter reveal, then grade Good.
  /// The first key of reveal, the grades, and undo, such as "Space to
  /// reveal · 1/2/3/4 to grade · Z to undo". Actions with no key are left out.
  static String _keysHint(AppLocalizations l10n, ReviewShortcuts shortcuts) {
    String? first(ReviewAction a) =>
        shortcuts.keys[a]!.map(chordLabel).firstOrNull;
    final grades = [
      ReviewAction.again,
      ReviewAction.hard,
      ReviewAction.good,
      ReviewAction.easy,
    ].map(first).nonNulls;
    return [
      if (first(ReviewAction.primary) case final key?) l10n.studyKeyReveal(key),
      if (grades.isNotEmpty) l10n.studyKeyGrade(grades.join('/')),
      if (first(ReviewAction.undo) case final key?) l10n.studyKeyUndo(key),
    ].join(' · ');
  }

  void _primary() => _revealed ? _grade(Grade.good) : _reveal();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final queue = _queue;
    final shown = _shown;
    final deckName = _deckName ?? '';
    final shortcuts = ref.watch(reviewShortcutsProvider);
    String? key(ReviewAction action) => showShortcutKeys
        ? shortcuts.keys[action]?.map(chordLabel).firstOrNull
        : null;
    return Screen(
      title: widget.burned ? l10n.studyBurnedTitle(deckName) : deckName,
      body: CallbackShortcuts(
        bindings: shortcuts.bindings(
          (action) => switch (action) {
            ReviewAction.primary => _primary(),
            ReviewAction.again => _grade(Grade.again),
            ReviewAction.hard => _grade(Grade.hard),
            ReviewAction.good => _grade(Grade.good),
            ReviewAction.easy => _grade(Grade.easy),
            ReviewAction.undo => _undo(),
            ReviewAction.replay => _play(),
            ReviewAction.edit => _edit(),
            ReviewAction.suspend => _suspend(),
            ReviewAction.bury => _bury(),
            ReviewAction.burn => widget.burned ? null : _burn(),
          },
        ),
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          child: _failed
              ? LoadError(
                  onRetry: () {
                    setState(() => _busy = true);
                    _load();
                  },
                )
              : !_loaded
              ? const _Loading()
              : shown == null
              ? _Done(
                  nextDue: queue?.nextDue,
                  burnedSession: widget.burned,
                  burned: _burned.length,
                  onReviewBurned: () => StudyRoute(
                    id: widget.deckId.value,
                    burned: true,
                  ).pushReplacement(context),
                )
              : _Studying(
                  queue: queue,
                  // The card shown is one of those left.
                  burnedLeft: widget.burned ? _burned.length : null,
                  shown: shown,
                  day: _source?.day,
                  revealed: _revealed,
                  typed: _typed,
                  typedFocus: _typedFocus,
                  onReveal: _busy ? null : _reveal,
                  onGrade: _busy ? null : _grade,
                  keysHint: showShortcutKeys
                      ? _keysHint(l10n, shortcuts)
                      : null,
                  actions: Menu(
                    items: [
                      MenuItem(
                        label: l10n.studyUndo,
                        icon: MemukiIcons.undo,
                        shortcut: key(ReviewAction.undo),
                        onPressed: _graded.isEmpty || _busy ? null : _undo,
                      ),
                      MenuItem(
                        label: l10n.studyEditNote,
                        icon: MemukiIcons.edit,
                        shortcut: key(ReviewAction.edit),
                        onPressed: _busy ? null : _edit,
                      ),
                      const MenuItem.separator(),
                      MenuItem(
                        label: l10n.studySuspend,
                        icon: MemukiIcons.suspend,
                        shortcut: key(ReviewAction.suspend),
                        onPressed: _busy ? null : _suspend,
                      ),
                      MenuItem(
                        label: l10n.studyBury,
                        icon: MemukiIcons.bury,
                        shortcut: key(ReviewAction.bury),
                        onPressed: _busy ? null : _bury,
                      ),
                      if (!widget.burned)
                        MenuItem(
                          label: l10n.studyBurn,
                          icon: MemukiIcons.burned,
                          shortcut: key(ReviewAction.burn),
                          onPressed: _busy ? null : _burn,
                        ),
                    ],
                    builder: (context, toggle) => IconAction(
                      icon: MemukiIcons.more,
                      semanticLabel: l10n.studyCardActions,
                      onPressed: toggle,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// The card, what is left today, and the button to reveal it or the grade
/// buttons.
/// Stands in for the counts and the card while the first card loads.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Skeleton(
    child: Padding(
      padding: const EdgeInsets.all(Spacing.lg),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.textScalerOf(context).scale(640),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: Spacing.md,
                children: [
                  for (var i = 0; i < 3; i++)
                    const SizedBox(width: 18, child: SkeletonBar(height: 12)),
                ],
              ),
              const SizedBox(height: Spacing.md),
              const SkeletonBar(height: 240),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Studying extends StatelessWidget {
  const _Studying({
    required this.queue,
    required this.burnedLeft,
    required this.shown,
    required this.day,
    required this.revealed,
    required this.typed,
    required this.typedFocus,
    required this.onReveal,
    required this.onGrade,
    required this.keysHint,
    required this.actions,
  });

  /// The menu of actions on the card, in its top corner.
  final Widget actions;

  /// Null in a session of burned cards, which counts [burnedLeft] instead.
  final StudyQueue? queue;
  final int? burnedLeft;
  final _Shown shown;

  /// The collection's study days; null in a session of burned cards.
  final StudyDay? day;
  final bool revealed;
  final TextEditingController typed;
  final FocusNode typedFocus;
  final VoidCallback? onReveal;
  final ValueChanged<Grade>? onGrade;
  final String? keysHint;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final now = DateTime.now().toUtc();
    String interval(Grade grade) => switch (shown.due[grade]) {
      final due? => formatDue(l10n, due, now, day),
      null => burnedLeft != null ? l10n.studyStaysBurned : l10n.studyBurns,
    };
    final queue = this.queue;
    final grades = [
      (Grade.again, l10n.gradeAgain, colors.again),
      (Grade.hard, l10n.gradeHard, colors.hard),
      (Grade.good, l10n.gradeGood, colors.good),
      (Grade.easy, l10n.gradeEasy, colors.easy),
    ];
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(Spacing.lg),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.textScalerOf(context).scale(640),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (queue == null)
                        Semantics(
                          liveRegion: true,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                MemukiIcons.burned,
                                size: 16,
                                color: colors.burned.base,
                              ),
                              const SizedBox(width: Spacing.xs),
                              Text(
                                l10n.studyBurnedLeft(burnedLeft ?? 0),
                                style: context.type.label.copyWith(
                                  color: colors.burned.base,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Semantics(
                          label: l10n.decksCounts(
                            queue.newCount,
                            queue.learningCount,
                            queue.reviewCount,
                          ),
                          child: ExcludeSemantics(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (final (count, color) in [
                                  (queue.newCount, colors.accent.base),
                                  (queue.learningCount, colors.again.base),
                                  (queue.reviewCount, colors.good.base),
                                ])
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: Spacing.sm,
                                    ),
                                    child: Text(
                                      '$count',
                                      style: context.type.label.copyWith(
                                        color: count == 0
                                            ? colors.textFaint
                                            : color,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: Spacing.md),
                      MediaAutoplay(
                        autoplay: shown.autoplay,
                        child: Stack(
                          children: [
                            CardView(
                              // A new card starts its videos over.
                              key: ValueKey(shown.id),
                              card: shown.card,
                              revealed: revealed,
                              typed: typed,
                              typedFocus: typedFocus,
                              onTyped: onReveal,
                            ),
                            // In the card's header, clear of its folded corner.
                            PositionedDirectional(
                              top: Spacing.xs,
                              end: Spacing.xl,
                              child: actions,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            0,
            Spacing.lg,
            Spacing.lg,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.textScalerOf(context).scale(640),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  !revealed
                      ? Button(label: l10n.studyShowAnswer, onPressed: onReveal)
                      : Row(
                          children: [
                            for (final (i, (grade, label, tone))
                                in grades.indexed) ...[
                              if (i > 0) const SizedBox(width: Spacing.sm),
                              Expanded(
                                child: GradeButton(
                                  label: label,
                                  interval: interval(grade),
                                  tone: tone,
                                  onPressed: onGrade == null
                                      ? null
                                      : () => onGrade!(grade),
                                ),
                              ),
                            ],
                          ],
                        ),
                  if (keysHint case final keysHint?) ...[
                    const SizedBox(height: Spacing.sm),
                    Text(
                      keysHint,
                      textAlign: TextAlign.center,
                      style: context.type.caption.copyWith(
                        color: colors.textFaint,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Nothing is left for now; when a learning card falls due later today,
/// when.
///
/// After a session of burned cards, that they have all been reviewed;
/// otherwise, while the deck has [burned] cards, a way to review them.
class _Done extends StatelessWidget {
  const _Done({
    required this.nextDue,
    required this.burnedSession,
    required this.burned,
    required this.onReviewBurned,
  });

  final DateTime? nextDue;
  final bool burnedSession;
  final int burned;
  final VoidCallback onReviewBurned;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final nextDue = this.nextDue;
    return EmptyState(
      icon: burnedSession ? MemukiIcons.burned : MemukiIcons.check,
      title: burnedSession ? l10n.studyBurnedDoneTitle : l10n.studyDoneTitle,
      body: burnedSession
          ? l10n.studyBurnedDoneBody
          : nextDue == null
          ? l10n.studyDoneBody
          : l10n.studyNextDue(
              TimeOfDay.fromDateTime(nextDue.toLocal()).format(context),
            ),
      actions: [
        Button(
          label: l10n.studyBackToDecks,
          onPressed: () => Navigator.of(context).canPop()
              ? Navigator.of(context).pop()
              : const DecksRoute().go(context),
        ),
        if (!burnedSession && burned > 0)
          QuietButton(
            label: l10n.studyReviewBurned(burned),
            icon: MemukiIcons.burned,
            onPressed: onReviewBurned,
          ),
      ],
    );
  }
}
