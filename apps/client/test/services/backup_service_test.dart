import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/services/backup_service.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/repositories/media_repository.dart';
import 'package:path/path.dart' as p;

import '../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late Directory temp;
  late String support;
  late String mediaRoot;
  late String target;

  setUp(() async {
    db = openTestDatabase();
    temp = Directory.systemTemp.createTempSync('memuki_backup');
    support = p.join(temp.path, 'support');
    mediaRoot = p.join(support, 'media');
    target = p.join(temp.path, 'test.$backupExtension');
    final seeded = await Repositories(db).seedCollection();
    await seeded.addNote('犬');
    final media = MediaRepository(
      db,
      await IoMediaStore.open(Directory(mediaRoot)),
    );
    for (var i = 0; i < 30; i++) {
      await media.addMedia(seeded.collection.id, Stream.value([i, 1, 2]));
    }
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Future<BackupSummary> backUp({void Function(BackupProgress)? onProgress}) =>
      createBackup(
        db,
        mediaRoot: mediaRoot,
        target: target,
        onProgress: onProgress,
      );

  Future<BackupSummary> stage(String zip, {int? schema}) => stageRestore(
    zip,
    support: support,
    supportedSchema: schema ?? db.schemaVersion,
  );

  List<String> entries(String zip) {
    final input = InputFileStream(zip);
    try {
      return [for (final f in ZipDecoder().decodeStream(input)) f.name];
    } finally {
      input.closeSync();
    }
  }

  /// A copy of the backup with [change] applied to its entries.
  String rewritten(void Function(Archive archive) change) {
    final input = InputFileStream(target);
    final archive = ZipDecoder().decodeStream(input);
    final copy = Archive();
    for (final f in archive) {
      copy.add(ArchiveFile.bytes(f.name, f.readBytes()!));
    }
    input.closeSync();
    change(copy);
    final out = p.join(temp.path, 'changed.$backupExtension');
    File(out).writeAsBytesSync(ZipEncoder().encode(copy));
    return out;
  }

  test('backs up, checks, and restores on the next start', () async {
    final summary = await backUp();
    expect(summary.collections, 1);
    expect(summary.notes, 1);
    expect(summary.cards, 1);
    expect(summary.mediaFiles, 30);
    expect(summary.missingMedia, 0);
    expect(summary.schemaVersion, db.schemaVersion);
    expect(File('$target.partial').existsSync(), isFalse);

    File(p.join(support, 'memuki.sqlite')).writeAsStringSync('current');
    final staged = await stage(target);
    expect(staged.notes, 1);
    expect(staged.mediaFiles, 30);
    expect(applyPendingRestore(support), isNull, reason: 'not confirmed');

    await confirmRestore(support);
    final safety = applyPendingRestore(support)!;
    expect(File(p.join(safety, 'memuki.sqlite')).readAsStringSync(), 'current');
    expect(Directory(p.join(safety, 'media')).existsSync(), isTrue);
    final restored = File(p.join(support, 'memuki.sqlite'));
    expect(restored.lengthSync(), greaterThan(1000));
    final files = Directory(p.join(support, 'media'))
        .listSync(recursive: true)
        .whereType<File>();
    expect(files, hasLength(30));
    expect(Directory(p.join(support, 'restore-pending')).existsSync(), isFalse);
    expect(applyPendingRestore(support), isNull);
  });

  test('leaves out safety copies and upgrade backups', () async {
    Directory(p.join(support, 'before-restore-1')).createSync();
    File(p.join(support, 'before-restore-1', 'memuki.sqlite'))
        .writeAsStringSync('old');
    File(p.join(support, 'memuki-v12-1.sqlite')).writeAsStringSync('old');
    await backUp();
    final names = entries(target);
    expect(names, contains('manifest.json'));
    expect(names, contains('memuki.sqlite'));
    expect(
      names.where((n) => n != 'manifest.json' && n != 'memuki.sqlite'),
      everyElement(startsWith('media/')),
    );
    expect(names, hasLength(32));
  });

  test('counts media whose file is gone, and leaves it out', () async {
    final file = Directory(mediaRoot)
        .listSync(recursive: true)
        .whereType<File>()
        .first;
    file.deleteSync();
    final summary = await backUp();
    expect(summary.mediaFiles, 29);
    expect(summary.missingMedia, 1);
    expect((await stage(target)).mediaFiles, 29);
  });

  test('reports each step', () async {
    final seen = <BackupProgress>[];
    await backUp(onProgress: seen.add);
    expect(seen.first.phase, BackupPhase.snapshot);
    expect(seen.map((e) => e.phase).toSet(), {
      BackupPhase.snapshot,
      BackupPhase.media,
      BackupPhase.verify,
      BackupPhase.database,
    });
    final media = seen.where((e) => e.phase == BackupPhase.media);
    expect(media.first.total, 30);
  });

  group('refuses', () {
    setUp(backUp);

    Future<void> refuses(String zip, Matcher message) async {
      await expectLater(
        stage(zip),
        throwsA(
          isA<BackupException>().having((e) => e.message, 'message', message),
        ),
      );
      expect(
        Directory(p.join(support, 'restore-pending')).existsSync(),
        isFalse,
      );
    }

    test('a file that is not a zip', () async {
      final bad = p.join(temp.path, 'bad.$backupExtension')..toString();
      File(bad).writeAsStringSync('not a zip');
      await refuses(bad, contains('Not a'));
    });

    test('a damaged media file', () async {
      final bad = rewritten((archive) {
        final media = archive.files.firstWhere(
          (f) => f.name.startsWith('media/'),
        );
        archive
          ..removeFile(media)
          ..add(ArchiveFile.bytes(media.name, [9, 9, 9]));
      });
      await refuses(bad, contains('damaged'));
    });

    test('an unexpected file', () async {
      final bad = rewritten(
        (archive) => archive.add(ArchiveFile.string('../evil', 'x')),
      );
      await refuses(bad, contains('Unexpected'));
    });

    test('a zip from something else', () async {
      final bad = rewritten((archive) {
        final manifest = archive.findFile('manifest.json')!;
        archive
          ..removeFile(manifest)
          ..add(
            ArchiveFile.string('manifest.json', jsonEncode({'format': 'x'})),
          );
      });
      await refuses(bad, contains('Not a Memuki backup'));
    });

    test('a zip without a manifest', () async {
      final bad = rewritten(
        (archive) => archive.removeFile(archive.findFile('manifest.json')!),
      );
      await refuses(bad, contains('Not a Memuki backup'));
    });

    test('a missing media file', () async {
      final bad = rewritten((archive) {
        archive.removeFile(
          archive.files.firstWhere((f) => f.name.startsWith('media/')),
        );
      });
      await refuses(bad, contains('Expected 30 media files'));
    });

    test('a backup from a newer schema', () async {
      await expectLater(
        stage(target, schema: 1),
        throwsA(isA<BackupTooNewException>()),
      );
    });
  });

  test('cancelling drops the staged backup', () async {
    await backUp();
    await stage(target);
    await cancelRestore(support);
    expect(Directory(p.join(support, 'restore-pending')).existsSync(), isFalse);
  });

  test('deleting all data keeps device preferences', () {
    for (final name in [
      'memuki.sqlite',
      'memuki.sqlite-wal',
      'memuki-v12-1.sqlite',
      'shared_preferences.json',
    ]) {
      File(p.join(support, name)).writeAsStringSync('x');
    }
    Directory(p.join(support, 'before-restore-1')).createSync();
    Directory(p.join(support, 'restore-pending')).createSync();
    deleteAllData(support);
    expect(Directory(support).listSync().map((e) => p.basename(e.path)), [
      'shared_preferences.json',
    ]);
  });
}
