import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/preset.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../scheduler/steps_sm2/steps_sm2_config.dart';
import '../../storage/providers.dart';
import '../components/buttons.dart';
import '../components/check_chip.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/menu.dart';
import '../components/panel.dart';
import '../components/pressable.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../notes/note_editor_screen.dart';
import '../routing/router.dart';
import '../theme/app_theme.dart';
import '../theme/breakpoints.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'presets_screen.dart';

const _stepsSm2 = 'memuki.steps-sm2';

/// The device preference holding whether advanced settings are shown.
const _advancedPref = 'presets.advanced';

/// Settings shown only with advanced settings, to tell when one of their
/// errors is hidden.
const _advancedKeys = {
  'burnDays',
  'leechLapses',
  'learningSteps',
  'relearningSteps',
  'graduatingInterval',
  'easyInterval',
  'minimumInterval',
  'lapseIntervalPercent',
  'maximumInterval',
  'startingEase',
  'minimumEase',
  'againEasePenalty',
  'hardEasePenalty',
  'goodEaseRecovery',
  'easyEaseBonus',
  'hardMultiplierPercent',
  'easyBonusPercent',
};

/// The range a whole-number setting must be in.
typedef _Bounds = (int min, int max);

/// Edits a preset's settings, kept in a draft until saved. Opened for a
/// preset, or for a deck with [deckId]: then it also picks which preset the
/// deck uses, and edits that one.
class PresetEditorScreen extends ConsumerStatefulWidget {
  const PresetEditorScreen({super.key, this.id, this.deckId})
    : assert((id == null) != (deckId == null));

  final PresetId? id;
  final DeckId? deckId;

  @override
  ConsumerState<PresetEditorScreen> createState() => _PresetEditorScreenState();
}

class _PresetEditorScreenState extends ConsumerState<PresetEditorScreen> {
  Deck? _deck;
  Preset? _preset;

  /// Whether the scheduler settings can be edited: only the steps-SM2
  /// scheduler's are known.
  bool _knownScheduler = true;

  final _numbers = {
    for (final key in [
      'newCardsPerDay',
      'reviewsPerDay',
      'burnDays',
      'leechLapses',
      'graduatingInterval',
      'easyInterval',
      'minimumInterval',
      'lapseIntervalPercent',
      'maximumInterval',
      'startingEase',
      'minimumEase',
      'againEasePenalty',
      'hardEasePenalty',
      'goodEaseRecovery',
      'easyEaseBonus',
      'hardMultiplierPercent',
      'easyBonusPercent',
    ])
      key: TextEditingController(),
  };
  final _learningSteps = TextEditingController();
  final _relearningSteps = TextEditingController();
  NewCardMix _mix = NewCardMix.mixed;
  NewCardOrder _order = NewCardOrder.created;
  bool _buryNew = true;
  bool _buryReview = true;
  LearningSiblingBury _buryLearning = LearningSiblingBury.session;
  bool _burn = true;
  bool _autoplay = true;
  bool _leech = true;
  bool _fuzz = true;
  Lateness _lateness = Lateness.added;

  /// Whether advanced settings are shown. Hidden ones keep their values.
  bool _advanced = false;
  final _sectionKeys = <String, GlobalKey>{};

  /// The draft as it was loaded or last saved, to tell when it changed.
  String _baseline = '';
  bool _busy = false;

  AppLocalizations get _l10n => AppLocalizations.of(context);

  @override
  void initState() {
    super.initState();
    for (final c in [..._numbers.values, _learningSteps, _relearningSteps]) {
      c.addListener(() => setState(() {}));
    }
    _advanced =
        ref.read(devicePreferencesProvider).getString(_advancedPref) == 'true';
    _load();
  }

  void _setAdvanced(bool value) {
    setState(() => _advanced = value);
    ref.read(devicePreferencesProvider).setString(_advancedPref, '$value');
  }

