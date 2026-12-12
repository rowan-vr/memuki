import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../components/menu.dart' show MenuItem;
import '../theme/app_theme.dart';
import 'native_tab_bar.dart';
import 'native_top_bar.dart' show nativeIconName;

/// How a button of a [NativeDialogs.alert] looks.
enum AlertStyle { cancel, normal, destructive, preferred }

/// A button of a [NativeDialogs.alert].
typedef AlertAction = ({String label, AlertStyle style, bool enabled});

/// The phone's own alerts, action sheets and menus (UIAlertController and
/// UIMenu on iOS, Compose AlertDialog and DropdownMenu on Android), over the
/// "memuki/dialogs" channel. Used where [use] is true; elsewhere the
/// helpers in dialogs.dart and menu.dart draw their own.
///
/// "alert" answers with the button tapped and the field's text. "menu"
/// answers at once; native sends "picked" with the menu's token and the
/// entry when one is tapped, and nothing when the menu just closes.
/// "progress" shows or updates an alert without buttons, "dismiss" closes it.
abstract final class NativeDialogs {
  static const _channel = MethodChannel('memuki/dialogs');

  /// The open menu's entries, by token.
  static var _menuToken = 0;
  static List<MenuItem> _menuItems = const [];

  static bool use(BuildContext context) => NativeTabBar.isPhone(context);

  static Map<String, Object?> _theme(BuildContext context) {
    final colors = context.colors;
    return {
      'dark': colors.brightness == Brightness.dark,
      'accent': colors.accent.base.toARGB32(),
      'surface': colors.surface.toARGB32(),
      'text': colors.text.toARGB32(),
      'textMuted': colors.textMuted.toARGB32(),
      'border': colors.border.toARGB32(),
      'danger': colors.danger.toARGB32(),
    };
  }

  /// Shows an alert, or an action sheet with [sheet], with [actions], and
  /// a text field when [field] is given, its label and starting text.
  /// Completes with the index of the button tapped, null when dismissed,
  /// and the field's text, trimmed. The [AlertStyle.preferred] button waits
  /// while the field is empty.
  static Future<(int?, String)> alert(
    BuildContext context, {
    required String title,
    String? message,
    required List<AlertAction> actions,
    (String, String)? field,
    bool sheet = false,
  }) async {
    final answer = await _channel.invokeMapMethod<String, Object?>('alert', {
      ..._theme(context),
      'title': title,
      'message': ?message,
      'sheet': sheet,
      'actions': [
        for (final a in actions)
          {'label': a.label, 'style': a.style.name, 'enabled': a.enabled},
      ],
      if (field case (final label, final text))
        'field': {'label': label, 'text': text},
    });
    return (
      answer?['action'] as int?,
      (answer?['text'] as String? ?? '').trim(),
    );
  }

  /// Opens a menu of [items] from [anchor], in global coordinates.
  static void menu(BuildContext context, Rect anchor, List<MenuItem> items) {
    _channel.setMethodCallHandler(_handle);
    _menuItems = items;
    _channel.invokeMethod<void>('menu', {
      ..._theme(context),
      'token': ++_menuToken,
      'rect': [anchor.left, anchor.top, anchor.width, anchor.height],
      'items': [
        for (final (i, item) in items.indexed)
          if (item.isSeparator)
            {'separator': true}
          else if (item.isHeading)
            {'heading': item.label}
          else
            {
              'id': i,
              'label': item.label,
              'description': ?item.description,
              'icon': ?nativeIconName(item.icon),
              'enabled': item.onPressed != null,
              'selected': item.selected,
              'destructive': item.destructive,
            },
      ],
    });
  }

  /// Shows an alert without buttons, or updates the one shown, with
  /// [title] over [message], and a bar at [fraction] when given.
  static void progress(
    BuildContext context,
    String title,
    String message, [
    double? fraction,
  ]) => _channel.invokeMethod<void>('progress', {
    ..._theme(context),
    'title': title,
    'message': message,
    'fraction': ?fraction,
  });

  static void dismiss() => _channel.invokeMethod<void>('dismiss');

  static Future<void> _handle(MethodCall call) async {
    if (call.method != 'picked') return;
    final [token, index] = (call.arguments as List).cast<int>();
    if (token != _menuToken) return;
    final items = _menuItems;
    _menuItems = const [];
    if (index < items.length) items[index].onPressed?.call();
  }
}
