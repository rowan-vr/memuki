import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/settings/review_shortcuts.dart';
import 'package:memuki/presentation/shell/native_tab_bar.dart';

/// Runs the rest of the test as on a phone: the platform's tab and top bars,
/// dialogs and menus (their channels answered, and quiet) and no keyboard hints. Pair with a window
/// under 600 wide.
void onPhone() {
  NativeTabBar.supported = true;
  showShortcutKeys = false;
  const channels = [
    MethodChannel('memuki/tabs'),
    MethodChannel('memuki/topbar'),
    MethodChannel('memuki/dialogs'),
  ];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final channel in channels) {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
  }
  addTearDown(() {
    NativeTabBar.supported = false;
    showShortcutKeys = true;
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
}