  @override
  void dispose() {
    for (final c in [..._numbers.values, _learningSteps, _relearningSteps]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final presets = ref.read(presetRepositoryProvider);
    final deckId = widget.deckId;
    final deck = deckId == null
        ? null
        : await ref.read(collectionRepositoryProvider).deck(deckId);
    final preset = deckId == null
        ? await presets.preset(widget.id!)
        : await presets.effectivePreset(deckId);
    if (!mounted || preset == null) return;
    setState(() {
      _deck = deck;
      _fill(preset);
    });
  }

  void _fill(Preset preset) {
    _preset = preset;
    final v = preset.version;
    void set(String key, int? value) =>
        _numbers[key]!.text = value?.toString() ?? '';
    set('newCardsPerDay', v.newCardsPerDay);
    set('reviewsPerDay', v.reviewsPerDay);
    _burn = v.burnThreshold != null;
    _autoplay = v.autoplayAudio;
    set('burnDays', (v.burnThreshold ?? const Duration(days: 365)).inDays);
    _leech = v.leechThreshold != null;
    set('leechLapses', v.leechThreshold ?? 8);
    _mix = v.newCardMix;
    _order = v.newCardOrder;
    _buryNew = v.buryNewSiblings;
    _buryReview = v.buryReviewSiblings;
    _buryLearning = v.buryLearningSiblings;
    _knownScheduler = v.schedulerId == _stepsSm2;
    if (_knownScheduler) {
      final c = StepsSm2Config.fromJson(v.schedulerConfig);
      _learningSteps.text = _formatSteps(c.learningSteps);
      _relearningSteps.text = _formatSteps(c.relearningSteps);
      set('graduatingInterval', c.graduatingInterval);
      set('easyInterval', c.easyInterval);
      set('minimumInterval', c.minimumInterval);
      set('lapseIntervalPercent', c.lapseIntervalPercent);
      set('maximumInterval', c.maximumInterval);
      set('startingEase', c.startingEase);
      set('minimumEase', c.minimumEase);
      set('againEasePenalty', c.againEasePenalty);
      set('hardEasePenalty', c.hardEasePenalty);
      set('goodEaseRecovery', c.goodEaseRecovery);
      set('easyEaseBonus', c.easyEaseBonus);
      set('hardMultiplierPercent', c.hardMultiplierPercent);
      set('easyBonusPercent', c.easyBonusPercent);
      _fuzz = c.fuzz;
      _lateness = c.lateness;
    }
    _baseline = _snapshot();
  }

  String _snapshot() => [
    for (final c in _numbers.values) c.text.trim(),
    _learningSteps.text.trim(),
    _relearningSteps.text.trim(),
    _mix,
    _order,
    _buryNew,
    _buryReview,
    _buryLearning,
    _burn,
    _autoplay,
    _leech,
    _fuzz,
    _lateness,
  ].join('\u0000');

  bool get _dirty => _preset != null && _snapshot() != _baseline;

  int? _int(String key) => int.tryParse(_numbers[key]!.text.trim());

  /// The range each whole-number setting must be in, matching the checks of
  /// [PresetVersion] and [StepsSm2Config].
  Map<String, _Bounds> _bounds() {
    final max = _int('maximumInterval') ?? 36500;
    final grad = _int('graduatingInterval') ?? 1;
    final starting = _int('startingEase') ?? 1000;
    return {
      'newCardsPerDay': (0, 9999),
      'reviewsPerDay': (0, 99999),
      if (_burn) 'burnDays': (1, 36500),
      if (_leech) 'leechLapses': (1, 99),
      if (_knownScheduler) ...{
        'graduatingInterval': (1, max),
        'easyInterval': (grad, max),
        'minimumInterval': (1, max),
        'lapseIntervalPercent': (0, 100),
        'maximumInterval': (1, 36500),
        'startingEase': (100, 1000),
        'minimumEase': (100, starting),
        'againEasePenalty': (0, 100),
        'hardEasePenalty': (0, 100),
        'goodEaseRecovery': (0, 100),
        'easyEaseBonus': (0, 100),
        'hardMultiplierPercent': (100, 1000),
        'easyBonusPercent': (100, 1000),
      },
    };
  }

  /// What is wrong with each setting that cannot be saved as it is.
  Map<String, String> _errors() {
    final l10n = _l10n;
    return {
      for (final MapEntry(key: key, value: (min, max)) in _bounds().entries)
        if (_int(key) case final v when v == null || v < min || v > max)
          key: l10n.presetNumberRange(min, max),
      if (_knownScheduler) ...{
        if (_parseSteps(_learningSteps.text) case final s
            when s == null || s.isEmpty)
          'learningSteps': s == null
              ? l10n.presetStepsInvalid
              : l10n.presetStepsEmpty,
        if (_parseSteps(_relearningSteps.text) == null)
          'relearningSteps': l10n.presetStepsInvalid,
      },
    };
  }

  /// The draft as settings, when it has no errors.
  PresetVersion _version() {
    final saved = _preset!.version;
    return saved.copyWith(
      id: PresetVersionId.generate(),
      newCardsPerDay: _int('newCardsPerDay')!,
      reviewsPerDay: _int('reviewsPerDay')!,
      burnThreshold: _burn ? Duration(days: _int('burnDays')!) : null,
      leechThreshold: _leech ? _int('leechLapses') : null,
      newCardMix: _mix,
      newCardOrder: _order,
      buryNewSiblings: _buryNew,
      buryReviewSiblings: _buryReview,
      buryLearningSiblings: _buryLearning,
      autoplayAudio: _autoplay,
      schedulerConfig: !_knownScheduler
          ? saved.schedulerConfig
          : {
              ...saved.schedulerConfig,
              'learningSteps': [
                for (final s in _parseSteps(_learningSteps.text)!) s.inMinutes,
              ],
              'relearningSteps': [
                for (final s in _parseSteps(_relearningSteps.text)!)
                  s.inMinutes,
              ],
              for (final key in [
                'graduatingInterval',
                'easyInterval',
                'minimumInterval',
                'lapseIntervalPercent',
                'maximumInterval',
                'startingEase',
                'minimumEase',
                'againEasePenalty',
                'hardEasePenalty',
                'goodEaseRecovery',
                'easyEaseBonus',
                'hardMultiplierPercent',
                'easyBonusPercent',
              ])
                key: _int(key)!,
              'fuzz': _fuzz,
              'lateness': _lateness.name,
            },
    );
  }

  Future<void> _save() async {
    final preset = _preset!;
    final version = _version();
    setState(() => _busy = true);
    try {
      await ref
          .read(presetRepositoryProvider)
          .updateSettings(preset.id, version);
      if (mounted) setState(() => _fill(preset.copyWith(version: version)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Whether unsaved changes may be dropped, asking when there are any.
  Future<bool> _mayDiscard() async =>
      !_dirty ||
      await confirm(
        context,
        title: _l10n.noteTypeDiscardTitle,
        message: _l10n.presetDiscardBody,
        confirm: _l10n.noteTypeDiscard,
      );

  Future<void> _leave() async {
    if (await _mayDiscard() && mounted) Navigator.of(context).pop();
  }

  Future<void> _rename() async {
    final preset = _preset!;
    final name = await promptName(
      context,
      title: _l10n.presetRename,
      label: _l10n.presetName,
      confirm: _l10n.commonSave,
      initial: preset.name,
    );
    if (name == null || name == preset.name) return;
    await ref.read(presetRepositoryProvider).renamePreset(preset.id, name);
    if (mounted) setState(() => _preset = preset.copyWith(name: name));
  }

  Future<void> _delete() async {
    final preset = _preset!;
    final ok = await confirm(
      context,
      title: _l10n.presetDeleteTitle(preset.name),
      message: _l10n.presetDeleteBody,
      confirm: _l10n.decksDelete,
    );
    if (!ok || !mounted) return;
    await ref.read(presetRepositoryProvider).deletePreset(preset.id);
    if (!mounted) return;
    if (widget.deckId == null) {
      const PresetsRoute().go(context);
    } else {
      await _load();
    }
  }

  /// Makes [deck] use [presetId], or its parent's preset when null.
  Future<void> _assign(Deck deck, PresetId? presetId) async {
    if (presetId == deck.presetId || !await _mayDiscard()) return;
    await ref
        .read(collectionRepositoryProvider)
        .updateDeck(deck.copyWith(presetId: presetId));
    await _load();
  }

  Future<void> _newForDeck(Deck deck) async {
    if (!await _mayDiscard() || !mounted) return;
    final made = await createPreset(
      context,
      ref,
      deck.collectionId,
      _preset!.version,
    );
    if (made != null) await _assign(deck, made.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n;
    final preset = _preset;
    final deck = _deck;
    if (preset == null) {
      return Screen(title: l10n.settingsPresets, body: const SizedBox.shrink());
    }
    final presets = ref.watch(presetsProvider(preset.collectionId)).value;
    final decks = ref.watch(decksProvider(preset.collectionId)).value;
    final isDefault = presets?.defaultId == preset.id;
    final errors = _errors();
    final hiddenErrors = !_advanced && errors.keys.any(_advancedKeys.contains);
    final sections = _sections(l10n, errors);
    final wide = WindowSize.of(context) == WindowSize.expanded;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Screen(
        title: deck == null ? preset.name : l10n.deckOptionsTitle(deck.name),
        actions: [
          if (_dirty)
            Text(
              l10n.presetUnsaved,
              style: context.type.label.copyWith(
                color: context.colors.textMuted,
              ),
            ),
          Menu(
            items: [
              MenuItem(
                label: l10n.presetRename,
                icon: MemukiIcons.edit,
                onPressed: _rename,
              ),
              MenuItem(
                label: l10n.presetDelete,
                icon: MemukiIcons.delete,
                destructive: true,
                onPressed: isDefault || presets == null ? null : _delete,
              ),
            ],
            builder: (context, toggle) => IconAction(
              icon: MemukiIcons.more,
              semanticLabel: l10n.presetActions(preset.name),
              onPressed: toggle,
            ),
          ),
          Button(
            label: l10n.commonSave,
            onPressed: _dirty && errors.isEmpty && !_busy ? _save : null,
          ),
        ],
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 640 + 200 : 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (presets != null && decks != null)
                    _PresetBar(
                      deck: deck,
                      preset: preset,
                      presets: presets.all,
                      users: _users(preset.id, decks, presets.defaultId),
                      isDefault: isDefault,
                      onAssign: deck == null ? null : (id) => _assign(deck, id),
                      onNew: deck == null ? null : () => _newForDeck(deck),
                    ),
                  SectionHeader(
                    title: l10n.presetStudySettings,
                    action: _AdvancedSwitch(
                      value: _advanced,
                      onChanged: _setAdvanced,
                    ),
                  ),
                  if (hiddenErrors) ...[
                    const SizedBox(height: Spacing.md),
                    _HiddenErrors(onShow: () => _setAdvanced(true)),
                  ],
                  const SizedBox(height: Spacing.xl),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (wide)
                        SizedBox(
                          width: 200,
                          child: _SectionNav(
                            titles: [for (final s in sections) s.title],
                            onSelected: (i) => Scrollable.ensureVisible(
                              _sectionKeys[sections[i].title]!.currentContext!,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOutCubic,
                            ),
                          ),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final s in sections)
                              _section(s.title, s.children),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// How many decks [preset] applies to, picked or inherited.
  int _users(PresetId preset, List<Deck> decks, PresetId defaultId) {
    final byId = {for (final d in decks) d.id: d};
    PresetId effective(Deck d) =>
        d.presetId ??
        switch (d.parentId) {
          final parent? when byId[parent] != null => effective(byId[parent]!),
          _ => defaultId,
        };
    return decks.where((d) => effective(d) == preset).length;
  }

  /// The sections shown, leaving out advanced settings while they are
  /// hidden. Hidden settings keep their values in the draft.
  List<({String title, List<Widget> children})> _sections(
    AppLocalizations l10n,
    Map<String, String> errors,
  ) {
    final a = _advanced;
    return [
      (
        title: l10n.presetDailyLimits,
        children: [
          _number('newCardsPerDay', l10n.presetNewPerDay, errors),
          _number(
            'reviewsPerDay',
            l10n.presetReviewsPerDay,
            errors,
            help: l10n.presetReviewsPerDayHelp,
          ),
        ],
      ),
      (
        title: l10n.presetNewCards,
        children: [
          _Setting(
            label: l10n.presetNewMix,
            child: SegmentedChoice(
              choices: [
                Choice(NewCardMix.mixed, l10n.presetMixMixed),
                Choice(NewCardMix.reviewsFirst, l10n.presetMixReviewsFirst),
                Choice(NewCardMix.newFirst, l10n.presetMixNewFirst),
              ],
              selected: _mix,
              onSelected: (v) => setState(() => _mix = v),
            ),
          ),
          if (a)
            _Setting(
              label: l10n.presetNewOrder,
              child: SegmentedChoice(
                choices: [
                  Choice(NewCardOrder.created, l10n.presetOrderCreated),
                  Choice(NewCardOrder.random, l10n.presetOrderRandom),
                ],
                selected: _order,
                onSelected: (v) => setState(() => _order = v),
              ),
            ),
        ],
      ),
      (
        title: l10n.presetAudio,
        children: [
          _Setting(
            label: l10n.presetAudio,
            child: CheckChip(
              label: l10n.presetAutoplayAudio,
              checked: _autoplay,
              onPressed: () => setState(() => _autoplay = !_autoplay),
            ),
          ),
          _help(l10n.presetAutoplayHelp),
        ],
      ),
      (
        title: a ? l10n.presetBurnLeech : l10n.presetBurn,
        children: [
          _Setting(
            label: l10n.presetBurn,
            child: CheckChip(
              label: l10n.presetBurnEnabled,
              checked: _burn,
              onPressed: () => setState(() => _burn = !_burn),
            ),
          ),
          if (!a) _help(l10n.presetBurnHelp),
          if (a && _burn)
            _number(
              'burnDays',
              l10n.presetBurnDays,
              errors,
              help: l10n.presetBurnHelp,
            ),
          if (a) ...[
            _Setting(
              label: l10n.presetLeech,
              child: CheckChip(
                label: l10n.presetLeechEnabled,
                checked: _leech,
                onPressed: () => setState(() => _leech = !_leech),
              ),
            ),
            if (_leech) _number('leechLapses', l10n.presetLeechLapses, errors),
          ],
        ],
      ),
      if (a) ...[
        (
          title: l10n.presetBurying,
          children: [
            _help(l10n.presetBuryingHelp),
            _Setting(
              label: l10n.presetBuryAfterStudy,
              child: Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  CheckChip(
                    label: l10n.presetBuryNew,
                    checked: _buryNew,
                    onPressed: () => setState(() => _buryNew = !_buryNew),
                  ),
                  CheckChip(
                    label: l10n.presetBuryReview,
                    checked: _buryReview,
                    onPressed: () => setState(() => _buryReview = !_buryReview),
                  ),
                ],
              ),
            ),
            _Setting(
              label: l10n.presetBuryLearning,
              child: SegmentedChoice(
                choices: [
                  Choice(LearningSiblingBury.day, l10n.presetBuryLearningDay),
                  Choice(
                    LearningSiblingBury.session,
                    l10n.presetBuryLearningSession,
                  ),
                  Choice(
                    LearningSiblingBury.never,
                    l10n.presetBuryLearningNever,
                  ),
                ],
                selected: _buryLearning,
                onSelected: (v) => setState(() => _buryLearning = v),
              ),
            ),
          ],
        ),
        if (_knownScheduler) ...[
          (
            title: l10n.presetSteps,
            children: [
              _Setting(
                label: l10n.presetLearningSteps,
                child: TextInput(
                  controller: _learningSteps,
                  label: l10n.presetStepsLabel,
                  hint: '1m 10m 1d',
                  error: errors['learningSteps'],
                ),
              ),
              _Setting(
                label: l10n.presetRelearningSteps,
                child: TextInput(
                  controller: _relearningSteps,
                  label: l10n.presetStepsLabel,
                  hint: '10m 1d',
                  error: errors['relearningSteps'],
                ),
              ),
              _help(l10n.presetStepsHelp),
            ],
          ),
          (
            title: l10n.presetIntervals,
            children: [
              _number(
                'graduatingInterval',
                l10n.presetGraduatingInterval,
                errors,
              ),
              _number('easyInterval', l10n.presetEasyInterval, errors),
              _number('minimumInterval', l10n.presetMinimumInterval, errors),
              _number(
                'lapseIntervalPercent',
                l10n.presetLapseInterval,
                errors,
                help: l10n.presetLapseIntervalHelp,
              ),
              _number('maximumInterval', l10n.presetMaximumInterval, errors),
              _Setting(
                label: l10n.presetFuzz,
                child: CheckChip(
                  label: l10n.presetFuzzEnabled,
                  checked: _fuzz,
                  onPressed: () => setState(() => _fuzz = !_fuzz),
                ),
              ),
              _Setting(
                label: l10n.presetLateness,
                child: SegmentedChoice(
                  choices: [
                    Choice(Lateness.added, l10n.presetLatenessAdded),
                    Choice(Lateness.multiplied, l10n.presetLatenessMultiplied),
                    Choice(Lateness.ignored, l10n.presetLatenessIgnored),
                  ],
                  selected: _lateness,
                  onSelected: (v) => setState(() => _lateness = v),
                ),
              ),
              _help(l10n.presetLatenessHelp),
            ],
          ),
          (
            title: l10n.presetEase,
            children: [
              _number('startingEase', l10n.presetStartingEase, errors),
              _number('minimumEase', l10n.presetMinimumEase, errors),
              _number('againEasePenalty', l10n.presetAgainPenalty, errors),
              _number('hardEasePenalty', l10n.presetHardPenalty, errors),
              _number('goodEaseRecovery', l10n.presetGoodRecovery, errors),
              _number('easyEaseBonus', l10n.presetEasyBonus, errors),
              _number(
                'hardMultiplierPercent',
                l10n.presetHardMultiplier,
                errors,
              ),
              _number('easyBonusPercent', l10n.presetEasyMultiplier, errors),
            ],
          ),
        ],
      ],
    ];
  }

  Widget _help(String text) => Text(
    text,
    style: context.type.caption.copyWith(color: context.colors.textMuted),
  );

  Widget _section(String title, List<Widget> children) => Padding(
    key: _sectionKeys.putIfAbsent(title, GlobalKey.new),
    padding: const EdgeInsets.only(bottom: Spacing.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: title),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, child) in children.indexed)
                Padding(
                  padding: EdgeInsets.only(
                    top: i == 0 ? 0 : context.layout.dense(Spacing.md),
                  ),
                  child: child,
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _number(
    String key,
    String label,
    Map<String, String> errors, {
    String? help,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: Spacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: context.type.body),
              if (help != null)
                Text(
                  help,
                  style: context.type.caption.copyWith(
                    color: context.colors.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(width: Spacing.md),
      SizedBox(
        width: 120,
        child: TextInput(
          controller: _numbers[key]!,
          label: '',
          error: errors[key],
        ),
      ),
    ],
  );
}

/// The preset the page edits, above all settings: for a deck, which preset
/// it uses, to change or make one; and how many decks the changes reach.
class _PresetBar extends StatelessWidget {
  const _PresetBar({
    required this.deck,
    required this.preset,
    required this.presets,
    required this.users,
    required this.isDefault,
    required this.onAssign,
    required this.onNew,
  });

  /// The deck whose options these are, or null when editing a preset.
  final Deck? deck;

  /// The preset that applies.
  final Preset preset;
  final List<Preset> presets;

  /// How many decks use [preset], picked or inherited.
  final int users;
  final bool isDefault;
  final ValueChanged<PresetId?>? onAssign;
  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final deck = this.deck;
    final shared = users > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.deckOptionsPreset),
        if (deck != null) ...[
          // Intrinsic height so the picker and the button match.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: MenuChip<PresetId?>(
                    expand: true,
                    semanticLabel: l10n.deckOptionsPreset,
                    choices: [
                      Choice(
                        null,
                        deck.presetId == null
                            ? l10n.deckOptionsInherited(preset.name)
                            : l10n.deckOptionsInherit,
                      ),
                      for (final p in presets) Choice(p.id, p.name),
                    ],
                    selected: deck.presetId,
                    onSelected: onAssign!,
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Button(
                  label: l10n.presetsNew,
                  icon: MemukiIcons.add,
                  kind: ButtonKind.secondary,
                  onPressed: onNew,
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.sm),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              shared ? MemukiIcons.warning : MemukiIcons.decks,
              size: 16,
              color: shared ? colors.hard.base : colors.textMuted,
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                [
                  l10n.presetUsers(users),
                  if (isDefault) l10n.presetDefaultNote,
                ].join(' '),
                style: context.type.caption.copyWith(color: colors.textMuted),
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.lg),
        Divider(height: 1, thickness: 1, color: colors.border),
        const SizedBox(height: Spacing.lg),
      ],
    );
  }
}

/// Shows or hides advanced settings: a small switch with its label, for
/// the side of a heading.
class _AdvancedSwitch extends StatelessWidget {
  const _AdvancedSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: GestureDetector(
            onTap: () => onChanged(!value),
            child: Text(
              AppLocalizations.of(context).presetShowAdvancedToggle,
              style: context.type.label.copyWith(
                color: context.colors.textMuted,
              ),
            ),
          ),
        ),
        Transform.scale(
          scale: 0.7,
          child: Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: context.colors.accent.base,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    ),
  );
}

/// Says that hidden advanced settings have errors, with a button to show
/// them.
class _HiddenErrors extends StatelessWidget {
  const _HiddenErrors({required this.onShow});

  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return Panel(
      child: Row(
        children: [
          Icon(MemukiIcons.warning, size: 18, color: colors.danger),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(l10n.presetHiddenErrors, style: context.type.body),
          ),
          QuietButton(label: l10n.presetShowAdvanced, onPressed: onShow),
        ],
      ),
    );
  }
}

