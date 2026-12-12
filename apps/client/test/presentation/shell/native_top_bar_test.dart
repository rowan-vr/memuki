import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/l10n/generated/app_localizations.dart';
import 'package:memuki/presentation/components/icons.dart';
import 'package:memuki/presentation/components/menu.dart';
import 'package:memuki/presentation/components/screen.dart';
import 'package:memuki/presentation/shell/native_tab_bar.dart';
import 'package:memuki/presentation/shell/native_top_bar.dart';
import 'package:memuki/presentation/theme/app_theme.dart';

import '../../helpers/phone.dart';

const _channel = MethodChannel('memuki/topbar');

/// What Flutter sent native on the channel.
List<MethodCall> _listen() {
  final calls = <MethodCall>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return null;
      });
  return calls;
}

/// Sends [method] from native, as the platform's top bar does.
Future<void> _fromNative(
  WidgetTester tester,
  String method, [
  Object? arguments,
]) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _channel.name,
    _channel.codec.encodeMethodCall(MethodCall(method, arguments)),
    (_) {},
  );
  await tester.pumpAndSettle();
}

final _root = GlobalKey<NavigatorState>();

/// Pumps an app showing [home], phone-sized unless [width] says otherwise.
Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  double width = 400,
}) async {
  tester.view
    ..physicalSize = Size(width, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final pages = CoveringPages(_root);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [coveringPagesProvider.overrideWithValue(pages)],
      child: MaterialApp(
        navigatorKey: _root,
        navigatorObservers: [pages],
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => NativeTopBarInset(child: child!),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _push(WidgetTester tester, Widget page) async {
  _root.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
  await tester.pumpAndSettle();
}

Map<String, Object?> _lastShow(List<MethodCall> calls) =>
    (calls.lastWhere((c) => c.method == 'show').arguments as Map)
        .cast<String, Object?>();

/// A page that scrolls under the bars when [under], with a long list.
Widget _list({bool under = true}) => Screen(
  title: 'Stats',
  scrollsUnderBars: under,
  body: ListView(
    children: [
      for (var i = 0; i < 50; i++) SizedBox(height: 50, child: Text('$i')),
    ],
  ),
);

void main() {
  setUp(onPhone);
  // The bars are app-wide: each test leaves them hidden and flat.
  tearDown(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(const MethodCall('inset', 0)),
      (_) {},
    );
  });

  testWidgets('a page puts its title, back button and actions in the bar', (
    tester,
  ) async {
    final calls = _listen();
    await _pump(tester, const Screen(title: 'Home', body: SizedBox()));
    expect(_lastShow(calls)['title'], 'Home');
    expect(_lastShow(calls)['back'], isFalse);

    await _push(
      tester,
      Screen(
        title: 'Deck',
        body: const SizedBox(),
        subtitle: 'Unsaved changes',
        actions: [
          ScreenAction(label: 'Add', icon: MemukiIcons.add, onPressed: () {}),
          const ScreenAction(label: 'Save', prominent: true),
          ScreenAction(
            label: 'More',
            menu: [
              MenuItem(
                label: 'Rename',
                icon: MemukiIcons.edit,
                onPressed: () {},
              ),
              const MenuItem.separator(),
              const MenuItem.heading('Danger'),
              MenuItem(label: 'Delete', destructive: true, onPressed: () {}),
            ],
          ),
        ],
      ),
    );

    final show = _lastShow(calls);
    expect(show['title'], 'Deck');
    expect(show['subtitle'], 'Unsaved changes');
    expect(show['back'], isTrue);
    expect(show['close'], isFalse);
    expect(show['dark'], isFalse);
    expect(show.keys, containsAll(['accent', 'background', 'surface', 'text']));
    final actions = [
      for (final a in show['actions']! as List)
        (a as Map).cast<String, Object?>(),
    ];
    expect(actions[0], {
      'id': 0,
      'label': 'Add',
      'icon': 'add',
      'enabled': true,
      'prominent': false,
    });
    expect(actions[1]['enabled'], isFalse);
    expect(actions[1]['prominent'], isTrue);
    expect(actions[1].containsKey('icon'), isFalse);
    expect(actions[2]['icon'], 'more');
    expect(actions[2]['enabled'], isTrue);
    // Headings are left out; entries keep their place in the menu.
    expect(actions[2]['menu'], [
      {
        'id': 0,
        'label': 'Rename',
        'icon': 'edit',
        'enabled': true,
        'destructive': false,
      },
      {'separator': true},
      {'id': 3, 'label': 'Delete', 'enabled': true, 'destructive': true},
    ]);
    // No Flutter header on a phone.
    expect(find.byType(PageHeader), findsNothing);
  });

  testWidgets("native's taps run the page's actions and go back", (
    tester,
  ) async {
    final calls = _listen();
    final ran = <String>[];
    await _pump(tester, const Screen(title: 'Home', body: SizedBox()));
    await _push(
      tester,
      Screen(
        title: 'Deck',
        body: const SizedBox(),
        actions: [
          ScreenAction(label: 'Add', onPressed: () => ran.add('add')),
          ScreenAction(
            label: 'More',
            menu: [
              const MenuItem.heading('Deck'),
              MenuItem(label: 'Rename', onPressed: () => ran.add('rename')),
            ],
          ),
        ],
      ),
    );

    await _fromNative(tester, 'action', 0);
    await _fromNative(tester, 'menu', [1, 1]);
    expect(ran, ['add', 'rename']);

    await _fromNative(tester, 'back');
    expect(_lastShow(calls)['title'], 'Home');
  });

  testWidgets('pages are padded by the height native reports', (tester) async {
    _listen();
    late BuildContext page;
    await _pump(
      tester,
      Screen(
        title: 'Home',
        scrollsUnderBars: true,
        body: Builder(
          builder: (context) {
            page = context;
            return const SizedBox();
          },
        ),
      ),
    );

    await _fromNative(tester, 'inset', 96);
    expect(MediaQuery.paddingOf(page).top, 96);
    expect(pagePadding(page).top, 96 + 24);
  });

  testWidgets('a page scrolling under the bar says when content is under it', (
    tester,
  ) async {
    final calls = _listen();
    await _pump(tester, _list());

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();

    expect(
      [
        for (final c in calls)
          if (c.method == 'scrolled') c.arguments,
      ],
      [false, true, false],
    );
  });

  testWidgets('a page below the bar leaves it as it is', (tester) async {
    final calls = _listen();
    await _pump(tester, _list(under: false));

    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(
      calls.where((c) => c.method == 'scrolled' && c.arguments == true),
      isEmpty,
    );
  });

  testWidgets('the bar dims with a dialog, in step with its barrier', (
    tester,
  ) async {
    final calls = _listen();
    await _pump(tester, const Screen(title: 'Home', body: SizedBox()));

    unawaited(
      showDialog<void>(
        context: _root.currentContext!,
        builder: (_) => const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();
    final dim = calls.lastWhere((c) => c.method == 'scrim').arguments as Map;
    expect(dim['color'], isNot(0));
    expect(dim['ms'], greaterThan(0));

    _root.currentState!.pop();
    await tester.pumpAndSettle();
    expect(
      (calls.lastWhere((c) => c.method == 'scrim').arguments as Map)['color'],
      0,
    );
  });

  testWidgets('wider windows keep the Flutter header', (tester) async {
    final calls = _listen();
    await _pump(
      tester,
      const Screen(title: 'Home', body: SizedBox()),
      width: 1000,
    );

    expect(find.byType(PageHeader), findsOneWidget);
    expect(calls.where((c) => c.method == 'show'), isEmpty);
  });
}
