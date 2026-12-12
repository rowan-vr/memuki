import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/l10n/generated/app_localizations.dart';
import 'package:memuki/presentation/components/dialogs.dart';
import 'package:memuki/presentation/components/icons.dart';
import 'package:memuki/presentation/components/menu.dart';
import 'package:memuki/presentation/components/segmented_choice.dart';
import 'package:memuki/presentation/shell/native_dialogs.dart';
import 'package:memuki/presentation/theme/app_theme.dart';

import '../../helpers/phone.dart';

const _channel = MethodChannel('memuki/dialogs');

/// What Flutter sent native on the channel; "alert" is answered with
/// [answer], as the platform's alert does when a button is tapped.
List<MethodCall> _listen([Map<String, Object?>? answer]) {
  final calls = <MethodCall>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return call.method == 'alert' ? answer : null;
      });
  return calls;
}

/// Pumps a phone-sized app and gives a context inside it.
Future<BuildContext> _phone(WidgetTester tester, [Widget? child]) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (c) {
            context = c;
            return child ?? const SizedBox();
          },
        ),
      ),
    ),
  );
  return context;
}

/// Runs [future] to its end, through the channel's answer.
Future<T> _settle<T>(WidgetTester tester, Future<T> future) async {
  late T result;
  var done = false;
  unawaited(
    future.then((value) {
      result = value;
      done = true;
    }),
  );
  await tester.pump();
  expect(done, isTrue);
  return result;
}

/// Sends "picked" from native, as the platform's menu does on a tap.
Future<void> _pick(WidgetTester tester, int token, int index) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    _channel.name,
    _channel.codec.encodeMethodCall(MethodCall('picked', [token, index])),
    (_) {},
  );
  await tester.pump();
}

Map<String, Object?> _args(MethodCall call) =>
    (call.arguments as Map).cast<String, Object?>();

List<Map<String, Object?>> _list(Object? value) => [
  for (final e in value! as List) (e as Map).cast<String, Object?>(),
];

