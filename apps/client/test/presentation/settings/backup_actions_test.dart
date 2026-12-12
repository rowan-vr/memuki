import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/l10n/generated/app_localizations.dart';
import 'package:memuki/presentation/settings/backup_actions.dart';
import 'package:memuki/presentation/theme/app_theme.dart';
import 'package:memuki/services/backup_service.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/providers.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../../helpers/media_fakes.dart';
import '../../helpers/phone.dart';
import '../../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late Directory temp;
  late Directory support;
  late String folder;
  late List<void Function(String)> restarts;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = MemukiDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    await Repositories(db).seedCollection().then((c) => c.addNote('犬'));
    temp = Directory.systemTemp.createTempSync('memuki_backup_ui');
    support = Directory(p.join(temp.path, 'support'))..createSync();
    folder = (Directory(p.join(temp.path, 'out'))..createSync()).path;
    PathProviderPlatform.instance = FakePathProvider(support);
    restarts = [];
  });

  tearDown(() async {
    await db.close();
    temp.deleteSync(recursive: true);
  });

  void picks({String? file, String? directory}) =>
      FilePickerPlatform.instance = FakeFilePicker([
        if (file != null) FakeFile(p.basename(file), const [], path: file),
      ], directory: directory);

  Future<void> pump(WidgetTester tester, {double width = 900}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget action(
      String label,
      Future<void> Function(BuildContext, WidgetRef) run,
    ) => Consumer(
      builder: (context, ref, _) =>
          TextButton(onPressed: () => run(context, ref), child: Text(label)),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          restartProvider.overrideWithValue((change) async {
            restarts.add(change);
          }),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Column(
              children: [
                action('back up', backUp),
                action('restore', restoreBackup),
                action('delete', confirmDeleteAll),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Pumps until [finder] matches, letting file and isolate work run.
  Future<Finder> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 500 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(finder, findsWidgets);
    return finder;
  }

  /// Lets pending file work finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap((await waitFor(tester, find.text(label))).last);
    await tester.pump();
  }

  /// A backup of [db] in the temp folder.
  Future<String> backupFile(WidgetTester tester) async {
    final path = p.join(temp.path, 'saved.$backupExtension');
    await tester.runAsync(
      () => createBackup(
        db,
        mediaRoot: p.join(support.path, 'media'),
        target: path,
      ),
    );
    return path;
  }

  testWidgets('backs up into the picked folder and says what it holds', (
    tester,
  ) async {
    picks(directory: folder);
    await pump(tester);
    await tap(tester, 'back up');
    await waitFor(tester, find.text('Backup saved'));
    expect(find.textContaining('over 1 collection'), findsOneWidget);
    final saved = Directory(folder).listSync().single.path;
    expect(saved, endsWith('.$backupExtension'));
    expect(find.text(p.basename(saved)), findsOneWidget);
    await tap(tester, 'Finish');
    expect(find.text('Backup saved'), findsNothing);
  });

  /// What Flutter asks the phone's own dialogs for.
  List<MethodCall> nativeDialogs(WidgetTester tester) {
    onPhone();
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('memuki/dialogs'),
      (call) async {
        calls.add(call);
        return null;
      },
    );
    return calls;
  }

  testWidgets('on a phone, the progress is a native alert, closed when done', (
    tester,
  ) async {
    final calls = nativeDialogs(tester);
    picks(directory: folder);
    await pump(tester, width: 400);
    await tap(tester, 'back up');
    await waitFor(tester, find.text('Backup saved'));

    final methods = calls.map((c) => c.method).toList();
    expect(methods.first, 'progress');
    expect(methods.last, 'dismiss');
    expect(
      (calls.first.arguments as Map)['title'],
      'Backing up and checking the backup…',
    );
  });

  testWidgets('on a phone, a failure closes the progress and says why', (
    tester,
  ) async {
    final calls = nativeDialogs(tester);
    final bad = File(p.join(temp.path, 'bad.$backupExtension'))
      ..writeAsStringSync('nope');
    picks(file: bad.path);
    await pump(tester, width: 400);
    await tap(tester, 'restore');
    await waitFor(tester, find.text('Not a Memuki backup'));
    expect(calls.map((c) => c.method), contains('dismiss'));
  });

  testWidgets('does nothing when no folder is picked', (tester) async {
    picks();
    await pump(tester);
    await tap(tester, 'back up');
    await tester.pumpAndSettle();
    expect(find.text('Backup saved'), findsNothing);
  });

  testWidgets('restores after confirming, by restarting', (tester) async {
    await pump(tester);
    picks(file: await backupFile(tester));
    await tap(tester, 'restore');
    await waitFor(tester, find.text('Restore this backup?'));
    expect(find.textContaining('1 notes'), findsOneWidget);
    await tap(tester, 'Restore');
    await settle(tester);
    expect(restarts, hasLength(1));
    expect(
      File(p.join(support.path, 'restore-pending', 'ready')).existsSync(),
      isTrue,
    );
  });

  testWidgets('drops the staged backup when cancelled', (tester) async {
    await pump(tester);
    picks(file: await backupFile(tester));
    await tap(tester, 'restore');
    await tap(tester, 'Cancel');
    await settle(tester);
    expect(restarts, isEmpty);
    expect(
      Directory(p.join(support.path, 'restore-pending')).existsSync(),
      isFalse,
    );
  });

  testWidgets('says why a file cannot be restored', (tester) async {
    final bad = File(p.join(temp.path, 'bad.$backupExtension'))
      ..writeAsStringSync('nope');
    picks(file: bad.path);
    await pump(tester);
    await tap(tester, 'restore');
    await waitFor(tester, find.text("That didn't work"));
    expect(find.text('Not a Memuki backup'), findsOneWidget);
    expect(restarts, isEmpty);
  });

  testWidgets('deletes without a backup', (tester) async {
    await pump(tester);
    await tap(tester, 'delete');
    expect(find.text('Delete all local data?'), findsOneWidget);
    await tap(tester, 'Delete without backup');
    await tester.pumpAndSettle();
    expect(restarts, [deleteAllData]);
  });

  testWidgets('backs up first, then deletes', (tester) async {
    picks(directory: folder);
    await pump(tester);
    await tap(tester, 'delete');
    await tap(tester, 'Back up first');
    await waitFor(tester, find.text('Backup saved'));
    expect(restarts, isEmpty);
    await tap(tester, 'Finish');
    await tester.pumpAndSettle();
    expect(restarts, [deleteAllData]);
    expect(Directory(folder).listSync(), hasLength(1));
  });

  testWidgets('does not delete when the backup is not made', (tester) async {
    picks();
    await pump(tester);
    await tap(tester, 'delete');
    await tap(tester, 'Back up first');
    await tester.pumpAndSettle();
    expect(restarts, isEmpty);
  });
}
