import 'dart:io';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/note_type.dart';
import '../../import/anki/anki_import_plan.dart';
import '../../import/anki/anki_package.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../services/anki_import_service.dart';
import '../../services/built_in_note_types.dart';
import '../../services/providers.dart';
import '../../storage/providers.dart';
import '../components/buttons.dart';
import '../components/check_chip.dart';
import '../components/icon_badge.dart';
import '../components/icons.dart';
import '../components/indicators.dart';
import '../components/menu.dart';
import '../components/panel.dart';
import '../components/pressable.dart';
import '../components/rows.dart';
import '../components/screen.dart';
import '../components/segmented_choice.dart';
import '../components/text_input.dart';
import '../routing/router.dart';
import '../shell/native_tab_bar.dart';
import '../shell/native_top_bar.dart';
import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';

enum _Step { file, decks, noteTypes, mapping, fields, summary }

/// Reads [path] on another isolate. Top-level so the closure sent there
/// holds only the path, not the screen's state.
Future<AnkiPackage> _readPackage(String path) =>
    Isolate.run(() => AnkiPackage.open(path));

/// The first line of [error], for showing on the page.
String _brief(Object error) => switch (error) {
  FormatException(:final message) => message,
  _ => '$error'.split('\n').first,
};

/// Opens the Anki import over the page. It cannot be closed while
/// importing. Goes to the decks when the import ends with Open decks.
Future<void> showAnkiImport(BuildContext context) async {
  final colors = context.colors;
  // On a phone a page of its own, each step pushed over the last.
  final openDecks = NativeTabBar.isPhone(context)
      ? await Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<bool>(builder: (_) => const AnkiImportDialog()),
        )
      : await showDialog<bool>(
          context: context,
          builder: (dialog) {
            final size = MediaQuery.sizeOf(dialog);
            return Dialog(
              backgroundColor: colors.background,
              surfaceTintColor: Colors.transparent,
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.all(Spacing.xl),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.md),
                side: BorderSide(color: colors.border),
              ),
              child: SizedBox(
                width: MediaQuery.textScalerOf(dialog).scale(680),
                height: (size.height - 2 * Spacing.xl).clamp(0, 760),
                child: const ScaffoldMessenger(child: AnkiImportDialog()),
              ),
            );
          },
        );
  if (openDecks == true && context.mounted) const DecksRoute().go(context);
}

/// Imports an Anki package in steps: the file, the decks and target
/// collection, which note types, the fields each card shows, and a summary.
class AnkiImportDialog extends ConsumerStatefulWidget {
  const AnkiImportDialog({super.key});

  @override
  ConsumerState<AnkiImportDialog> createState() => _AnkiImportDialogState();
}

class _AnkiImportDialogState extends ConsumerState<AnkiImportDialog> {
  var _step = _Step.file;

  /// On a phone, the steps passed to reach [_step], each a page under it.
  final _trail = <_Step>[];
  AnkiImportPlan? _plan;
  String? _reading;

  /// The chosen file's name and size in bytes.
  (String, int)? _file;

  /// Whether the last step change went forward, for the transition.
  var _forward = true;
  String? _error;

  /// The existing collection to import into, or null for a new one.
  CollectionId? _into;
  final _name = TextEditingController();

  /// The note types of [_into], to map Anki note types onto.
  List<NoteType> _existing = const [];

  /// Anki note types whose field and card lines are open although they
  /// all match one to one.
  final _editing = <int>{};

  /// Anki note types whose mapping was suggested, by collection, so a
  /// choice to keep one as new is not undone.
  final _suggested = <(CollectionId?, int)>{};

  /// The built-in note types, built once so mappings keep their IDs.
  List<NoteType>? _builtIns;

  /// What the import would bring into the chosen collection, for the
  /// summary; null while it is worked out.
  AnkiImportPreview? _preview;

  AnkiImportProgress? _progress;
  var _importing = false;
  AnkiImportResult? _result;

