import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/import/anki/anki_package.dart';
import 'package:memuki/import/anki/protobuf.dart';

const _fixtures = 'test/fixtures/anki';

void main() {
  AnkiPackage open(String name) {
    final pkg = AnkiPackage.open('$_fixtures/$name');
    addTearDown(pkg.close);
    return pkg;
  }

  // The same collection in all three formats Anki exports (see the README).
  for (final (file, format) in [
    ('anki-export.apkg', AnkiFormat.latest),
    ('anki-export-legacy.apkg', AnkiFormat.legacy2),
    ('anki-export.colpkg', AnkiFormat.latest),
  ]) {
    group(file, () {
      late AnkiPackage pkg;
      setUp(() => pkg = open(file));

      test('reads the collection header', () {
        expect(pkg.format, format);
        expect(pkg.schedulerVersion, 3);
        expect(pkg.createdSecs, greaterThan(0));
        expect(pkg.rollover, inInclusiveRange(0, 23));
      });

      test('reads decks and note types', () {
        expect(pkg.decks.map((d) => d.name), [
          'Default',
          'Memuki Fixture',
          'Memuki Fixture::Japanese',
        ]);
        expect(pkg.decks.any((d) => d.isFiltered), isFalse);

        AnkiNoteType type(String name) =>
            pkg.noteTypes.singleWhere((t) => t.name == name);
        final optional = type('Basic (optional reversed card)');
        expect(optional.fields, ['Front', 'Back', 'Add Reverse']);
        expect(optional.isCloze, isFalse);
        expect(optional.templates.map((t) => (t.ord, t.name)), [
          (0, 'Card 1'),
          (1, 'Card 2'),
        ]);
        expect(optional.templates[1].front, startsWith('{{#Add Reverse}}'));
        expect(optional.css, contains('.card'));

        final cloze = type('Cloze');
        expect(cloze.isCloze, isTrue);
        expect(cloze.templates.single.front, contains('{{cloze:Text}}'));
        expect(type('Memuki Yomitan').fields, hasLength(9));
      });

      test('reads notes, cards and reviews', () {
        expect(pkg.notes, hasLength(10));
        expect(pkg.cards, hasLength(13));
        expect(pkg.reviews, hasLength(5));

        final japanese = pkg.notes[3];
        expect(japanese.fields, [
          '食べる',
          '食[た]べる',
          'to eat',
          '[sound:memuki-tone.mp3]',
        ]);
        expect(japanese.tags, ['jp::vocab']);
        expect(pkg.notes[8].tags, ['jp::vocab', 'yomitan']);
        expect(pkg.notes[2].fields, [
          '{{c1::Ottawa}} is the capital of {{c2::Canada}}',
          '',
        ]);

        final states = [for (final c in pkg.cards) (c.type, c.queue)];
        expect(states, containsAll([(2, 2), (1, 1), (3, 1), (0, -1), (0, -3)]));
        expect(pkg.cards.where((c) => c.flags & 7 == 1), hasLength(1));
        final review = pkg.cards.singleWhere((c) => c.type == 2);
        expect(review.interval, greaterThan(0));
        expect(review.factor, 2500);

        expect(pkg.reviews.map((r) => r.ease), [4, 3, 4, 0, 1]);
        expect(pkg.reviews[3].type, 4); // manual due-date change
        final cardIds = pkg.cards.map((c) => c.id).toSet();
        expect(pkg.reviews.every((r) => cardIds.contains(r.cardId)), isTrue);
      });

      test('reads media on demand', () {
        expect(pkg.mediaNames.toSet(), {'memuki-dot.png', 'memuki-tone.mp3'});
        for (final name in pkg.mediaNames) {
          expect(
            pkg.readMedia(name),
            File('$_fixtures/media/$name').readAsBytesSync(),
          );
        }
        expect(pkg.readMedia('absent.png'), isNull);
      });
    });
  }

  test('reads a genanki legacy package', () {
    final pkg = open('generated-legacy.apkg');
    expect(pkg.format, AnkiFormat.legacy1);
    expect(pkg.schedulerVersion, 1);
    expect(pkg.decks.map((d) => d.name), [
      'Default',
      'Generated',
      'Generated::Edge cases',
    ]);
    expect(pkg.notes, hasLength(8));
    expect(pkg.cards, hasLength(10));
    expect(pkg.reviews, isEmpty);
    expect(pkg.cards.every((c) => c.type == 0), isTrue);
    expect(pkg.notes.last.tags, ['UPPER', 'with-dash', 'a::b::c']);
    expect(pkg.notes[0].tags, isEmpty);
    expect(
      pkg.readMedia('memuki-dot.png'),
      File('$_fixtures/media/memuki-dot.png').readAsBytesSync(),
    );
  });

  test('rejects a file that is not an Anki package', () {
    expect(
      () => AnkiPackage.open('$_fixtures/media/memuki-dot.png'),
      throwsFormatException,
    );
  });

  group('readProto', () {
    test('reads varints, nested messages, and skips fixed-width values', () {
      final fields = readProto(
        Uint8List.fromList([
          0x08, 0x96, 0x01, // 1: 150
          0x11, 1, 2, 3, 4, 5, 6, 7, 8, // 2: fixed64, skipped
          0x1a, 0x02, 0x08, 0x05, // 3: message {1: 5}
          0x22, 0x02, 0x68, 0x69, // 4: "hi"
          0x22, 0x01, 0x21, // 4 again: "!"
        ]),
      );
      expect(fields.integer(1), 150);
      expect(fields.containsKey(2), isFalse);
      expect(fields.message(3)!.integer(1), 5);
      expect(fields.string(4), '!');
      expect(fields[4], hasLength(2));
      expect(fields.integer(9), 0);
      expect(fields.string(9), '');
    });

    test('throws on truncated input', () {
      expect(
        () => readProto(Uint8List.fromList([0x0a, 0x05, 0x01])),
        throwsFormatException,
      );
      expect(
        () => readProto(Uint8List.fromList([0x08, 0x96])),
        throwsFormatException,
      );
    });
  });

  group('dayStartOf', () {
    test('counts calendar days from the creation date where it was made', () {
      // Created 23 March 2025 19:00 at UTC+1; day 621 is 4 December 2026,
      // starting at the 4:00 rollover, wherever the import runs.
      final start = AnkiPackage.dayStartOf(
        621,
        createdSecs: 1742752800,
        creationOffset: -60,
        rollover: 4,
      );
      expect(start.isUtc, isFalse);
      expect(
        (start.year, start.month, start.day, start.hour),
        (2026, 12, 4, 4),
      );
    });

    test('a collection from before time zones counts whole days', () {
      expect(
        AnkiPackage.dayStartOf(
          2,
          createdSecs: 1000,
          creationOffset: null,
          rollover: 4,
        ),
        DateTime.fromMillisecondsSinceEpoch(
          (1000 + 2 * 86400) * 1000,
          isUtc: true,
        ),
      );
    });
  });
}
