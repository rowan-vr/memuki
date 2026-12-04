import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../storage/database.dart';

/// The file extension of a backup. The file is a zip inside, like Anki's
/// `.apkg`.
const backupExtension = 'membackup';

/// Backups: one zip holding everything in the app, so notes, scheduling,
/// review history and media all come back on restore.
///
/// Layout:
/// - `manifest.json`: format, version, creation time, schema version and the
///   counts in [BackupSummary].
/// - `memuki.sqlite`: a `VACUUM INTO` snapshot of the database.
/// - `media/<collection ID>/<SHA-256>`: each media file not deleted, named
///   by its content hash, as in the app's media folder.
///
/// A backup is checked right after it is written, and again before a
/// restore: every entry is read back and matches its zip CRC, the database
/// passes SQLite's integrity check, and each media file matches its name.
const backupFormat = 'memuki-backup';
const backupVersion = 1;

const _manifestEntry = 'manifest.json';
const _databaseEntry = 'memuki.sqlite';
const _pendingDir = 'restore-pending';
const _readyMarker = 'ready';

final _mediaEntry = RegExp(r'^media/([0-9a-f-]{36})/([0-9a-f]{64})$');

/// What a backup holds.
class BackupSummary {
  const BackupSummary({
    required this.createdAt,
    required this.schemaVersion,
    required this.collections,
    required this.notes,
    required this.cards,
    required this.reviews,
    required this.mediaFiles,
    this.missingMedia = 0,
  });

  factory BackupSummary._fromJson(Map<String, Object?> json) => BackupSummary(
    createdAt: DateTime.parse(json['createdAt']! as String),
    schemaVersion: json['schemaVersion']! as int,
    collections: json['collections']! as int,
    notes: json['notes']! as int,
    cards: json['cards']! as int,
    reviews: json['reviews']! as int,
    mediaFiles: json['mediaFiles']! as int,
  );

  final DateTime createdAt;
  final int schemaVersion;
  final int collections;
  final int notes;
  final int cards;
  final int reviews;
  final int mediaFiles;

  /// Media the database lists whose file was not on disk, so is not in the
  /// backup. Only known while backing up.
  final int missingMedia;

  Map<String, Object?> _toJson() => {
    'createdAt': createdAt.toUtc().toIso8601String(),
    'schemaVersion': schemaVersion,
    'collections': collections,
    'notes': notes,
    'cards': cards,
    'reviews': reviews,
    'mediaFiles': mediaFiles,
  };
}

/// A step of backing up or restoring, for showing progress.
enum BackupPhase {
  /// Copying the database; no count.
  snapshot,

  /// Packing media files into the backup.
  media,

  /// Unpacking and checking each file.
  verify,

  /// SQLite's integrity check; no count.
  database,
}

/// Where a backup or restore is: [done] of [total] in [phase]. [total] is 0
/// for a step without a count.
typedef BackupProgress = ({BackupPhase phase, int done, int total});

typedef _Report = void Function(BackupPhase phase, [int done, int total]);

/// Runs [work] on another isolate, passing its progress to [onProgress].
Future<T> _runReporting<T>(
  T Function(_Report report) work,
  void Function(BackupProgress)? onProgress,
) async {
  final port = ReceivePort();
  port.listen((message) => onProgress?.call(message as BackupProgress));
  try {
    return await Isolate.run(_reportingTo(port.sendPort, work));
  } finally {
    port.close();
  }
}

// Separate, so the closure sent to the isolate holds only [send] and [work],
// not the ReceivePort.
T Function() _reportingTo<T>(SendPort send, T Function(_Report) work) =>
    () => work(
      (phase, [done = 0, total = 0]) =>
          send.send((phase: phase, done: done, total: total)),
    );

/// How often counted steps report, in files.
const _reportEvery = 25;

/// A file that is not a usable backup; [message] says why.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => 'BackupException: $message';
}

/// A backup made by a newer version of Memuki.
class BackupTooNewException extends BackupException {
  const BackupTooNewException({required this.found, required this.supported})
    : super(
        'Backup has schema v$found; this version supports up to v$supported',
      );

  final int found;
  final int supported;
}

/// Writes a backup of [db] and the media in [mediaRoot] to [target], then
/// checks it. [target] only appears once the check passes.
Future<BackupSummary> createBackup(
  MemukiDatabase db, {
  required String mediaRoot,
  required String target,
  void Function(BackupProgress)? onProgress,
}) async {
  final temp = await Directory.systemTemp.createTemp('memuki-backup');
  try {
    final snapshot = p.join(temp.path, _databaseEntry);
    onProgress?.call((phase: BackupPhase.snapshot, done: 0, total: 0));
    await db.customStatement('VACUUM INTO ?', [snapshot]);
    final tempPath = temp.path;
    return await _runReporting(
      (report) => _writeBackup(snapshot, mediaRoot, target, tempPath, report),
      onProgress,
    );
  } finally {
    await temp.delete(recursive: true);
  }
}

