import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'protobuf.dart';

/// Which collection file a package holds.
enum AnkiFormat {
  /// `collection.anki2`: Anki 2.0 and genanki.
  legacy1,

  /// `collection.anki21`: Anki 2.1 before 2.1.50, or "Support older Anki
  /// versions" on export.
  legacy2,

  /// `collection.anki21b`: zstd-compressed schema 18 with zstd media.
  latest,
}

/// An Anki `.apkg` or `.colpkg`, read as it is stored.
///
/// Values keep Anki's meaning and units (for example [AnkiCard.due] depends
/// on the card's queue); turning them into Memuki data is the importer's job.
/// Holds no open file until media is read, so it can be read on another
/// isolate and sent back. Media is read from the file on demand; call
/// [close] when done.
class AnkiPackage {
  AnkiPackage._(
    this._path,
    this._media, {
    required this.format,
    required this.schedulerVersion,
    required this.createdSecs,
    required this.creationOffset,
    required this.rollover,
    required this.decks,
    required this.noteTypes,
    required this.notes,
    required this.cards,
    required this.reviews,
  });

  final AnkiFormat format;

  /// 1, 2 or 3 (the v3 scheduler stores 2 plus `sched2021`, read as 3).
  final int schedulerVersion;

  /// Collection creation (`col.crt`), in epoch seconds. Review-card due
  /// values count days from this.
  final int createdSecs;

  /// Minutes west of UTC where the collection was created, or null for a
  /// collection from before Anki kept it.
  final int? creationOffset;

  /// The hour a new Anki day starts.
  final int rollover;

  /// When Anki day [day] starts, for a due value counted in days. Anki
  /// counts calendar days from the creation date where it was created, so
  /// moving time zones does not shift them.
  DateTime dayStart(int day) => dayStartOf(
    day,
    createdSecs: createdSecs,
    creationOffset: creationOffset,
    rollover: rollover,
  );

  /// [dayStart] for a collection created at [createdSecs], [creationOffset]
  /// minutes west of UTC, with days starting at [rollover].
  static DateTime dayStartOf(
    int day, {
    required int createdSecs,
    required int? creationOffset,
    required int rollover,
  }) {
    if (creationOffset == null) {
      return DateTime.fromMillisecondsSinceEpoch(
        (createdSecs + day * Duration.secondsPerDay) * 1000,
        isUtc: true,
      );
    }
    final created = DateTime.fromMillisecondsSinceEpoch(
      createdSecs * 1000,
      isUtc: true,
    ).subtract(Duration(minutes: creationOffset, hours: rollover));
    return DateTime(created.year, created.month, created.day + day, rollover);
  }

  final List<AnkiDeck> decks;
  final List<AnkiNoteType> noteTypes;
  final List<AnkiNote> notes;
  final List<AnkiCard> cards;
  final List<AnkiReview> reviews;

  final String _path;
  InputFileStream? _input;
  Archive? _archive;

  /// Media file name → archive entry name.
  final Map<String, String> _media;

  Iterable<String> get mediaNames => _media.keys;

  /// The bytes of media file [name], or null if the package lacks it.
  Uint8List? readMedia(String name) {
    final entry = _media[name];
    if (entry == null) return null;
    final archive = _archive ??= ZipDecoder().decodeStream(
      _input = InputFileStream(_path),
    );
    final bytes = archive.find(entry)?.readBytes();
    if (bytes == null) return null;
    return format == AnkiFormat.latest
        ? ZstdDecoder().decodeBytes(bytes)
        : bytes;
  }

  void close() {
    _input?.closeSync();
    _input = null;
    _archive = null;
  }

