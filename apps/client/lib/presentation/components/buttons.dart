import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_theme.dart';
import '../theme/memuki_colors.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'pressable.dart';

/// How prominent a [Button] is.
enum ButtonKind {
  /// The main action of a screen or panel, filled with the accent.
  primary,

  /// Other actions, outlined on paper.
  secondary,
}

/// A button's padding, [horizontal] at the sides. The body font's ascent
/// leaves room for kanji above Latin letters, so the label sits low in its
/// line; 2px less above and more below centres Latin labels optically.
// shortcut: tuned for Latin labels; revisit when the UI is translated to
// Japanese, whose full-height glyphs are centred already.
EdgeInsets _padding(BuildContext context, double horizontal) {
  final vertical = context.layout.dense(Spacing.sm + 4);
  return EdgeInsets.fromLTRB(
    horizontal,
    vertical - 2,
    horizontal,
    vertical + 2,
  );
}

/// A labelled button, with an optional leading icon. Disabled when
/// [onPressed] is null.
class Button extends StatelessWidget {
  const Button({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = ButtonKind.primary,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final ButtonKind kind;

  /// Fills the available width.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final primary = kind == ButtonKind.primary;
    final fg = primary ? colors.accent.onBase : colors.text;
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      onPressed: onPressed,
      borderRadius: radius,
      builder: (context, state) {
        final base = primary ? colors.accent.base : colors.surface;
        return _Press(
          state: state,
          child: AnimatedContainer(
            duration: Motion.quick,
            padding: _padding(context, Spacing.md),
            decoration: BoxDecoration(
              color: _hover(base, fg, state),
              borderRadius: radius,
              // Transparent on primary, so every button is the same height.
              border: Border.all(
                color: primary ? const Color(0x00000000) : colors.border,
                width: 1.5,
              ),
            ),
            child: _Label(label: label, icon: icon, color: fg, expand: expand),
          ),
        );
      },
    );
  }
}

/// A low-emphasis text button, such as "See all" or "Cancel".
/// The colour of a [QuietButton].
enum QuietTone {
  /// The accent colour; the default.
  accent,

  /// Grey, for a way out such as Cancel beside a weightier choice.
  neutral,

  /// The danger colour with a faint outline, for an action that deletes.
  danger,
}

class QuietButton extends StatelessWidget {
  const QuietButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = QuietTone.accent,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final QuietTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final danger = tone == QuietTone.danger;
    final (color, hover) = switch (tone) {
      QuietTone.accent => (colors.accent.onSoft, colors.accent.soft),
      QuietTone.neutral => (colors.textMuted, colors.surfaceSunken),
      QuietTone.danger => (
        colors.danger,
        colors.danger.withValues(alpha: 0.12),
      ),
    };
    // Same box as [Button], so its hover lines up with buttons beside it.
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      onPressed: onPressed,
      borderRadius: radius,
      builder: (context, state) => _Press(
        state: state,
        child: AnimatedContainer(
          duration: Motion.quick,
          padding: _padding(context, Spacing.md),
          decoration: BoxDecoration(
            color: state.hovered ? hover : null,
            borderRadius: radius,
            border: Border.all(
              color: danger
                  ? colors.danger.withValues(alpha: 0.4)
                  : const Color(0x00000000),
              width: 1.5,
            ),
          ),
          child: _Label(label: label, icon: icon, color: color),
        ),
      ),
    );
  }
}

/// A "Continue with" button for a sign-in provider, in the colours its
/// branding guidelines give for Google, Microsoft, and Apple, with its logo
/// from assets/brands. Other providers get a secondary [Button].
class ProviderButton extends StatelessWidget {
  const ProviderButton({
    super.key,
    required this.provider,
    required this.label,
    required this.onPressed,
  });

