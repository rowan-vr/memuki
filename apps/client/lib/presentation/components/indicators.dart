import 'dart:async';

import 'package:flutter/material.dart' show CircularProgressIndicator;
import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'icons.dart';
import 'panel.dart';

/// A small pill label, such as a note's tag or a card's level. Neutral unless
/// it has a [tone].
class Tag extends StatelessWidget {
  const Tag({super.key, required this.label, this.tone});

  final String label;
  final ToneColors? tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.sm + 2,
        vertical: Spacing.xs - 1,
      ),
      decoration: BoxDecoration(
        color: tone?.soft ?? colors.surfaceSunken,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Text(
        label,
        style: context.type.caption.copyWith(
          color: tone?.onSoft ?? colors.textMuted,
        ),
      ),
    );
  }
}

/// A thin bar showing progress from 0 to 1.
class ProgressLine extends StatelessWidget {
  const ProgressLine({super.key, required this.value, this.tone, this.label});

  final double value;

  /// Defaults to [MemukiColors.good].
  final ToneColors? tone;

  /// Read by screen readers, such as "12 of 42".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fraction = value.clamp(0.0, 1.0);
    return Semantics(
      label: label,
      value: '${(fraction * 100).round()}%',
      child: Container(
        height: 6,
        decoration: BoxDecoration(
          color: colors.surfaceSunken,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        alignment: AlignmentDirectional.centerStart,
        child: AnimatedFractionallySizedBox(
          duration: Motion.enabled(context) ? Motion.standard : Duration.zero,
          curve: Motion.settle,
          widthFactor: fraction,
          child: Container(
            decoration: BoxDecoration(
              color: (tone ?? colors.good).base,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stands in for content while it loads: pulses [child], built of
/// [SkeletonBar]s in the shape of what is coming. Still where animations
/// are turned off.
///
/// It can also wrap content that is being read again, pulsing only while
/// [pulsing] and settling back to full opacity after.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.pulsing = true, required this.child});

  final bool pulsing;
  final Widget child;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
    // Content that is not being read again starts out fully shown.
    value: widget.pulsing ? null : 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(Skeleton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulsing != oldWidget.pulsing) _update();
  }

  void _update() {
    if (!Motion.enabled(context)) {
      _pulse.value = 1;
    } else if (widget.pulsing) {
      _pulse.repeat(reverse: true);
    } else {
      unawaited(_pulse.animateTo(1, curve: Motion.settle));
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _pulse, child: widget.child);
}

/// A line of placeholder in a [Skeleton]: [width] is its share of the room,
/// [height] that of the text it stands for.
class SkeletonBar extends StatelessWidget {
  const SkeletonBar({super.key, this.width = 1, this.height = 14});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: width,
    alignment: AlignmentDirectional.centerStart,
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: context.colors.border,
        borderRadius: BorderRadius.circular(Radii.xs),
      ),
    ),
  );
}

/// Shows that work of unknown length is under way. A still icon where
/// animations are turned off.
class Spinner extends StatelessWidget {
  const Spinner({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.accent.base;
    return SizedBox.square(
      dimension: size,
      child: Motion.enabled(context)
          ? CircularProgressIndicator(strokeWidth: size / 8, color: color)
          : Icon(MemukiIcons.history, size: size, color: color),
    );
  }
}

/// A panel saying what is being worked on: a [Spinner] beside [title], an
/// optional muted [detail], and a [ProgressLine] when the share done,
/// [value], is known.
class WorkingPanel extends StatelessWidget {
  const WorkingPanel({
    super.key,
    required this.title,
    this.detail,
    this.value,
    this.valueLabel,
  });

  final String title;
  final String? detail;

  /// From 0 to 1, or null when how far along is not known.
  final double? value;

  /// Read by screen readers for [value], such as "37%".
  final String? valueLabel;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return Semantics(
      liveRegion: true,
      child: Panel(
        child: Row(
          children: [
            const Spinner(),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: context.type.bodyStrong),
                  if (detail case final detail?)
                    Text(
                      detail,
                      style: context.type.caption.copyWith(
                        color: context.colors.textMuted,
                      ),
                    ),
                  if (value != null) ...[
                    const SizedBox(height: Spacing.sm),
                    ProgressLine(value: value, label: valueLabel),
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