void main() {
  setUp(onPhone);

  group('alerts', () {
    testWidgets('confirm asks with Cancel and the main button', (tester) async {
      final calls = _listen({'action': 1, 'text': ''});
      final context = await _phone(tester);

      final confirmed = await _settle(
        tester,
        confirm(context, title: 'Delete?', message: 'Gone.', confirm: 'Delete'),
      );

      expect(confirmed, isTrue);
      final args = _args(calls.single);
      expect(calls.single.method, 'alert');
      expect(args['title'], 'Delete?');
      expect(args['message'], 'Gone.');
      expect(args['sheet'], isFalse);
      expect(args['dark'], isFalse);
      expect(args['accent'], isA<int>());
      expect(_list(args['actions']), [
        {'label': 'Cancel', 'style': 'cancel', 'enabled': true},
        {'label': 'Delete', 'style': 'preferred', 'enabled': true},
      ]);
    });

    testWidgets('confirm is not confirmed when dismissed', (tester) async {
      _listen();
      final context = await _phone(tester);

      expect(
        await _settle(
          tester,
          confirm(context, title: 'T', message: 'M', confirm: 'OK'),
        ),
        isFalse,
      );
    });

    testWidgets('confirmOr tells the alternative from the main button', (
      tester,
    ) async {
      final calls = _listen({'action': 1, 'text': ''});
      final context = await _phone(tester);

      Future<bool?> ask() => confirmOr(
        context,
        title: 'Delete all?',
        message: 'Everything goes.',
        warning: 'No undo.',
        confirm: 'Back up first',
        alternative: 'Delete',
        alternativeDestructive: true,
      );

      expect(await _settle(tester, ask()), isFalse);
      final args = _args(calls.single);
      expect(args['message'], 'Everything goes.\n\nNo undo.');
      expect(_list(args['actions'])[1]['style'], 'destructive');

      _listen({'action': 2, 'text': ''});
      expect(await _settle(tester, ask()), isTrue);
      _listen();
      expect(await _settle(tester, ask()), isNull);
    });

    testWidgets('promptName answers with the name, trimmed', (tester) async {
      final calls = _listen({'action': 1, 'text': '  Words '});
      final context = await _phone(tester);

      Future<String?> ask() => promptName(
        context,
        title: 'Rename',
        label: 'Name',
        confirm: 'Save',
        initial: 'Vocab',
      );

      expect(await _settle(tester, ask()), 'Words');
      expect(_args(calls.single)['field'], {'label': 'Name', 'text': 'Vocab'});

      _listen({'action': 1, 'text': '   '});
      expect(await _settle(tester, ask()), isNull);
      _listen({'action': 0, 'text': 'Words'});
      expect(await _settle(tester, ask()), isNull);
    });

    testWidgets('choose shows an action sheet of the choices', (tester) async {
      final calls = _listen({'action': 1, 'text': ''});
      final context = await _phone(tester);

      Future<Choice<int>?> ask() => choose(
        context,
        title: 'Pick',
        choices: const [Choice(1, 'One', enabled: false), Choice(2, 'Two')],
      );

      expect((await _settle(tester, ask()))?.value, 2);
      final args = _args(calls.single);
      expect(args['sheet'], isTrue);
      expect(_list(args['actions']), [
        {'label': 'One', 'style': 'normal', 'enabled': false},
        {'label': 'Two', 'style': 'normal', 'enabled': true},
        {'label': 'Cancel', 'style': 'cancel', 'enabled': true},
      ]);

      // Cancel is after the choices.
      _listen({'action': 2, 'text': ''});
      expect(await _settle(tester, ask()), isNull);
      _listen();
      expect(await _settle(tester, ask()), isNull);
    });

    testWidgets('progress shows and updates an alert, and dismiss closes it', (
      tester,
    ) async {
      final calls = _listen();
      final context = await _phone(tester);

      NativeDialogs.progress(context, 'Backing up', 'Notes', 0.5);
      NativeDialogs.progress(context, 'Backing up', 'Media');
      NativeDialogs.dismiss();
      await tester.pump();

      expect(calls.map((c) => c.method), ['progress', 'progress', 'dismiss']);
      expect(_args(calls[0])['fraction'], 0.5);
      expect(_args(calls[1]).containsKey('fraction'), isFalse);
      expect(_args(calls[1])['message'], 'Media');
    });
  });

  group('menus', () {
    testWidgets('a menu opens from its control, and runs the entry picked', (
      tester,
    ) async {
      final calls = _listen();
      var renamed = 0;
      await _phone(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 10, top: 20),
            child: Menu(
              items: [
                const MenuItem.heading('Deck'),
                MenuItem(
                  label: 'Rename',
                  icon: MemukiIcons.edit,
                  description: 'Give it a new name',
                  selected: true,
                  onPressed: () => renamed++,
                ),
                const MenuItem.separator(),
                const MenuItem(
                  label: 'Delete',
                  destructive: true,
                  onPressed: null,
                ),
              ],
              builder: (context, toggle) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: toggle,
                child: const SizedBox(width: 40, height: 30),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(GestureDetector));
      await tester.pump();

      final args = _args(calls.single);
      expect(calls.single.method, 'menu');
      expect(args['rect'], [10.0, 20.0, 40.0, 30.0]);
      expect(_list(args['items']), [
        {'heading': 'Deck'},
        {
          'id': 1,
          'label': 'Rename',
          'description': 'Give it a new name',
          'icon': 'edit',
          'enabled': true,
          'selected': true,
          'destructive': false,
        },
        {'separator': true},
        {
          'id': 3,
          'label': 'Delete',
          'enabled': false,
          'selected': false,
          'destructive': true,
        },
      ]);
      // No Flutter menu.
      expect(find.text('Rename'), findsNothing);

      final token = args['token']! as int;
      await _pick(tester, token, 1);
      expect(renamed, 1);
      // A menu runs one entry; an old one's picks are ignored.
      await _pick(tester, token, 1);
      await _pick(tester, token - 1, 1);
      expect(renamed, 1);
    });

    testWidgets('showMenuAt opens a menu at the point', (tester) async {
      final calls = _listen();
      final context = await _phone(tester);

      showMenuAt(context, const Offset(5, 6), [
        MenuItem(label: 'Browse', onPressed: () {}),
      ]);
      await tester.pump();

      expect(_args(calls.single)['rect'], [5.0, 6.0, 0.0, 0.0]);
    });
  });
}
