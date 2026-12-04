import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'icons.dart';
import 'pressable.dart';

/// A page of the app: a [PageHeader] above the [body] on the desk.
class Screen extends StatelessWidget {
  const Screen({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.onClose,
    this.maxWidth,
  });

  final String title;
  final Widget body;

  /// Centers the header at this width, to line up with a body laid out in a
  /// [PageWidth] of the same width. Null leaves the header full width.
  final double? maxWidth;

  /// Shows a close button in place of the back button, for a page shown
  /// beside other content rather than over it.
  final VoidCallback? onClose;

  /// Shown at the end of the header, such as [IconAction]s.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (maxWidth case final maxWidth?)
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                // The header pads its title inside itself, the body outside
                // its PageWidth, so widen by that gutter to line them up.
                constraints: BoxConstraints(
                  maxWidth:
                      MediaQuery.textScalerOf(context).scale(maxWidth) +
                      2 * Spacing.lg,
                ),
                child: PageHeader(
                  title: title,
                  actions: actions,
                  onClose: onClose,
                ),
              ),
            )
          else
            PageHeader(title: title, actions: actions, onClose: onClose),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Centers a page's content in the space beside the navigation, no wider
/// than [maxWidth] (wider at a large text size), so spare room on a wide
/// window falls evenly on both sides. Narrower windows fill the width.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.maxWidth, required this.child});

  /// For pages of rows and forms: Home, Decks, Settings and its pages.
  static const double standard = 800;

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.textScalerOf(context).scale(maxWidth),
        ),
        child: child,
      ),
    );
  }
}

/// The top of a page: its title, a back button when there is a page to go
/// back to, and [actions].
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.onClose,
  });

  final String title;
  final List<Widget> actions;

  /// Shows a close button in place of the back button when given.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final onClose = this.onClose;
    final canGoBack =
        onClose == null &&
        (ModalRoute.of(context)?.impliesAppBarDismissal ?? false);
    final leading = onClose != null || canGoBack;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          leading ? Spacing.sm : Spacing.lg,
          // Beside other content, the header lines up with that content's
          // toolbar rather than starting a page of its own.
          onClose == null ? Spacing.md : Spacing.sm,
          Spacing.md,
          Spacing.xs,
        ),
        child: Row(
          children: [
            if (leading) ...[
              IconAction(
                icon: onClose == null ? MemukiIcons.back : MemukiIcons.close,
                semanticLabel: onClose == null
                    ? MaterialLocalizations.of(context).backButtonTooltip
                    : MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: onClose ?? () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: Spacing.xs),
            ],
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.title,
                ),
              ),
            ),
            for (final action in actions) ...[
              const SizedBox(width: Spacing.xs),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

/// A button showing only an icon, such as in a [PageHeader]. [semanticLabel]
/// names it for screen readers.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(Radii.sm);
    return Pressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      borderRadius: radius,
      builder: (context, state) => AnimatedContainer(
        duration: Motion.quick,
        width: MediaQuery.textScalerOf(context).scale(40),
        height: MediaQuery.textScalerOf(context).scale(40),
        decoration: BoxDecoration(
          color: state.pressed
              ? colors.border
              : state.hovered
              ? colors.surfaceSunken
              : null,
          borderRadius: radius,
        ),
        child: Icon(
          icon,
          size: 22,
          color: state.enabled ? colors.text : colors.textFaint,
        ),
      ),
    );
  }
}