/// Unpacks and checks the backup at [zip] into the support directory
/// [support], ready for [confirmRestore]. Throws [BackupException] if it is
/// damaged or newer than [supportedSchema].
Future<BackupSummary> stageRestore(
  String zip, {
  required String support,
  required int supportedSchema,
  void Function(BackupProgress)? onProgress,
}) => _runReporting((report) {
  final pending = Directory(p.join(support, _pendingDir));
  if (pending.existsSync()) pending.deleteSync(recursive: true);
  try {
    final summary = _unpackAndCheck(zip, pending.path, report, media: true);
    if (summary.schemaVersion > supportedSchema) {
      throw BackupTooNewException(
        found: summary.schemaVersion,
        supported: supportedSchema,
      );
    }
    return summary;
  } catch (_) {
    if (pending.existsSync()) pending.deleteSync(recursive: true);
    rethrow;
  }
}, onProgress);

/// Marks the staged backup to replace the app's data on the next start.
Future<void> confirmRestore(String support) =>
    File(p.join(support, _pendingDir, _readyMarker)).create();

/// Drops a staged backup that was not confirmed.
Future<void> cancelRestore(String support) async {
  final pending = Directory(p.join(support, _pendingDir));
  if (await pending.exists()) await pending.delete(recursive: true);
}

/// Swaps in a confirmed restore, before the database is opened. The data it
/// replaces is moved to `before-restore-<time>` in [support], never deleted.
/// Returns that folder, or null when no restore was waiting.
///
/// Every step is a rename, and the marker goes last, so a start interrupted
/// halfway finishes the swap next time.
// shortcut: safety folders are kept forever; add cleanup if they pile up.
String? applyPendingRestore(String support) {
  final pending = p.join(support, _pendingDir);
  if (!File(p.join(pending, _readyMarker)).existsSync()) return null;

  final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
  final safety = Directory(p.join(support, 'before-restore-$stamp'))
    ..createSync();
  for (final name in [
    _databaseEntry,
    '$_databaseEntry-wal',
    '$_databaseEntry-shm',
    '$_databaseEntry-journal',
    'media',
  ]) {
    final path = p.join(support, name);
    if (FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound) {
      _rename(path, p.join(safety.path, name));
    }
  }
  _rename(p.join(pending, _databaseEntry), p.join(support, _databaseEntry));
  final media = p.join(pending, 'media');
  if (Directory(media).existsSync()) _rename(media, p.join(support, 'media'));
  Directory(pending).deleteSync(recursive: true);
  return safety.path;
}

/// Deletes everything Memuki keeps in [support]: the database, media, a
/// staged restore, safety folders and upgrade backups. Device preferences,
/// such as appearance, stay. Run while the database is closed.
void deleteAllData(String support) {
  for (final entry in Directory(support).listSync()) {
    final name = p.basename(entry.path);
    if (name.startsWith('memuki') ||
        name == 'media' ||
        name == _pendingDir ||
        name.startsWith('before-restore-')) {
      entry.deleteSync(recursive: true);
    }
  }
}

void _rename(String from, String to) => FileSystemEntity.isDirectorySync(from)
    ? Directory(from).renameSync(to)
    : File(from).renameSync(to);

BackupSummary _writeBackup(
  String snapshot,
  String mediaRoot,
  String target,
  String temp,
  _Report report,
) {
  final db = sqlite3.open(snapshot, mode: OpenMode.readOnly);
  final List<(String, String)> media;
  final BackupSummary counts;
  try {
    // Not checked here: the copy read back from the zip is.
    counts = _summarize(db);
    media = [
      for (final row in db.select(
        'SELECT collection_id, hash FROM media_assets WHERE deleted = 0',
      ))
        (
          _uuid(row['collection_id'] as List<int>),
          _hex(row['hash'] as List<int>),
        ),
    ];
  } finally {
    db.close();
  }

  final partial = '$target.partial';
  final zip = ZipFileEncoder()..create(partial);
  var stored = 0;
  try {
    zip.addFileSync(File(snapshot), _databaseEntry);
    for (final (i, (collection, hash)) in media.indexed) {
      if (i % _reportEvery == 0) report(BackupPhase.media, i, media.length);
      final file = File(p.join(mediaRoot, collection, hash));
      if (!file.existsSync()) continue;
      zip.addFileSync(file, 'media/$collection/$hash', ZipFileEncoder.store);
      stored++;
    }
    final summary = BackupSummary(
      createdAt: DateTime.now(),
      schemaVersion: counts.schemaVersion,
      collections: counts.collections,
      notes: counts.notes,
      cards: counts.cards,
      reviews: counts.reviews,
      mediaFiles: stored,
      missingMedia: media.length - stored,
    );
    final manifest = {
      'format': backupFormat,
      'version': backupVersion,
      ...summary._toJson(),
    };
    zip
      ..addArchiveFile(ArchiveFile.string(_manifestEntry, jsonEncode(manifest)))
      ..closeSync();

    _unpackAndCheck(partial, p.join(temp, 'check'), report, media: false);
    if (File(target).existsSync()) File(target).deleteSync();
    File(partial).renameSync(target);
    return summary;
  } catch (_) {
    if (File(partial).existsSync()) File(partial).deleteSync();
    rethrow;
  }
}