  @override
  void dispose() {
    _plan?.package.close();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['apkg', 'colpkg'],
    );
    final path = files.firstOrNull?.path;
    if (path == null || !mounted) return;
    setState(() {
      _reading = p.basename(path);
      _error = null;
    });
    try {
      final package = await _readPackage(path);
      if (!mounted) return;
      _plan?.package.close();
      final size = File(path).lengthSync();
      final into = await _matchingCollection(AnkiImportPlan(package));
      if (!mounted) return;
      setState(() {
        _into = into;
        _plan = AnkiImportPlan(package);
        _file = (p.basename(path), size);
        _name.text = p.basenameWithoutExtension(path);
      });
    } on Object catch (e) {
      setState(() => _error = _brief(e));
    } finally {
      if (mounted) setState(() => _reading = null);
    }
  }

  Future<void> _import() async {
    setState(() {
      _importing = true;
      _progress = null;
      _error = null;
    });
    try {
      final result = await ref
          .read(ankiImportServiceProvider)
          .run(
            _plan!,
            into: _into,
            newCollection: _into == null ? _collectionName : null,
            onProgress: (progress) {
              if (mounted) setState(() => _progress = progress);
            },
          );
      await ref
          .read(pickedCollectionProvider.notifier)
          .pick(result.collectionId);
      setState(() => _result = result);
    } on Object catch (e) {
      setState(() => _error = _brief(e));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  String get _collectionName =>
      _name.text.trim().isEmpty ? (_reading ?? 'Anki') : _name.text.trim();

  /// The step [by] steps from this one, passing over the mapping step when
  /// no included note type can be mapped, and the fields step when every
  /// one is.
  _Step _stepFrom(int by) {
    bool passed(_Step step) => switch (step) {
      _Step.mapping => !_plan!.included.any(
        (t) => _targets(context, t).isNotEmpty,
      ),
      _Step.fields => !_plan!.included.any((t) => t.mapping == null),
      _ => false,
    };
    var i = _step.index + by;
    while (passed(_Step.values[i])) {
      i += by;
    }
    return _Step.values[i];
  }

  /// The Memuki note types [t] can map onto: the collection's, then the
  /// built-ins it does not have, each with whether the import creates it.
  List<(NoteType, bool)> _targets(BuildContext context, PlannedNoteType t) {
    final builtIns = _builtIns ??= [
      for (final b in builtInNoteTypes(AppLocalizations.of(context)))
        b.build(CollectionId.generate()),
    ];
    return [
      for (final x in _existing)
        if (t.canMapOnto(x)) (x, false),
      for (final x in builtIns)
        if (t.canMapOnto(x) && !_existing.any((e) => e.name == x.name))
          (x, true),
    ];
  }

  /// The active collection, if it has a deck of [plan], so a re-import
  /// goes back into it.
  Future<CollectionId?> _matchingCollection(AnkiImportPlan plan) async {
    final picked = ref.read(pickedCollectionProvider);
    if (picked == null) return null;
    final decks = await ref.read(collectionRepositoryProvider).decks(picked);
    String path(Deck d) {
      final parent = decks.where((e) => e.id == d.parentId).firstOrNull;
      return parent == null ? d.name : '${path(parent)}::${d.name}';
    }

    final names = {for (final d in decks) path(d).toLowerCase()};
    return plan.decks.any((p) => names.contains(p.deck.name.toLowerCase()))
        ? picked
        : null;
  }

  Future<void> _loadExisting() async {
    final into = _into;
    final types = into == null
        ? const <NoteType>[]
        : await ref.read(noteTypeRepositoryProvider).noteTypes(into);
    if (!mounted) return;
    setState(() {
      _existing = types;
      for (final t in _plan?.noteTypes ?? const <PlannedNoteType>[]) {
        // A mapping onto a type of another collection no longer applies.
        if (t.mapping case final m?
            when !m.create && !types.any((x) => x.id == m.target.id)) {
          t.mapping = null;
        }
        // A type an earlier import made, with every field, is where a
        // re-import's notes go.
        if (t.mapping == null && _suggested.add((into, t.type.id))) {
          final names = {for (final f in t.type.fields) f.toLowerCase()};
          final earlier = types.where(
            (x) =>
                x.name == t.type.name &&
                t.canMapOnto(x) &&
                names.every(
                  (n) => x.fields.any((f) => f.name.toLowerCase() == n),
                ),
          );
          if (earlier.firstOrNull case final x?) {
            t.mapping = NoteTypeMapping(x, t.type);
          }
        }
      }
    });
  }

  Future<void> _loadPreview() async {
    final preview = await ref
        .read(ankiImportServiceProvider)
        .preview(_plan!, into: _into);
    if (mounted) setState(() => _preview = preview);
  }

  /// Whether the import goes into a collection that already has notes of
  /// this package, so it checks more than it adds.
  bool get _reimport => (_preview?.existingNotes ?? 0) > 0;

  void _go(_Step step) => setState(() {
    if (step == _Step.noteTypes) _loadExisting();
    if (step == _Step.summary) {
      _preview = null;
      _loadPreview();
    }
    _forward = step.index > _step.index;
    if (_forward) {
      _trail.add(_step);
    } else {
      _trail.removeWhere((s) => s.index >= step.index);
    }
    _step = step;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final titles = {
      _Step.file: l10n.importStepFile,
      _Step.decks: l10n.importStepDecks,
      _Step.noteTypes: l10n.importStepNoteTypes,
      _Step.mapping: l10n.importStepMapping,
      _Step.fields: l10n.importStepFields,
      _Step.summary: l10n.importStepSummary,
    };
    final intros = {
      _Step.file: l10n.importIntroFile,
      _Step.decks: l10n.importIntroDecks,
      _Step.noteTypes: l10n.importIntroNoteTypes,
      _Step.mapping: l10n.importIntroMapping,
      _Step.fields: l10n.importIntroFields,
      _Step.summary: l10n.importIntroSummary,
    };
    final result = _result;
    final busy = _importing || _reading != null;
    final animate = Motion.enabled(context);
    Widget content(BuildContext context, _Step step) => result != null
        ? _page(context, l10n.importDone, l10n.importIntroDone, [
            _done(context, result),
          ])
        : _page(context, titles[step]!, intros[step]!, [
            switch (step) {
              _Step.file => _fileStep(context),
              _Step.decks => _decksStep(context),
              _Step.noteTypes => _noteTypesStep(context),
              _Step.mapping => _mappingStep(context),
              _Step.fields => _fieldsStep(context),
              _Step.summary => _summaryStep(context),
            },
            if (_error case final error?) ...[
              const SizedBox(height: Spacing.md),
              Text(
                step == _Step.file
                    ? l10n.importReadFailed(error)
                    : l10n.importFailed(error),
                style: context.type.body.copyWith(color: context.colors.danger),
              ),
            ],
          ], step: step);
    final next = _step == _Step.summary
        ? ScreenAction(
            label: l10n.importStart,
            prominent: true,
            // What it brings is worked out first.
            onPressed: busy || _preview == null ? null : _import,
          )
        : ScreenAction(
            label: l10n.importNext,
            prominent: true,
            onPressed:
                busy ||
                    _plan == null ||
                    (_step == _Step.noteTypes && _plan!.included.isEmpty)
                ? null
                : () => _go(_stepFrom(1)),
          );
    if (NativeTabBar.isPhone(context)) {
      return _phone(context, l10n, content, next);
    }
    final page = content(context, _step);
    return PopScope(
      canPop: !_importing,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                Spacing.lg,
                Spacing.sm,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(l10n.importAnki, style: context.type.title),
                    ),
                  ),
                  if (!_importing)
                    IconAction(
                      icon: MemukiIcons.close,
                      semanticLabel: MaterialLocalizations.of(context)
                          .closeButtonTooltip,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                ],
              ),
            ),
            _StepBar(
              step: result != null ? _Step.values.length : _step.index,
              count: _Step.values.length,
              label: result != null
                  ? l10n.importDone
                  : l10n.importStep(
                      _step.index + 1,
                      _Step.values.length,
                      titles[_step]!,
                    ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: animate ? Motion.gentle : Duration.zero,
                switchInCurve: Motion.settle,
                switchOutCurve: Motion.exit,
                layoutBuilder: (current, previous) => Stack(
                  alignment: AlignmentDirectional.topStart,
                  children: [...previous, ?current],
                ),
                transitionBuilder: (child, animation) {
                  final entering = child.key == ValueKey((_step, result));
                  final from = (entering == _forward ? 1 : -1) * 0.04;
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(
                        begin: Offset(from, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: KeyedSubtree(
                  key: ValueKey((_step, result)),
                  child: page,
                ),
              ),
            ),
            if (result == null && (_step != _Step.file || _plan != null))
              _ActionBar(
                children: [
                  if (_step.index > 0 && !busy)
                    QuietButton(
                      label: l10n.importPrevious,
                      icon: MemukiIcons.back,
                      onPressed: () => _go(_stepFrom(-1)),
                    ),
                  const Spacer(),
                  Button(label: next.label, onPressed: next.onPressed),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// The wizard as pages on a phone: each step passed lies under the
  /// current one, so back, the swipe and the system back go a step back,
  /// with the phone's own top bar showing the step and Next.
  Widget _phone(
    BuildContext context,
    AppLocalizations l10n,
    Widget Function(BuildContext, _Step) content,
    ScreenAction next,
  ) {
    final busy = _importing || _reading != null;
    final done = _result != null;
    Page<void> page(_Step step) => MaterialPage(
      key: ValueKey((step, done)),
      child: Builder(
        builder: (context) {
          final current = done || step == _step;
          return PopScope(
            canPop: !busy,
            child: Scaffold(
              backgroundColor: context.colors.background,
              body: NativeTopBar(
                spec: TopBarSpec(
                  title: l10n.importAnki,
                  close: done,
                  actions: [
                    if (current &&
                        !done &&
                        (step != _Step.file || _plan != null))
                      next,
                  ],
                  onBack: busy
                      ? null
                      // The first page and Done close the wizard.
                      : () => Navigator.of(
                          _trail.isEmpty || done ? this.context : context,
                        ).maybePop(),
                ),
                child: content(context, step),
              ),
            ),
          );
        },
      ),
    );
    return PopScope(
      canPop: !_importing,
      child: NavigatorPopHandler(
        onPopWithResult: (_) => _pages.currentState?.maybePop(),
        child: Navigator(
          key: _pages,
          pages: [
            if (done)
              page(_step)
            else ...[
              for (final s in _trail) page(s),
              page(_step),
            ],
          ],
          // A step popped by back or the swipe; Done's pages replacing the
          // steps' are not.
          onDidRemovePage: (removed) {
            if (removed.key == ValueKey((_step, done)) && _trail.isNotEmpty) {
              _go(_trail.last);
            }
          },
        ),
      ),
    );
  }

  final _pages = GlobalKey<NavigatorState>();

  /// A step's scrolling page: its [title], [intro], then [children].
  Widget _page(
    BuildContext context,
    String title,
    String intro,
    List<Widget> children, {
    _Step? step,
  }) => ListView(
    padding: pagePadding(
      context,
      const EdgeInsets.fromLTRB(Spacing.lg, Spacing.md, Spacing.lg, Spacing.xl),
    ),
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          // On a phone the top bar names the import, and this says where it is.
          if (step != null && NativeTabBar.isPhone(context)) ...[
            Text(
              AppLocalizations.of(context)
                  .importStepOf(step.index + 1, _Step.values.length),
              style: context.type.label.copyWith(
                color: context.colors.textMuted,
              ),
            ),
            const SizedBox(height: Spacing.xs),
          ],
          Text(title, style: context.type.heading),
          const SizedBox(height: Spacing.xs),
          Text(
            intro,
            style: context.type.body.copyWith(color: context.colors.textMuted),
          ),
          const SizedBox(height: Spacing.lg),
          ...children,
        ],
      ),
    ],
  );

  String _count(int n) => MaterialLocalizations.of(context).formatDecimal(n);

  Widget _fileStep(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final plan = _plan;
    final file = _file;
    if (_reading case final name?) {
      return WorkingPanel(
        title: l10n.importReading(name),
        detail: l10n.importReadingDetail,
      );
    }
    if (plan == null || file == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.importFileHint, style: context.type.body),
          const SizedBox(height: Spacing.lg),
          Button(
            label: l10n.importChooseFile,
            icon: MemukiIcons.moveToDeck,
            onPressed: _pick,
          ),
        ],
      );
    }
    final pkg = plan.package;
    final about = Row(
      children: [
        IconBadge(icon: MemukiIcons.library, tone: context.colors.accent),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                file.$1,
                style: context.type.bodyStrong,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                [
                  l10n.importFileSize(file.$2 / 1e6),
                  l10n.importNotes(pkg.notes.length),
                  l10n.importCards(pkg.cards.length),
                ].join(' · '),
                style: context.type.caption.copyWith(
                  color: context.colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Panel(
      child: Row(
        children: [
          Expanded(child: about),
          const SizedBox(width: Spacing.md),
          // Too narrow on a phone for the words: the Choose file icon.
          if (NativeTabBar.isPhone(context))
            IconAction(
              icon: MemukiIcons.moveToDeck,
              semanticLabel: l10n.importChooseOther,
              onPressed: _pick,
            )
          else
            QuietButton(label: l10n.importChooseOther, onPressed: _pick),
        ],
      ),
    );
  }

  Widget _decksStep(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collections = ref.watch(collectionsProvider).value ?? const [];
    final colors = context.colors;
    Widget choice(String title, CollectionId? id) => ListRow(
      leading: Icon(
        id == null ? MemukiIcons.add : MemukiIcons.library,
        color: colors.textMuted,
      ),
      title: title,
      trailing: _into == id
          ? Icon(MemukiIcons.check, color: colors.accent.base)
          : null,
      onTap: () => setState(() => _into = id),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          children: [
            for (final d in _plan!.decks)
              ListRow(
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (
                      var i = 0;
                      i < '::'.allMatches(d.deck.name).length;
                      i++
                    )
                      SizedBox(
                        width: Spacing.lg,
                        height: Spacing.xl,
                        child: Center(
                          child: SizedBox(
                            width: 1,
                            height: double.infinity,
                            child: ColoredBox(color: colors.border),
                          ),
                        ),
                      ),
                    Icon(MemukiIcons.decks, color: colors.textMuted),
                  ],
                ),
                title: d.deck.name.split('::').last,
                trailing: d.cards > 0
                    ? Tag(label: l10n.importCards(d.cards))
                    : null,
              ),
          ],
        ),
        const SizedBox(height: Spacing.xl),
        SectionHeader(title: l10n.importInto),
        RowGroup(
          children: [
            choice(l10n.importNewCollection, null),
            for (final c in collections) choice(c.name, c.id),
          ],
        ),
        if (_into == null) ...[
          const SizedBox(height: Spacing.lg),
          TextInput(controller: _name, label: l10n.importCollectionName),
        ],
      ],
    );
  }

  Widget _noteTypesStep(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RowGroup(
      children: [
        for (final t in _plan!.noteTypes)
          ListRow(
            leading: Icon(
              MemukiIcons.noteType,
              color: t.include
                  ? context.colors.accent.base
                  : context.colors.textFaint,
            ),
            title: t.type.name,
            subtitle: t.type.fields.join(', '),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tag(label: l10n.importNotes(t.notes)),
                const SizedBox(width: Spacing.sm),
                CheckChip(
                  label: l10n.importInclude,
                  checked: t.include,
                  onPressed: () => setState(() {
                    t.include = !t.include;
                    if (!t.include) t.mapping = null;
                  }),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// For each included note type that can be mapped: a row with where its
  /// notes go, and under a mapped one, lines from its fields and cards to
  /// the ones they become.
  Widget _mappingStep(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    return RowGroup(
      children: [
        for (final t in _plan!.included)
          if (_targets(context, t) case final targets when targets.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListRow(
                  leading: Icon(
                    MemukiIcons.noteType,
                    color: t.mapping == null
                        ? colors.textFaint
                        : colors.accent.base,
                  ),
                  title: t.type.name,
                  subtitle: l10n.importFieldCount(t.type.fields.length),
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: MenuChip<NoteType?>(
                      semanticLabel: l10n.importMapTarget,
                      choices: [
                        Choice(null, l10n.importMapKeepNew),
                        for (final (x, create) in targets)
                          Choice(
                            x,
                            create ? l10n.importMapBuiltIn(x.name) : x.name,
                          ),
                      ],
                      selected: t.mapping?.target,
                      onSelected: (x) => setState(
                        () => t.mapping = x == null
                            ? null
                            : NoteTypeMapping(
                                x,
                                t.type,
                                create: targets.firstWhere((e) => e.$1 == x).$2,
                              ),
                      ),
                    ),
                  ),
                ),
                if (t.mapping case final m?
                    when _matchesAll(m) && !_editing.contains(t.type.id))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.sm,
                      0,
                      Spacing.sm,
                      Spacing.sm,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          MemukiIcons.check,
                          size: 16,
                          color: colors.accent.base,
                        ),
                        const SizedBox(width: Spacing.xs),
                        Expanded(
                          child: Text(
                            l10n.importMapAllMatch(
                              m.fields.length,
                              m.templates.length,
                            ),
                            style: context.type.body.copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                        QuietButton(
                          label: l10n.importMapEdit,
                          onPressed: () =>
                              setState(() => _editing.add(t.type.id)),
                        ),
                      ],
                    ),
                  )
                else if (t.mapping case final m?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.sm,
                      0,
                      Spacing.sm,
                      Spacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l10n.importMapFields, style: context.type.label),
                        const SizedBox(height: Spacing.xs),
                        _Connector<FieldDefinitionId>(
                          key: ValueKey(('fields', m.target.id)),
                          left: t.type.fields,
                          right: [
                            for (final f in m.target.fields) (f.id, f.name),
                          ],
                          links: m.fields,
                          onChanged: (i, id) =>
                              setState(() => m.fields[i] = id),
                        ),
                        const SizedBox(height: Spacing.sm),
                        Text(l10n.importMapCards, style: context.type.label),
                        const SizedBox(height: Spacing.xs),
                        _Connector<StudyCardTemplateId>(
                          key: ValueKey(('cards', m.target.id)),
                          left: [
                            for (final x in t.type.templates.take(
                              m.templates.length,
                            ))
                              x.name,
                          ],
                          right: [
                            for (final x in m.target.templates) (x.id, x.name),
                          ],
                          links: m.templates,
                          onChanged: (i, id) =>
                              setState(() => m.templates[i] = id),
                        ),
                        Text(
                          l10n.importMapHint,
                          style: context.type.caption.copyWith(
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
      ],
    );
  }

  Widget _fieldsStep(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    Widget side(String label, List<String> fields, Set<String> ticked) =>
        Padding(
          padding: const EdgeInsets.only(top: Spacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(56),
                child: Text(label, style: context.type.label),
              ),
              Expanded(
                child: Wrap(
                  spacing: Spacing.xs,
                  runSpacing: Spacing.xs,
                  children: [
                    for (final f in fields)
                      CheckChip(
                        label: f,
                        checked: ticked.contains(f),
                        onPressed: () => setState(
                          () => ticked.contains(f)
                              ? ticked.remove(f)
                              : ticked.add(f),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in _plan!.included.where((t) => t.mapping == null)) ...[
          SectionHeader(title: t.type.name),
          for (final layout in t.type.isCloze ? t.layouts.take(1) : t.layouts)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(layout.name, style: context.type.bodyStrong),
                  side(l10n.importFront, t.type.fields, layout.front),
                  side(l10n.importBack, t.type.fields, layout.back),
                ],
              ),
            ),
          const SizedBox(height: Spacing.lg),
        ],
      ],
    );
  }

  Widget _summaryStep(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final preview = _preview;
    final collections = ref.watch(collectionsProvider).value ?? const [];
    final into = _into == null
        ? '${l10n.importNewCollection}: $_collectionName'
        : collections.where((c) => c.id == _into).firstOrNull?.name ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (preview == null)
          const _Figures([('', ''), ('', ''), ('', '')], loading: true)
        else if (_reimport)
          _Figures([
            (l10n.importLabelNewNotes, _count(preview.notes)),
            (l10n.importLabelNewCards, _count(preview.cards)),
            (l10n.importLabelNewReviews, _count(preview.reviews)),
          ])
        else
          _Figures([
            (l10n.importLabelNotes, _count(preview.notes)),
            (l10n.importLabelCards, _count(preview.cards)),
            (l10n.importLabelReviews, _count(preview.reviews)),
          ]),
        if (_reimport) ...[
          const SizedBox(height: Spacing.md),
          _AlreadyHere(l10n.importAlreadyHere(preview!.existingNotes, into)),
        ],
        const SizedBox(height: Spacing.md),
        _facts(context, [
          (l10n.importLabelCollection, into),
          (l10n.importLabelDecks, _count(_plan!.decks.length)),
          (l10n.importLabelNoteTypes, _count(_plan!.included.length)),
        ]),
        if (_importing) ...[
          const SizedBox(height: Spacing.lg),
          _importProgress(context),
        ],
      ],
    );
  }

  Widget _importProgress(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final progress = _progress;
    final percent = ((progress?.overall ?? 0) * 100).round();
    final format = MaterialLocalizations.of(context).formatDecimal;
    final title = switch (progress) {
      null => l10n.importStarting,
      (phase: AnkiImportPhase.media, :final done, :final total, overall: _) =>
        _reimport
            ? l10n.importPhaseMediaCheck(format(done), format(total))
            : l10n.importPhaseMedia(format(done), format(total)),
      (phase: AnkiImportPhase.notes, :final done, :final total, overall: _) =>
        _reimport
            ? l10n.importPhaseNotesCheck(format(done), format(total))
            : l10n.importPhaseNotes(format(done), format(total)),
      (phase: AnkiImportPhase.tags, done: _, total: _, overall: _) =>
        l10n.importPhaseTags,
    };
    return WorkingPanel(
      title: title,
      detail: l10n.importKeepOpen(percent),
      value: progress?.overall ?? 0,
      valueLabel: l10n.importRunning(percent),
    );
  }

  Widget _done(BuildContext context, AnkiImportResult result) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.existingNotes > 0)
          _Figures([
            (
              l10n.importLabelNewNotes,
              _count(result.notes - result.existingNotes),
            ),
            (l10n.importLabelNewCards, _count(result.cards)),
            (l10n.importLabelNewReviews, _count(result.reviews)),
          ], tone: context.colors.good)
        else
          _Figures([
            (l10n.importLabelNotes, _count(result.notes)),
            (l10n.importLabelCards, _count(result.cards)),
            (l10n.importLabelReviews, _count(result.reviews)),
          ], tone: context.colors.good),
        const SizedBox(height: Spacing.md),
        _facts(context, [
          if (result.existingNotes > 0) ...[
            (l10n.importLabelUpdatedNotes, _count(result.updatedNotes)),
            (
              l10n.importLabelUnchangedNotes,
              _count(result.existingNotes - result.updatedNotes),
            ),
          ],
          (l10n.importLabelMedia, _count(result.media)),
          if (result.missingMedia > 0)
            (l10n.importLabelMissingMedia, _count(result.missingMedia)),
        ]),
        const SizedBox(height: Spacing.lg),
        Row(
          children: [
            const Spacer(),
            QuietButton(
              label: l10n.importClose,
              onPressed: () => Navigator.of(this.context).maybePop(),
            ),
            const SizedBox(width: Spacing.sm),
            Button(
              label: l10n.importOpenDecks,
              icon: MemukiIcons.decks,
              onPressed: () => Navigator.of(this.context).pop(true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _facts(BuildContext context, List<(String, String)> facts) => RowGroup(
    children: [
      for (final (label, value) in facts)
        ListRow(
          title: label,
          trailing: Text(value, style: context.type.bodyStrong),
        ),
    ],
  );
}

/// One segment per step, filled up to [step], over [label]. All segments
/// fill once [step] reaches [count].
class _StepBar extends StatelessWidget {
  const _StepBar({
    required this.step,
    required this.count,
    required this.label,
  });

  final int step;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final finished = step >= count;
    final duration = Motion.enabled(context) ? Motion.standard : Duration.zero;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.md,
        Spacing.lg,
        Spacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,

        children: [
          Semantics(
            label: label,
            child: ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < count; i++) ...[
                    if (i > 0) const SizedBox(width: Spacing.xs),
                    Expanded(
                      child: AnimatedContainer(
                        duration: duration,
                        curve: Motion.settle,
                        height: 4,
                        decoration: BoxDecoration(
                          color: finished
                              ? colors.good.base
                              : i <= step
                              ? colors.accent.base
                              : colors.surfaceSunken,
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          ExcludeSemantics(
            child: Text(
              label,
              style: context.type.caption.copyWith(color: colors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// The wizard's buttons, pinned below the scrolling page.
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border(top: BorderSide(color: context.colors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Row(children: children)],
        ),
      ),
    ),
  );
}

/// An icon in a soft circle of [tone].
/// A row of large figures with their labels, such as how many notes.
class _Figures extends StatelessWidget {
  const _Figures(this.figures, {this.tone, this.loading = false});

  final List<(String label, String value)> figures;

  /// Pulses placeholders in place of the figures while they are worked out.
  final bool loading;

  /// Colours the figures; plain text when null.
  final ToneColors? tone;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, (label, value)) in figures.indexed) ...[
        if (i > 0) const SizedBox(width: Spacing.md),
        Expanded(
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (loading)
                  Skeleton(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBar(
                          width: 0.5,
                          height: context.type.display.fontSize!,
                        ),
                        const SizedBox(height: Spacing.sm),
                        SkeletonBar(
                          width: 0.7,
                          height: context.type.caption.fontSize!,
                        ),
                      ],
                    ),
                  )
                else ...[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      value,
                      style: context.type.display.copyWith(color: tone?.base),
                    ),
                  ),
                  Text(
                    label,
                    style: context.type.caption.copyWith(
                      color: context.colors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

/// Two columns joined by lines: [left] items, each going to one of [right]
/// or to none. Tapping a left item picks it; tapping a right item then joins
/// them, and tapping the picked item again leaves it unjoined.
class _Connector<T> extends StatefulWidget {
  const _Connector({
    super.key,
    required this.left,
    required this.right,
    required this.links,
    required this.onChanged,
  });

  final List<String> left;
  final List<(T, String)> right;

  /// By left position: the right item it goes to, or null.
  final List<T?> links;
  final void Function(int left, T? right) onChanged;

  @override
  State<_Connector<T>> createState() => _ConnectorState<T>();
}

class _ConnectorState<T> extends State<_Connector<T>> {
  int? _picked;

  static const _gap = Spacing.xs;
  static const _lines = 64.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final height = MediaQuery.textScalerOf(context).scale(34);
    double centre(int i) => i * (height + _gap) + height / 2;
    final rightIndex = {for (final (i, (id, _)) in widget.right.indexed) id: i};
    final pairs = [
      for (final (i, id) in widget.links.indexed)
        if (rightIndex[id] case final j?) (i, j),
    ];
    final rows = widget.left.length > widget.right.length
        ? widget.left.length
        : widget.right.length;

    Widget item(
      String label, {
      required bool linked,
      required bool picked,
      required String semantics,
      VoidCallback? onPressed,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: _gap),
      child: Pressable(
        onPressed: onPressed,
        selected: picked,
        semanticLabel: semantics,
        borderRadius: BorderRadius.circular(Radii.sm),
        builder: (context, state) => Container(
          height: height,
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
          decoration: BoxDecoration(
            color: picked
                ? colors.accent.soft
                : state.hovered
                ? colors.surfaceSunken
                : colors.surface,
            borderRadius: BorderRadius.circular(Radii.sm),
            border: Border.all(
              color: picked || state.focused
                  ? colors.accent.base
                  : colors.border,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.body.copyWith(
              color: linked ? colors.text : colors.textFaint,
            ),
          ),
        ),
      ),
    );

    String? target(int i) => switch (rightIndex[widget.links[i]]) {
      final j? => widget.right[j].$2,
      null => null,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: [
              for (final (i, label) in widget.left.indexed)
                item(
                  label,
                  linked: widget.links[i] != null,
                  picked: _picked == i,
                  semantics: target(i) == null
                      ? l10n.importMapUnlinked(label)
                      : l10n.importMapLinked(label, target(i)!),
                  onPressed: () => setState(() {
                    if (_picked == i) {
                      widget.onChanged(i, null);
                      _picked = null;
                    } else {
                      _picked = i;
                    }
                  }),
                ),
            ],
          ),
        ),
        CustomPaint(
          size: Size(_lines, rows * (height + _gap)),
          painter: _LinesPainter(
            starts: [for (var i = 0; i < widget.left.length; i++) centre(i)],
            ends: [for (var j = 0; j < widget.right.length; j++) centre(j)],
            pairs: pairs,
            picked: _picked,
            line: colors.accent.base,
            faint: colors.textFaint,
          ),
        ),
        Expanded(
          child: Column(
            children: [
              for (final (id, label) in widget.right)
                item(
                  label,
                  linked: widget.links.contains(id),
                  picked: false,
                  semantics: label,
                  onPressed: _picked == null
                      ? null
                      : () => setState(() {
                          widget.onChanged(_picked!, id);
                          _picked = null;
                        }),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Curves from each left item to the right item it goes to, with a dot at
/// each end; a left item going nowhere gets a hollow dot.
class _LinesPainter extends CustomPainter {
  _LinesPainter({
    required this.starts,
    required this.ends,
    required this.pairs,
    required this.picked,
    required this.line,
    required this.faint,
  });

  final List<double> starts;
  final List<double> ends;
  final List<(int, int)> pairs;
  final int? picked;
  final Color line;
  final Color faint;

  @override
  void paint(Canvas canvas, Size size) {
    const dot = 3.5;
    final linked = {for (final (i, _) in pairs) i};
    for (final (i, j) in pairs) {
      final a = Offset(dot, starts[i]);
      final b = Offset(size.width - dot, ends[j]);
      final mid = size.width / 2;
      final paint = Paint()
        ..color = picked == null || picked == i ? line : line.withAlpha(110)
        ..strokeWidth = picked == i ? 2.5 : 1.5
        ..style = PaintingStyle.stroke;
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy),
        paint,
      );
      final fill = Paint()..color = paint.color;
      canvas
        ..drawCircle(a, dot, fill)
        ..drawCircle(b, dot, fill);
    }
    for (var i = 0; i < starts.length; i++) {
      if (linked.contains(i)) continue;
      canvas.drawCircle(
        Offset(dot, starts[i]),
        dot,
        Paint()
          ..color = picked == i ? line : faint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) =>
      old.pairs.toString() != pairs.toString() ||
      old.picked != picked ||
      old.starts.length != starts.length ||
      old.line != line;
}

/// Whether every field and card of [m] goes to its own field or template of
/// the target, and every target field gets one.
bool _matchesAll(NoteTypeMapping m) {
  final fields = m.fields.toSet();
  final templates = m.templates.toSet();
  return !fields.contains(null) &&
      fields.length == m.fields.length &&
      fields.length == m.target.fields.length &&
      !templates.contains(null) &&
      templates.length == m.templates.length;
}

/// Says that notes already in the collection are updated, not added again.
class _AlreadyHere extends StatelessWidget {
  const _AlreadyHere(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: colors.good.soft,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(MemukiIcons.check, size: 18, color: colors.good.onSoft),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              text,
              style: context.type.body.copyWith(color: colors.good.onSoft),
            ),
          ),
        ],
      ),
    );
  }
}
