import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../domain/content/media_references.dart';
import '../domain/ids.dart';
import '../storage/converters.dart';
import '../storage/database.dart';
import '../storage/repositories/media_repository.dart';

/// The media a deck's notes use.
typedef DeckMedia = ({String name, int bytes, int files, bool shared});

/// A collection's media: what its decks use, and the files nothing uses.
typedef CollectionMedia = ({
  CollectionId id,
  String name,
  int bytes,
  int files,
  List<DeckMedia> decks,
  List<ContentHash> unused,
  int unusedBytes,
});

/// What Memuki keeps on this device.
typedef StorageUsage = ({
  int databaseBytes,
  int mediaBytes,
  List<FileSystemEntity> leftovers,
  int leftoverBytes,
  List<CollectionMedia> collections,
});

/// Works out where this device's storage goes, and frees what isn't needed:
/// copies left by upgrades and restores, and media no note or template uses.
class StorageUsageService {
  StorageUsageService(this._db, this._media, this._support);

  final MemukiDatabase _db;
  final MediaRepository _media;

  /// The app's support directory, with the database and media folder.
  final Future<Directory> Function() _support;

  /// Copies of the database made before a schema upgrade, and the data a
  /// restore replaced.
  static final _leftover = RegExp(
    r'^(memuki-v\d+-\d+\.sqlite|before-restore-.+)$',
  );

  Future<StorageUsage> usage() async {
    final support = await _support();
    var databaseBytes = 0;
    final leftovers = <FileSystemEntity>[];
    var leftoverBytes = 0;
    await for (final e in support.list()) {
      final name = p.basename(e.path);
      if (_leftover.hasMatch(name)) {
        leftovers.add(e);
        leftoverBytes += await _size(e);
      } else if (name.startsWith('memuki.sqlite')) {
        databaseBytes += await _size(e); // with its -wal and -shm
      }
    }
    return (
      databaseBytes: databaseBytes,
      mediaBytes: await _size(Directory(p.join(support.path, 'media'))),
      leftovers: leftovers,
      leftoverBytes: leftoverBytes,
      collections: [
        for (final c in await (_db.select(
          _db.collections,
        )..where((c) => c.deleted.not())).get())
          await _collection(c.id, c.name),
      ],
    );
  }

  Future<CollectionMedia> _collection(CollectionId id, String name) async {
    final key = collectionIdConverter.toSql(id);
    final assets = await (_db.select(
      _db.visibleMediaAssets,
    )..where((m) => m.collectionId.equalsValue(id))).get();

    // Media names each note's fields use, and those templates use.
    final notes = <String, Set<String>>{};
    for (final row
        in await _db
            .customSelect(
              'SELECT f.note_id, f.value FROM visible_note_fields f '
              'JOIN notes n ON n.id = f.note_id '
              'WHERE n.collection_id = ?1 '
              "AND instr(f.value, '{') > 0",
              variables: [Variable.withBlob(key)],
            )
            .get()) {
      final names = mediaNamesIn(row.read<String>('value'));
      if (names.isNotEmpty) {
        (notes[_hex(row.read<Uint8List>('note_id'))] ??= {}).addAll(names);
      }
    }
    final inTemplates = <String>{};
    for (final row
        in await _db
            .customSelect(
              'SELECT t.source FROM study_card_templates t '
              'JOIN visible_study_card_templates v ON v.id = t.id '
              'JOIN note_types n ON n.id = t.note_type_id '
              'WHERE n.collection_id = ?1',
              variables: [Variable.withBlob(key)],
            )
            .get()) {
      inTemplates.addAll(mediaNamesIn(row.read<String>('source')));
    }

    // The decks each note has cards in.
    final decks = <String, Set<String>>{};
    for (final row
        in await _db
            .customSelect(
              'SELECT DISTINCT c.note_id, c.deck_id FROM study_cards c '
              'JOIN visible_study_cards v ON v.id = c.id '
              'WHERE c.collection_id = ?1',
              variables: [Variable.withBlob(key)],
            )
            .get()) {
      (decks[_hex(row.read<Uint8List>('note_id'))] ??= {}).add(
        _hex(row.read<Uint8List>('deck_id')),
      );
    }
    final deckNames = {
      for (final d in await (_db.select(
        _db.decks,
      )..where((d) => d.collectionId.equalsValue(id))).get())
        _hex(deckIdConverter.toSql(d.id)): d.name,
    };

    // Each file name, the decks whose notes use it.
    final usedBy = <String, Set<String>>{};
    for (final MapEntry(key: note, value: names) in notes.entries) {
      for (final n in names) {
        (usedBy[n] ??= {}).addAll(decks[note] ?? const {});
      }
    }

    final perDeck = <String, ({int bytes, int files, bool shared})>{};
    final unused = <ContentHash>[];
    var bytes = 0, unusedBytes = 0;
    for (final a in assets) {
      bytes += a.sizeBytes;
      final name = a.originalName;
      final users = name == null ? null : usedBy[name];
      if (users == null && !inTemplates.contains(name)) {
        unused.add(a.hash);
        unusedBytes += a.sizeBytes;
        continue;
      }
      for (final deck in users ?? const <String>{}) {
        final d = perDeck[deck] ?? (bytes: 0, files: 0, shared: false);
        perDeck[deck] = (
          bytes: d.bytes + a.sizeBytes,
          files: d.files + 1,
          shared: d.shared || users!.length > 1,
        );
      }
    }
    return (
      id: id,
      name: name,
      bytes: bytes,
      files: assets.length,
      decks: [
        for (final MapEntry(key: deck, value: d) in perDeck.entries)
          if (deckNames[deck] case final name?)
            (name: name, bytes: d.bytes, files: d.files, shared: d.shared),
      ]..sort((a, b) => b.bytes.compareTo(a.bytes)),
      unused: unused,
      unusedBytes: unusedBytes,
    );
  }

  /// The live media of [collection] that no visible note or template uses,
  /// such as the media of a deleted deck's notes.
  Future<Set<ContentHash>> unusedMedia(CollectionId collection) async =>
      (await _collection(collection, '')).unused.toSet();

  /// Deletes [leftovers] from [usage].
  Future<void> removeLeftovers(List<FileSystemEntity> leftovers) async {
    for (final e in leftovers) {
      try {
        await e.delete(recursive: e is Directory);
      } on PathNotFoundException {
        // Already gone.
      }
    }
  }

  /// Deletes the media of [collection] that nothing uses, worked out again
  /// now, and their files on this device; other devices and the server
  /// delete them when they sync. Answers how many.
  Future<int> deleteUnused(CollectionId collection) async {
    final c = await (_db.select(
      _db.collections,
    )..where((c) => c.id.equalsValue(collection))).getSingle();
    final unused = (await _collection(c.id, c.name)).unused;
    final support = await _support();
    for (final hash in unused) {
      await _media.deleteMedia(collection, hash);
      // Nothing reads a deleted file; sync downloads it again if another
      // device brings it back.
      final file = File(
        p.join(support.path, 'media', '$collection', hash.value),
      );
      try {
        await file.delete();
      } on PathNotFoundException {
        // Never downloaded.
      }
    }
    return unused.length;
  }
}

String _hex(Uint8List bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// The size of a file, or of everything in a directory.
Future<int> _size(FileSystemEntity e) async {
  if (e is File) return e.length();
  if (e is! Directory || !await e.exists()) return 0;
  var total = 0;
  await for (final f in e.list(recursive: true, followLinks: false)) {
    if (f is File) total += await f.length();
  }
  return total;
}
