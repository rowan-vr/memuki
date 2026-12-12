import 'package:flutter/material.dart';

import '../shell/native_tab_bar.dart';
import '../shell/native_top_bar.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../theme/radii.dart';
import '../theme/spacing.dart';
import 'buttons.dart';
import 'icons.dart';
import 'menu.dart';
import 'pressable.dart';
import 'screen_action.dart';

export 'screen_action.dart';

/// A page of the app: a [PageHeader] above the [body] on the desk, or on a
/// phone the phone's own top bar (see [NativeTopBar]).
class Screen extends StatelessWidget {
  const Screen({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.onClose,
    this.maxWidth,
    this.scrollsUnderBars = false,
  });

  final String title;
  final Widget body;

  /// Whether [body] scrolls under the phone's own bars, keeping its content
  /// clear of them with [pagePadding]. Otherwise it is kept out from under
  /// them.
  final bool scrollsUnderBars;

  /// A short note beside the title, such as "Unsaved changes".
  final String? subtitle;

  /// Centers the header at this width, to line up with a body laid out in a
  /// [PageWidth] of the same width. Null leaves the header full width.
  final double? maxWidth;

  /// Shows a close button in place of the back button, for a page shown
  /// beside other content rather than over it.
  final VoidCallback? onClose;

  /// At the end of the header.
  final List<ScreenAction> actions;

  @override
  Widget build(BuildContext context) {
    if (NativeTabBar.isPhone(context)) {
      final onClose = this.onClose;
      final canGoBack =
          onClose != null ||
          (ModalRoute.of(context)?.impliesAppBarDismissal ?? false);
      return Scaffold(
        backgroundColor: context.colors.background,
        body: NativeTopBar(
          scrollsUnder: scrollsUnderBars,
          spec: TopBarSpec(
            title: title,
            subtitle: subtitle,
            actions: actions,
            close: onClose != null,
            onBack: !canGoBack
                ? null
                : onClose ?? () => Navigator.of(context).maybePop(),
          ),
          child: scrollsUnderBars
              ? body
              : SafeArea(left: false, right: false, child: body),
        ),
      );
    }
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
                  subtitle: subtitle,
                  actions: actions,
                  onClose: onClose,
                ),
              ),
            )
          else
            PageHeader(
              title: title,
              subtitle: subtitle,
              actions: actions,
              onClose: onClose,
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// [padding] around a page's scrolling content, and on a phone the bars'
/// height above and below it, so it starts and ends clear of them while
/// scrolling under them: for a [Screen] that [Screen.scrollsUnderBars].
EdgeInsets pagePadding(
  BuildContext context, [
  EdgeInsets padding = const EdgeInsets.all(Spacing.lg),
]) {
  if (!NativeTabBar.isPhone(context)) return padding;
  final bars = MediaQuery.paddingOf(context);
  return padding + EdgeInsets.only(top: bars.top, bottom: bars.bottom);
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
    this.subtitle,
    this.actions = const [],
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final List<ScreenAction> actions;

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
            if (subtitle case final subtitle?)
              Text(
                subtitle,
                style: context.type.label.copyWith(
                  color: context.colors.textMuted,
                ),
              ),
            for (final action in actions) ...[
              const SizedBox(width: Spacing.xs),
              _ActionButton(action),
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

/// A [ScreenAction] in a [PageHeader].
class _ActionButton extends StatelessWidget {
  const _ActionButton(this.action);

  final ScreenAction action;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    if (action.menu case final menu?) {
      return Menu(
        items: menu,
        builder: (context, toggle) => IconAction(
          icon: MemukiIcons.more,
          semanticLabel: action.label,
          onPressed: toggle,
        ),
      );
    }
    if (action.icon case final icon? when !action.prominent) {
      return IconAction(
        icon: icon,
        semanticLabel: action.label,
        onPressed: action.onPressed,
      );
    }
    return Button(
      label: action.label,
      icon: action.icon,
      kind: action.prominent ? ButtonKind.primary : ButtonKind.secondary,
      onPressed: action.onPressed,
    );
  }
}
