import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'animations.dart';
import 'panel.dart';
import 'pressable.dart';

/// An option of a [SegmentedChoice].
@immutable
class Choice<T> {
  const Choice(
    this.value,
    this.label, {
    this.icon,
    this.shortLabel,
    this.detail,
    this.enabled = true,
  });

  final T value;
  final String label;
  final IconData? icon;

  /// A second line under [label] in a [choose] dialog.
  final String? detail;

  /// Whether it can be picked in a [choose] dialog; otherwise it is shown
  /// greyed out.
  final bool enabled;

  /// Shown in place of [label] where the choice stands on its own, such as
  /// on a [MenuChip] that has it selected, when [label] is laid out for a
  /// list (an indented tree item, say).
  final String? shortLabel;
}

/// Picks one of a few options, shown side by side in a sunken track with the
/// selected one raised, sliding over when the selection changes. Options wrap
/// onto further lines when they do not fit.
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.tone,
    this.height,
  });

  /// A fixed height, to match the controls beside it in a toolbar.
  final double? height;

  final List<Choice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// Tints the selected option with this tone, where the choice is a mode
  /// that should read at a glance.
  final ToneColors? tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: SlidingIndicator(
        count: choices.length,
        selected: choices.indexWhere((c) => c.value == selected),
        indicator: DecoratedBox(
          decoration: BoxDecoration(
            color: tone?.soft ?? colors.surfaceRaised,
            borderRadius: BorderRadius.circular(Radii.sm - 3),
            boxShadow: tone == null ? paperShadow(colors) : null,
          ),
        ),
        builder: (context, anchor) => Wrap(
          children: [
            for (final (i, choice) in choices.indexed)
              anchor(
                i,
                _Segment(
                  choice: choice,
                  selected: choice.value == selected,
                  tone: tone,
                  height: height == null ? null : height! - 6,
                  onTap: () => onSelected(choice.value),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.choice,
    required this.selected,
    required this.onTap,
    this.tone,
    this.height,
  });

  final double? height;
  final Choice<T> choice;
  final bool selected;
  final VoidCallback onTap;
  final ToneColors? tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(Radii.sm - 3);
    final fg = selected ? tone?.onSoft ?? colors.text : colors.textMuted;
    return Pressable(
      onPressed: onTap,
      selected: selected,
      borderRadius: radius,
      builder: (context, state) => AnimatedContainer(
        duration: Motion.quick,
        curve: Motion.settle,
        height: height,
        padding: EdgeInsets.symmetric(
          horizontal: Spacing.md - 4,
          vertical: height == null ? context.layout.dense(Spacing.xs + 2) : 0,
        ),
        decoration: BoxDecoration(
          color: state.hovered && !selected
              ? colors.border.withValues(alpha: 0.5)
              : null,
          borderRadius: radius,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (choice.icon != null) ...[
              Icon(choice.icon, size: 16, color: fg),
              const SizedBox(width: Spacing.xs + 2),
            ],
            Flexible(
              child: Text(
                choice.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.label.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