/// The visible sections by title, each scrolling to its section.
// shortcut: does not mark the section in view while scrolling; add a
// scroll listener if the page grows long enough to need it.
class _SectionNav extends StatelessWidget {
  const _SectionNav({required this.titles, required this.onSelected});

  final List<String> titles;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: AppLocalizations.of(context).presetSections,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(end: Spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, title) in titles.indexed)
            Pressable(
              onPressed: () => onSelected(i),
              borderRadius: BorderRadius.circular(Radii.sm),
              builder: (context, state) => AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: Spacing.sm,
                ),
                decoration: BoxDecoration(
                  color: state.hovered ? context.colors.surfaceSunken : null,
                  borderRadius: BorderRadius.circular(Radii.sm),
                ),
                child: Text(
                  title,
                  style: context.type.label.copyWith(
                    color: context.colors.textMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// A setting's name over the control that changes it.
class _Setting extends StatelessWidget {
  const _Setting({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.type.body),
      const SizedBox(height: Spacing.sm),
      child,
    ],
  );
}

/// Steps as text, such as "1m 4h 2d".
String _formatSteps(List<Duration> steps) => [
  for (final s in steps)
    if (s.inMinutes % (24 * 60) == 0)
      '${s.inDays}d'
    else if (s.inMinutes % 60 == 0)
      '${s.inHours}h'
    else
      '${s.inMinutes}m',
].join(' ');

/// Reads steps written like "1m 4h 2d", or null when they are not valid:
/// each must be positive, and whole days from a day up.
List<Duration>? _parseSteps(String text) {
  final steps = <Duration>[];
  for (final token in text.trim().split(RegExp(r'[\s,]+'))) {
    if (token.isEmpty) continue;
    final match = RegExp(r'^(\d+)([mhd])$').firstMatch(token.toLowerCase());
    if (match == null) return null;
    final n = int.parse(match[1]!);
    final step = switch (match[2]) {
      'm' => Duration(minutes: n),
      'h' => Duration(hours: n),
      _ => Duration(days: n),
    };
    if (step <= Duration.zero ||
        (step >= const Duration(days: 1) && step.inMinutes % (24 * 60) != 0)) {
      return null;
    }
    steps.add(step);
  }
  return steps;
}