  /// Reads the package at [path]. Throws [FormatException] if it is not an
  /// Anki package or uses a schema newer than this reader knows.
  static AnkiPackage open(String path) {
    final input = InputFileStream(path);
    try {
      final archive = ZipDecoder().decodeStream(input);
      final (format, entry) = _collectionEntry(archive);
      var bytes = entry.readBytes()!;
      if (format == AnkiFormat.latest) {
        bytes = ZstdDecoder().decodeBytes(bytes);
      }
      final media = _readMediaMap(archive, format);

      final temp = Directory.systemTemp.createTempSync('memuki-anki-');
      try {
        final file = File(p.join(temp.path, 'collection.db'))
          ..writeAsBytesSync(bytes);
        final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
        try {
          // Schema 18 declares name columns with Anki's `unicase` collation.
          db.createCollation(
            name: 'unicase',
            function: (a, b) =>
                (a ?? '').toLowerCase().compareTo((b ?? '').toLowerCase()),
          );
          return _read(db, format, path, media);
        } finally {
          db.close();
        }
      } finally {
        temp.deleteSync(recursive: true);
      }
    } finally {
      input.closeSync();
    }
  }

  static (AnkiFormat, ArchiveFile) _collectionEntry(Archive archive) {
    for (final (name, format) in const [
      ('collection.anki21b', AnkiFormat.latest),
      ('collection.anki21', AnkiFormat.legacy2),
      ('collection.anki2', AnkiFormat.legacy1),
    ]) {
      final entry = archive.find(name);
      if (entry != null) return (format, entry);
    }
    throw const FormatException('Not an Anki package: no collection found');
  }

  static Map<String, String> _readMediaMap(Archive archive, AnkiFormat format) {
    final bytes = archive.find('media')?.readBytes();
    if (bytes == null || bytes.isEmpty) return {};
    if (format != AnkiFormat.latest) {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return {for (final e in json.entries) e.value as String: e.key};
    }
    // MediaEntries { repeated MediaEntry entries = 1; } where an entry's
    // archive name is its index unless legacy_zip_filename (255) is set.
    final entries = readProto(ZstdDecoder().decodeBytes(bytes)).messages(1);
    return {
      for (final (index, e) in entries.indexed)
        e.string(1): '${e[255] != null ? e.integer(255) : index}',
    };
  }

  static AnkiPackage _read(
    Database db,
    AnkiFormat format,
    String path,
    Map<String, String> media,
  ) {
    final col = db.select('SELECT * FROM col').single;
    final version = col['ver'] as int;
    if (version > 18) {
      throw FormatException(
        'Anki collection schema $version is newer than supported (18)',
      );
    }
    final modern = version >= 18;
    final conf = modern
        ? {
            for (final r in db.select(
              'SELECT key AS k, val AS v FROM config WHERE key IN '
              "('schedVer', 'sched2021', 'creationOffset', 'rollover')",
            ))
              r['k'] as String: jsonDecode(utf8.decode(r['v'] as Uint8List)),
          }
        : jsonDecode(col['conf'] as String) as Map<String, dynamic>;
    final schedVer = (conf['schedVer'] as num?)?.toInt() ?? 1;

    return AnkiPackage._(
      path,
      media,
      format: format,
      schedulerVersion: schedVer == 2 && conf['sched2021'] == true
          ? 3
          : schedVer,
      createdSecs: col['crt'] as int,
      creationOffset: (conf['creationOffset'] as num?)?.toInt(),
      rollover: (conf['rollover'] as num?)?.toInt() ?? 4,
      decks: modern ? _modernDecks(db) : _legacyDecks(col),
      noteTypes: modern ? _modernNoteTypes(db) : _legacyNoteTypes(col),
      notes: [
        for (final r in db.select('SELECT * FROM notes ORDER BY id'))
          AnkiNote(
            id: r['id'] as int,
            guid: r['guid'] as String,
            noteTypeId: r['mid'] as int,
            modifiedSecs: r['mod'] as int,
            tags: (r['tags'] as String)
                .split(RegExp(r'\s+'))
                .where((t) => t.isNotEmpty)
                .toList(),
            fields: (r['flds'] as String).split('\x1f'),
          ),
      ],
      cards: [
        for (final r in db.select('SELECT * FROM cards ORDER BY id'))
          AnkiCard(
            id: r['id'] as int,
            noteId: r['nid'] as int,
            deckId: r['did'] as int,
            ord: r['ord'] as int,
            type: r['type'] as int,
            queue: r['queue'] as int,
            due: r['due'] as int,
            interval: r['ivl'] as int,
            factor: r['factor'] as int,
            reps: r['reps'] as int,
            lapses: r['lapses'] as int,
            left: r['left'] as int,
            originalDue: r['odue'] as int,
            originalDeckId: r['odid'] as int,
            flags: r['flags'] as int,
            data: r['data'] as String,
          ),
      ],
      reviews: [
        for (final r in db.select('SELECT * FROM revlog ORDER BY id'))
          AnkiReview(
            id: r['id'] as int,
            cardId: r['cid'] as int,
            ease: r['ease'] as int,
            interval: r['ivl'] as int,
            lastInterval: r['lastIvl'] as int,
            factor: r['factor'] as int,
            timeMs: r['time'] as int,
            type: r['type'] as int,
          ),
      ],
    );
  }

