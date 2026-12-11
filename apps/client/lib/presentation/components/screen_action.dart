import 'package:flutter/widgets.dart';

import 'menu.dart';

/// An action at the end of a page's header: a button, or with [menu] a
/// button opening a menu. Data rather than a widget, so the phone's own top
/// bar can show it too.
@immutable
class ScreenAction {
  const ScreenAction({
    required this.label,
    this.icon,
    this.onPressed,
    this.menu,
    this.prominent = false,
  });

  /// Its name: the button's text, or what reads out for an [icon].
  final String label;

  /// Shown instead of [label] when given, unless [prominent].
  final IconData? icon;

  /// Disabled when null, unless it has a [menu].
  final VoidCallback? onPressed;

  /// The entries of the menu it opens, instead of [onPressed].
  final List<MenuItem>? menu;

  /// The page's main action, such as Save: a filled button.
  final bool prominent;
}