/// Checks [zip], unpacking the database into [into] and, with [media], the
/// media files too; see the library comment.
BackupSummary _unpackAndCheck(
  String zip,
  String into,
  _Report report, {
  required bool media,
}) {
  final input = InputFileStream(zip);
  Map<String, Object?>? manifest;
  var mediaFiles = 0;
  try {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeStream(input);
    } on Object {
      throw const BackupException('Not a zip file');
    }
    for (final (i, entry) in archive.files.indexed) {
      if (i % _reportEvery == 0) report(BackupPhase.verify, i, archive.length);
      if (!entry.isFile) continue;
      final name = entry.name;
      if (name == _manifestEntry) {
        manifest = _readManifest(entry);
        continue;
      }
      // Only known names are written, so nothing lands outside [into].
      final file = _mediaEntry.firstMatch(name);
      if (name != _databaseEntry && file == null) {
        throw BackupException('Unexpected file $name');
      }
      final out = File(p.joinAll([into, ...name.split('/')]));
      try {
        if (file == null) {
          out.parent.createSync(recursive: true);
          final stream = OutputFileStream(out.path);
          try {
            entry.writeContent(stream);
          } finally {
            stream.closeSync();
          }
          continue;
        }
        // Media files are small: hashed in memory, written only to restore.
        final bytes = entry.readBytes()!;
        if (sha256.convert(bytes).toString() != file[2]) {
          throw BackupException('Media file $name is damaged');
        }
        if (media) {
          out.parent.createSync(recursive: true);
          out.writeAsBytesSync(bytes);
        }
        mediaFiles++;
      } on ArchiveException {
        throw BackupException('$name is damaged');
      }
    }
  } finally {
    input.closeSync();
  }

  if (manifest == null) throw const BackupException('Not a Memuki backup');
  final m = manifest;
  if (m['format'] != backupFormat) {
    throw const BackupException('Not a Memuki backup');
  }
  if ((m['version'] as int? ?? 0) > backupVersion) {
    throw const BackupException('Made by a newer version of Memuki');
  }
  final database = p.join(into, _databaseEntry);
  if (!File(database).existsSync()) {
    throw const BackupException('No database');
  }
  final summary = BackupSummary._fromJson(m);
  if (summary.mediaFiles != mediaFiles) {
    throw BackupException(
      'Expected ${summary.mediaFiles} media files, found $mediaFiles',
    );
  }
  report(BackupPhase.database);
  final db = sqlite3.open(database, mode: OpenMode.readOnly);
  try {
    _requireIntact(db);
  } finally {
    db.close();
  }
  return summary;
}

Map<String, Object?> _readManifest(ArchiveFile entry) {
  try {
    return jsonDecode(utf8.decode(entry.readBytes()!)) as Map<String, Object?>;
  } on Object {
    throw const BackupException('Manifest is unreadable');
  }
}

void _requireIntact(Database db) {
  final result = db.select('PRAGMA integrity_check').first.values.first;
  if (result != 'ok') throw BackupException('Database is damaged: $result');
}

BackupSummary _summarize(Database db) {
  int count(String sql) => db.select(sql).first.values.first! as int;
  return BackupSummary(
    createdAt: DateTime.now(),
    schemaVersion: count('PRAGMA user_version'),
    collections: count('SELECT count(*) FROM collections WHERE deleted = 0'),
    notes: count('SELECT count(*) FROM notes WHERE deleted = 0'),
    cards: count('SELECT count(*) FROM study_cards WHERE deleted = 0'),
    reviews: count('SELECT count(*) FROM review_events'),
    mediaFiles: count('SELECT count(*) FROM media_assets WHERE deleted = 0'),
  );
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

String _uuid(List<int> bytes) {
  final h = _hex(bytes);
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}