  static List<AnkiDeck> _legacyDecks(Row col) => [
    for (final d in _jsonObjects(col['decks']))
      AnkiDeck(
        id: _int(d['id']),
        name: d['name'] as String,
        isFiltered: d['dyn'] == 1 || d['dyn'] == true,
      ),
  ]..sort((a, b) => a.id.compareTo(b.id));

  static List<AnkiDeck> _modernDecks(Database db) => [
    for (final r in db.select('SELECT id, name, kind FROM decks ORDER BY id'))
      AnkiDeck(
        id: r['id'] as int,
        name: (r['name'] as String).replaceAll('\x1f', '::'),
        // Deck.kind: oneof { Normal normal = 1; Filtered filtered = 2; }
        isFiltered: readProto(r['kind'] as Uint8List).containsKey(2),
      ),
  ];

  static List<AnkiNoteType> _legacyNoteTypes(Row col) => [
    for (final m in _jsonObjects(col['models']))
      AnkiNoteType(
        id: _int(m['id']),
        name: m['name'] as String,
        isCloze: m['type'] == 1,
        css: m['css'] as String? ?? '',
        sortField: _int(m['sortf'] ?? 0),
        fields: [for (final f in _byOrd(m['flds'])) f['name'] as String],
        templates: [
          for (final t in _byOrd(m['tmpls']))
            AnkiTemplate(
              ord: _int(t['ord']),
              name: t['name'] as String,
              front: t['qfmt'] as String? ?? '',
              back: t['afmt'] as String? ?? '',
            ),
        ],
      ),
  ]..sort((a, b) => a.id.compareTo(b.id));

  static List<AnkiNoteType> _modernNoteTypes(Database db) {
    final fields = <int, List<String>>{};
    for (final r in db.select(
      'SELECT ntid, name FROM fields ORDER BY ntid, ord',
    )) {
      (fields[r['ntid'] as int] ??= []).add(r['name'] as String);
    }
    final templates = <int, List<AnkiTemplate>>{};
    for (final r in db.select(
      'SELECT ntid, ord, name, config FROM templates ORDER BY ntid, ord',
    )) {
      // Template.Config: q_format = 1, a_format = 2.
      final config = readProto(r['config'] as Uint8List);
      (templates[r['ntid'] as int] ??= []).add(
        AnkiTemplate(
          ord: r['ord'] as int,
          name: r['name'] as String,
          front: config.string(1),
          back: config.string(2),
        ),
      );
    }
    return [
      for (final r in db.select(
        'SELECT id, name, config FROM notetypes ORDER BY id',
      ))
        () {
          // Notetype.Config: kind = 1 (1 = cloze), sort_field_idx = 2, css = 3.
          final config = readProto(r['config'] as Uint8List);
          final id = r['id'] as int;
          return AnkiNoteType(
            id: id,
            name: r['name'] as String,
            isCloze: config.integer(1) == 1,
            css: config.string(3),
            sortField: config.integer(2),
            fields: fields[id] ?? const [],
            templates: templates[id] ?? const [],
          );
        }(),
    ];
  }

