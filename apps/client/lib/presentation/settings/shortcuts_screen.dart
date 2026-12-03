import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/generated/app_localizations.dart';
import '../components/animations.dart';
import '../components/buttons.dart';
import '../components/dialogs.dart';
import '../components/icons.dart';
import '../components/notice.dart';
import '../components/panel.dart';
import '../components/pressable.dart';
import '../components/screen.dart';
import '../theme/app_theme.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'review_shortcuts.dart';

/// The keys of the review screen on this device, each action with its keys.
class ShortcutsScreen extends ConsumerWidget {
  const ShortcutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final shortcuts = ref.watch(reviewShortcutsProvider);
    final change = ref.read(reviewShortcutsProvider.notifier).change;

    Future<void> add(ReviewAction action) async {
      final chord = await captureKey(
        context,
        title: l10n.shortcutCaptureTitle(actionName(l10n, action)),
        message: l10n.shortcutCaptureBody,
      );
      if (chord == null || !context.mounted) return;
      final before = shortcuts;
      final from = before.actionOf(chord);
      await change((s) => s.add(action, chord));
      if (from != null && from != action && context.mounted) {
        showNotice(
          context,
          l10n.shortcutMoved(chordLabel(chord), actionName(l10n, from)),
          onUndo: () => change((_) => before),
        );
      }
    }

    return Screen(
      title: l10n.settingsShortcuts,
      body: ListView(
        padding: const EdgeInsets.all(Spacing.lg),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.textScalerOf(context).scale(640),
              ),
              child: Entrance(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.shortcutsIntro,
                      style: context.type.body.copyWith(
                        color: context.colors.textMuted,
                      ),
                    ),
                    const SizedBox(height: Spacing.md),
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, action) in ReviewAction.values.indexed)
                            Padding(
                              padding: EdgeInsets.only(
                                top: i == 0
                                    ? 0
                                    : context.layout.dense(Spacing.md),
                              ),
                              child: _ActionRow(
                                label: actionName(l10n, action),
                                chords: shortcuts.keys[action]!,
                                onAdd: () => add(action),
                                onRemove: (chord) =>
                                    change((s) => s.remove(action, chord)),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: Spacing.md),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Button(
                        label: l10n.shortcutReset,
                        kind: ButtonKind.secondary,
                        onPressed: () =>
                            change((_) => ReviewShortcuts.defaults),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String actionName(AppLocalizations l10n, ReviewAction action) =>
    switch (action) {
      ReviewAction.primary => l10n.shortcutPrimary,
      ReviewAction.again => l10n.gradeAgain,
      ReviewAction.hard => l10n.gradeHard,
      ReviewAction.good => l10n.gradeGood,
      ReviewAction.easy => l10n.gradeEasy,
      ReviewAction.undo => l10n.studyUndo,
      ReviewAction.replay => l10n.shortcutReplay,
      ReviewAction.edit => l10n.studyEditNote,
      ReviewAction.suspend => l10n.studySuspend,
      ReviewAction.bury => l10n.studyBury,
      ReviewAction.burn => l10n.studyBurn,
    };

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.label,
    required this.chords,
    required this.onAdd,
    required this.onRemove,
  });

  final String label;
  final List<KeyChord> chords;
  final VoidCallback onAdd;
  final ValueChanged<KeyChord> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: Text(label, style: context.type.bodyStrong),
          ),
        ),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Spacing.xs,
            runSpacing: Spacing.xs,
            children: [
              if (chords.isEmpty)
                Text(
                  l10n.shortcutNone,
                  style: context.type.caption.copyWith(
                    color: context.colors.textFaint,
                  ),
                ),
              for (final chord in chords)
                _KeyChip(
                  label: chordLabel(chord),
                  removeLabel: l10n.shortcutRemove(chordLabel(chord)),
                  onRemove: () => onRemove(chord),
                ),
              QuietButton(
                label: l10n.shortcutAdd,
                icon: MemukiIcons.add,
                onPressed: onAdd,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A key drawn as a keycap, with a button that takes it off.
class _KeyChip extends StatelessWidget {
  const _KeyChip({
    required this.label,
    required this.removeLabel,
    required this.onRemove,
  });

  final String label;
  final String removeLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsetsDirectional.only(
        start: Spacing.sm,
        end: 2,
        top: 2,
        bottom: 2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(Radii.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: context.type.label),
          const SizedBox(width: 2),
          Pressable(
            onPressed: onRemove,
            semanticLabel: removeLabel,
            borderRadius: BorderRadius.circular(Radii.xs),
            builder: (context, state) => Padding(
              padding: const EdgeInsets.all(3),
              child: Icon(
                MemukiIcons.close,
                size: 14,
                color: state.hovered ? colors.text : colors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
