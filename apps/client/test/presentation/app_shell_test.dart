import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/components/navigation.dart';
import 'package:memuki/presentation/decks/decks_screen.dart';
import 'package:memuki/presentation/developer/developer_screen.dart';
import 'package:memuki/presentation/developer/developer_tools_provider.dart';
import 'package:memuki/presentation/home/home_screen.dart';
import 'package:memuki/presentation/settings/review_shortcuts.dart';
import 'package:memuki/presentation/settings/settings_screen.dart';
import 'package:memuki/presentation/settings/sync_account_sections.dart';
import 'package:memuki/presentation/shell/native_tab_bar.dart';
import 'package:memuki/sync/sync_account.dart';
import 'package:memuki/sync/sync_api.dart';
import 'package:memuki/sync/sync_engine.dart';

import '../helpers/pump_app.dart';

void main() {
  phoneTests();

  group('AppShell layout', () {
    testWidgets('compact window uses a bottom navigation bar', (tester) async {
      await tester.pumpApp(size: const Size(400, 800));

      expect(find.byType(NavBar), findsOneWidget);
      expect(find.byType(NavRail), findsNothing);
    });

    testWidgets('medium window uses a collapsed navigation rail', (
      tester,
    ) async {
      await tester.pumpApp(size: const Size(700, 800));

      final rail = tester.widget<NavRail>(find.byType(NavRail));
      expect(rail.extended, isFalse);
      expect(find.byType(NavBar), findsNothing);
    });

    testWidgets('expanded window uses an extended navigation rail', (
      tester,
    ) async {
      await tester.pumpApp(size: const Size(1280, 800));

      final rail = tester.widget<NavRail>(find.byType(NavRail));
      expect(rail.extended, isTrue);
      expect(find.text('Memuki'), findsOneWidget);
    });

    testWidgets('layout adapts when the window is resized', (tester) async {
      await tester.pumpApp(size: const Size(1280, 800));
      expect(find.byType(NavRail), findsOneWidget);

      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpAndSettle();
      expect(find.byType(NavBar), findsOneWidget);
      expect(find.byType(NavRail), findsNothing);
    });
  });

  testWidgets('navigates between top-level destinations', (tester) async {
    await tester.pumpApp();
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.text('Decks'));
    await tester.pumpAndSettle();
    expect(find.byType(DecksScreen), findsOneWidget);

    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.tap(find.text('Home').first);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // Unmounted, so the database's streams close before the test does.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}

/// Sync in a fixed [status], counting syncs asked for.
class _Engine extends SyncEngine {
  _Engine(this.status);

  final SyncStatus status;
  var syncs = 0;

  @override
  SyncStatus build() => status;

  @override
  Future<void> syncNow() async => syncs++;
}

/// Signed in, without a server.
class _SignedIn extends SyncAccountNotifier {
  @override
  SyncAccount? build() => SyncAccount(
    server: defaultSyncServer,
    accountId: 'account',
    deviceId: 'device',
    method: 'Dex',
    signedInAt: DateTime(2026, 12, 10),
  );
}

void phoneTests() {
  group('on a phone', () {
    late List<MethodCall> calls;

    setUp(() {
      NativeTabBar.supported = true;
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('memuki/topbar'),
            (_) async => null,
          );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('memuki/tabs'), (
            call,
          ) async {
            calls.add(call);
            return null;
          });
    });
    tearDown(() {
      NativeTabBar.supported = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('memuki/topbar'), null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('memuki/tabs'), null);
    });

    Map<dynamic, dynamic> shown() =>
        calls.lastWhere((c) => c.method == 'show').arguments as Map;

    Future<_Engine> pump(
      WidgetTester tester, [
      SyncStatus status = const SyncStatus(),
    ]) async {
      final engine = _Engine(status);
      await tester.pumpApp(
        size: const Size(400, 800),
        overrides: [
          developerToolsProvider.overrideWithValue(true),
          syncAccountProvider.overrideWith(_SignedIn.new),
          syncEngineProvider.overrideWith(() => engine),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
      return engine;
    }

    testWidgets("uses the phone's own tab bar, with five tabs at most", (
      tester,
    ) async {
      await pump(tester);
      expect(find.byType(NavBar), findsNothing);
      expect((shown()['tabs'] as List).map((t) => (t as Map)['icon']), [
        'home',
        'decks',
        'browse',
        'stats',
        'settings',
      ]);
    });

    testWidgets("marks Settings when sync can't continue, not while syncing", (
      tester,
    ) async {
      await pump(
        tester,
        const SyncStatus(error: SyncProtocolMismatch(serverOlder: true)),
      );
      expect((shown()['tabs'] as List).last, containsPair('badge', '!'));
      // Without the rail, Home says what's wrong.
      expect(find.text('Sync unavailable'), findsOneWidget);
    });

    testWidgets('no badge while syncing; a pill says what moves', (
      tester,
    ) async {
      // The pill's spinner would keep the app from settling.
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pump(
        tester,
        const SyncStatus(
          running: true,
          outgoing: true,
          phase: SyncPhase.downloading,
          done: 2,
          total: 5,
        ),
      );
      expect((shown()['tabs'] as List).last, isNot(contains('badge')));
      expect(find.byType(SyncProgressPill), findsOneWidget);
      expect(find.text('Downloading 2 / 5'), findsOneWidget);
    });

    testWidgets('a wrong clock warns on Home', (tester) async {
      await pump(tester, const SyncStatus(clockOffset: Duration(hours: 2)));
      expect(find.byType(SyncTroubleRow), findsOneWidget);
      expect((shown()['tabs'] as List).last, containsPair('badge', '!'));
    });

    testWidgets('pulling Home down syncs', (tester) async {
      final engine = await pump(tester);
      await tester.fling(
        find.byType(ListView).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(engine.syncs, 1);
    });

    testWidgets("Back on another tab goes Home, and the bar's taps switch", (
      tester,
    ) async {
      await pump(tester);
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'memuki/tabs',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('select', 1),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.byType(DecksScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('Settings opens Developer from a row', (tester) async {
      showShortcutKeys = false;
      addTearDown(() => showShortcutKeys = true);
      await pump(tester);
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'memuki/tabs',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('select', 4),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('Shortcuts'), findsNothing);

      await tester.ensureVisible(find.text('Developer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Developer'));
      await tester.pumpAndSettle();
      expect(find.byType(DeveloperScreen), findsOneWidget);
      // Settings stays selected for it.
      expect(shown()['selected'], 4);
    });
  });
}