  static Iterable<Map<String, dynamic>> _jsonObjects(Object? json) =>
      (jsonDecode(json! as String) as Map<String, dynamic>).values
          .cast<Map<String, dynamic>>();

  static List<Map<String, dynamic>> _byOrd(Object? items) =>
      (items! as List<dynamic>).cast<Map<String, dynamic>>().toList()
        ..sort((a, b) => _int(a['ord']).compareTo(_int(b['ord'])));

  // Legacy JSON stores some ids as strings.
  static int _int(Object? v) => v is int ? v : int.parse('$v');
}

class AnkiDeck {
  const AnkiDeck({
    required this.id,
    required this.name,
    required this.isFiltered,
  });

  final int id;

  /// Full name with `::` between levels, like `Japanese::Vocab`.
  final String name;

  /// A filtered (dynamic) deck; its cards also carry [AnkiCard.originalDeckId].
  final bool isFiltered;
}

class AnkiNoteType {
  const AnkiNoteType({
    required this.id,
    required this.name,
    required this.isCloze,
    required this.css,
    required this.sortField,
    required this.fields,
    required this.templates,
  });

  final int id;
  final String name;
  final bool isCloze;

  /// Kept only to report what is dropped; Memuki does not import styling.
  final String css;
  final int sortField;

  /// Field names in order.
  final List<String> fields;

  /// Card templates in order; a cloze type has one.
  final List<AnkiTemplate> templates;
}

class AnkiTemplate {
  const AnkiTemplate({
    required this.ord,
    required this.name,
    required this.front,
    required this.back,
  });

  final int ord;
  final String name;
  final String front;
  final String back;
}

class AnkiNote {
  const AnkiNote({
    required this.id,
    required this.guid,
    required this.noteTypeId,
    required this.modifiedSecs,
    required this.tags,
    required this.fields,
  });

  final int id;
  final String guid;
  final int noteTypeId;
  final int modifiedSecs;
  final List<String> tags;

  /// Field values (HTML) in the note type's field order.
  final List<String> fields;
}

/// A card row. Units follow Anki: [due] is a position for new cards, epoch
/// seconds for (re)learning cards in queue 1, and days since
/// [AnkiPackage.createdSecs] otherwise; [interval] is days, or negative
/// seconds while learning; [factor] is ease in permille.
class AnkiCard {
  const AnkiCard({
    required this.id,
    required this.noteId,
    required this.deckId,
    required this.ord,
    required this.type,
    required this.queue,
    required this.due,
    required this.interval,
    required this.factor,
    required this.reps,
    required this.lapses,
    required this.left,
    required this.originalDue,
    required this.originalDeckId,
    required this.flags,
    required this.data,
  });

  final int id;
  final int noteId;
  final int deckId;

  /// Template index, or cloze number − 1.
  final int ord;

  /// 0 new, 1 learning, 2 review, 3 relearning.
  final int type;

  /// [type]'s queue, or −1 suspended, −2 / −3 buried, 4 preview.
  final int queue;
  final int due;
  final int interval;
  final int factor;
  final int reps;
  final int lapses;

  /// Learning steps left (encoding depends on the scheduler version).
  final int left;
  final int originalDue;
  final int originalDeckId;

  /// Low 3 bits: flag colour (1 red … 7 purple).
  final int flags;

  /// JSON; holds FSRS memory state and the original position when present.
  final String data;
}

/// A revlog row. [id] is the review time in epoch milliseconds.
class AnkiReview {
  const AnkiReview({
    required this.id,
    required this.cardId,
    required this.ease,
    required this.interval,
    required this.lastInterval,
    required this.factor,
    required this.timeMs,
    required this.type,
  });

  final int id;
  final int cardId;

  /// Button pressed, 1–4; 0 for manual entries.
  final int ease;
  final int interval;
  final int lastInterval;
  final int factor;
  final int timeMs;

  /// 0 learn, 1 review, 2 relearn, 3 filtered, 4 manual, 5 rescheduled.
  final int type;
}
