import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/settings/review_shortcuts.dart';
import 'package:memuki/presentation/shell/native_tab_bar.dart';

/// Runs the rest of the test as on a phone: the platform's tab bar (its
/// channel answered, and quiet) and no keyboard hints. Pair with a window
/// under 600 wide.
void onPhone() {
  NativeTabBar.supported = true;
  showShortcutKeys = false;
  const channel = MethodChannel('memuki/tabs');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(channel, (_) async => null);
  addTearDown(() {
    NativeTabBar.supported = false;
    showShortcutKeys = true;
    messenger.setMockMethodCallHandler(channel, null);
  });
}
