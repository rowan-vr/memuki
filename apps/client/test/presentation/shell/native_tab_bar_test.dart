import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/routing/router.dart';
import 'package:memuki/presentation/shell/native_tab_bar.dart';
import 'package:memuki/presentation/theme/app_theme.dart';

const _channel = MethodChannel('memuki/tabs');

/// What Flutter sent native on the channel.
List<MethodCall> _listen() {
  final calls = <MethodCall>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );
  return calls;
}

/// Sends [method] from native, as the platform's tab bar does.
Future<void> _fromNative(
  WidgetTester tester,
  String method,
  Object? arguments,
) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _channel.name,
    _channel.codec.encodeMethodCall(MethodCall(method, arguments)),
    (_) {},
  );
  await tester.pump();
}

void main() {
  group('CoveringPages', () {
    late CoveringPages pages;

    Future<void> pump(WidgetTester tester) async {
      final root = GlobalKey<NavigatorState>();
      pages = CoveringPages(root);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: root,
          navigatorObservers: [pages],
          home: const Text('shell'),
        ),
      );
    }

    NavigatorState navigator(WidgetTester tester) =>
        tester.state(find.byType(Navigator));

    testWidgets('a page over the shell covers it, until it goes', (
      tester,
    ) async {
      await pump(tester);
      expect(pages.covered.value, isFalse);

      navigator(tester)
          .push(MaterialPageRoute<void>(builder: (_) => const Text('page')));
      await tester.pumpAndSettle();
      expect(pages.covered.value, isTrue);

      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(pages.covered.value, isFalse);
    });

    testWidgets('a dialog gives its barrier colour, and covers nothing', (
      tester,
    ) async {
      await pump(tester);
      unawaited(
        showDialog<void>(
          context: tester.element(find.text('shell')),
          barrierColor: const Color(0x80000000),
          builder: (_) => const Text('dialog'),
        ),
      );
      await tester.pumpAndSettle();
      expect(pages.covered.value, isFalse);
      expect(pages.scrim.value, const Color(0x80000000));

      navigator(tester).pop();
      await tester.pumpAndSettle();
      expect(pages.scrim.value, isNull);
    });

    testWidgets('a page replaced keeps its place, and a removed one goes', (
      tester,
    ) async {
      await pump(tester);
      final first = MaterialPageRoute<void>(builder: (_) => const Text('a'));
      navigator(tester).push(first);
      await tester.pumpAndSettle();

      navigator(tester).replace(
        oldRoute: first,
        newRoute: MaterialPageRoute<void>(builder: (_) => const Text('b')),
      );
      await tester.pumpAndSettle();
      expect(pages.covered.value, isTrue);
      expect(find.text('b'), findsOneWidget);

      navigator(tester)
          .removeRoute(ModalRoute.of(tester.element(find.text('b')))!);
      await tester.pumpAndSettle();
      expect(pages.covered.value, isFalse);
    });

    testWidgets("routes on other navigators don't count", (tester) async {
      final root = GlobalKey<NavigatorState>();
      pages = CoveringPages(root);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: root,
          home: Navigator(
            observers: [pages],
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => const Text('nested')),
          ),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator).last)
          .push(MaterialPageRoute<void>(builder: (_) => const Text('deeper')));
      await tester.pumpAndSettle();
      expect(pages.covered.value, isFalse);
    });
  });

  group('NativeTabBar', () {
    late List<int> selected;
    late CoveringPages pages;

    setUp(() => pages = CoveringPages(rootNavigatorKey));

    Future<void> pump(
      WidgetTester tester, {
      int selectedIndex = 0,
      String? badge,
      EdgeInsets viewInsets = EdgeInsets.zero,
    }) async {
      selected = [];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [coveringPagesProvider.overrideWithValue(pages)],
          child: MaterialApp(
            navigatorKey: rootNavigatorKey,
            navigatorObservers: [pages],
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(viewInsets: viewInsets),
                child: NativeTabBar(
                  tabs: [
                    (icon: 'home', label: 'Home', badge: null),
                    (icon: 'settings', label: 'Settings', badge: badge),
                  ],
                  selectedIndex: selectedIndex,
                  onSelected: selected.add,
                  child: const SizedBox.expand(key: Key('page')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows the tabs, once, with the colours and badges', (
      tester,
    ) async {
      final calls = _listen();
      await pump(tester, selectedIndex: 1, badge: '!');
      await tester.pump();

      final shows = calls.where((c) => c.method == 'show').toList();
      expect(shows, hasLength(1), reason: 'an unchanged bar is sent once');
      final args = shows.single.arguments as Map;
      expect(args['tabs'], [
        {'icon': 'home', 'label': 'Home'},
        {'icon': 'settings', 'label': 'Settings', 'badge': '!'},
      ]);
      expect(args['selected'], 1);
      expect(args['dark'], isFalse);
      expect(args['scrim'], 0);
      expect(args['accent'], isA<int>());
    });

    testWidgets(
      "native's taps select, and its height is the page's bottom padding",
      (tester) async {
        _listen();
        await pump(tester);

        await _fromNative(tester, 'select', 1);
        expect(selected, [1]);

        await _fromNative(tester, 'inset', 56.0);
        // The page reaches under the bar, which is its bottom padding.
        expect(
          MediaQuery.paddingOf(tester.element(find.byKey(const Key('page')))),
          isA<EdgeInsets>().having((p) => p.bottom, 'bottom', 56),
        );
      },
    );

    testWidgets('hides while the keyboard is up', (tester) async {
      final calls = _listen();
      await pump(tester);
      expect(calls.last.method, 'show');

      await pump(tester, viewInsets: const EdgeInsets.only(bottom: 300));
      await tester.pump();
      expect(calls.last.method, 'hide');
    });

    testWidgets('hides under a page, dims under a dialog, and goes with it', (
      tester,
    ) async {
      final calls = _listen();
      await pump(tester);
      final navigator = rootNavigatorKey.currentState!;

      unawaited(
        showDialog<void>(
          context: tester.element(find.byKey(const Key('page'))),
          builder: (_) => const Text('dialog'),
        ),
      );
      await tester.pumpAndSettle();
      final dimmed = calls.lastWhere((c) => c.method == 'show');
      expect((dimmed.arguments as Map)['scrim'], isNot(0));
      navigator.pop();
      await tester.pumpAndSettle();

      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('page')),
      );
      await tester.pumpAndSettle();
      expect(calls.last.method, 'hide');
      navigator.pop();
      await tester.pumpAndSettle();
      expect(calls.last.method, 'show');

      await tester.pumpWidget(const SizedBox());
      expect(calls.last.method, 'hide');
    });
  });
}