  /// The provider's id, such as "google".
  final String provider;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
    // (background, text, border)
    final brand = switch ((provider, dark)) {
      ('google', false) => (
        white,
        const Color(0xFF1F1F1F),
        const Color(0xFF747775),
      ),
      ('google', true) => (
        const Color(0xFF131314),
        const Color(0xFFE3E3E3),
        const Color(0xFF8E918F),
      ),
      ('microsoft', false) => (
        white,
        const Color(0xFF5E5E5E),
        const Color(0xFF8C8C8C),
      ),
      ('microsoft', true) => (
        const Color(0xFF2F2F2F),
        white,
        const Color(0xFF2F2F2F),
      ),
      ('apple', false) => (black, white, black),
      ('apple', true) => (white, black, white),
      _ => null,
    };
    if (brand == null) {
      return Button(
        label: label,
        kind: ButtonKind.secondary,
        expand: true,
        onPressed: onPressed,
      );
    }
    final (bg, fg, border) = brand;
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      onPressed: onPressed,
      borderRadius: radius,
      builder: (context, state) => _Press(
        state: state,
        child: AnimatedContainer(
          duration: Motion.quick,
          padding: _padding(context, Spacing.md),
          decoration: BoxDecoration(
            color: _hover(bg, fg, state),
            borderRadius: radius,
            border: Border.all(color: border),
          ),
          child: _Label(
            label: label,
            icon: null,
            leading: SvgPicture.asset(
              'assets/brands/$provider.svg',
              width: 18,
              height: 18,
              // Apple's mark is one colour, matching the text.
              colorFilter: provider == 'apple'
                  ? ColorFilter.mode(fg, BlendMode.srcIn)
                  : null,
            ),
            color: fg,
            expand: true,
          ),
        ),
      ),
    );
  }
}

/// One of the four grade buttons shown while studying: the grade and the
/// interval it leads to, on a soft tint of the grade's colour.
class GradeButton extends StatelessWidget {
  const GradeButton({
    super.key,
    required this.label,
    required this.interval,
    required this.tone,
    required this.onPressed,
  });

  final String label;
  final String interval;

  /// The grade's colour, such as [MemukiColors.good].
  final ToneColors tone;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final type = context.type;
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      onPressed: onPressed,
      borderRadius: radius,
      semanticLabel: '$label, $interval',
      builder: (context, state) => _Press(
        state: state,
        scale: 0.95,
        child: AnimatedContainer(
          duration: Motion.quick,
          padding: _padding(context, 0),
          decoration: BoxDecoration(
            color: _hover(tone.soft, tone.onSoft, state),
            borderRadius: radius,
          ),
          child: ExcludeSemantics(
            child: Column(
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: type.label.copyWith(color: tone.onSoft),
                ),
                Text(
                  interval,
                  textAlign: TextAlign.center,
                  style: type.caption.copyWith(color: tone.onSoft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [base] with a wash of [ink] while hovered or pressed.
Color _hover(Color base, Color ink, PressState state) {
  final amount = state.pressed
      ? 0.14
      : state.hovered
      ? 0.08
      : 0.0;
  return Color.alphaBlend(ink.withValues(alpha: amount), base);
}

/// Shrinks slightly while pressed and springs back on release; fades when
/// disabled.
class _Press extends StatelessWidget {
  const _Press({required this.state, required this.child, this.scale = 0.97});

  final PressState state;
  final Widget child;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: Motion.quick,
      opacity: state.enabled ? 1 : 0.45,
      child: AnimatedScale(
        scale: state.pressed && Motion.enabled(context) ? scale : 1,
        duration: Motion.quick,
        curve: state.pressed ? Motion.settle : Motion.spring,
        child: child,
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({
    required this.label,
    required this.icon,
    required this.color,
    this.expand = false,
    this.leading,
  });

  final String label;
  final IconData? icon;

  /// Shown in place of [icon], such as a logo.
  final Widget? leading;
  final Color color;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading ??
                (icon == null ? null : Icon(icon, size: 18, color: color))
            case final lead?) ...[
          lead,
          const SizedBox(width: Spacing.sm),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: context.type.label.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
