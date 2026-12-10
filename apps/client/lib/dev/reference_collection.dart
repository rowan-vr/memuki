import 'dart:math';

import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';

import '../domain/card_generation.dart';
import '../domain/collection.dart';
import '../domain/content/content_node.dart';
import '../domain/content/content_writer.dart';
import '../domain/content/field_references.dart';
import '../domain/ids.dart';
import '../domain/note.dart';
import '../domain/note_type.dart';
import '../domain/preset.dart';
import '../domain/review.dart';
import '../domain/study_card.dart';
import '../scheduler/scheduler_registry.dart';
import '../scheduler/scheduling_engine.dart';
import '../scheduler/steps_sm2/steps_sm2_scheduler.dart';
import '../storage/repositories/media_repository.dart';
import '../storage/repositories/repositories.dart';

/// A size of the reference collection (ROADMAP, Phase 4 decisions).
enum ReferenceTier {
  /// Budgets are set against it: 30,000 notes, about 40,000 cards and
  /// 1,000,000 review events.
  heavy(1),

  /// Five times heavy, measured without budgets.
  stress(5);

  const ReferenceTier(this.scale);
  final int scale;
}

/// What [writeReferenceCollection] wrote.
typedef ReferenceSummary = ({
  CollectionId id,
  int notes,
  int deletedNotes,
  int cards,
  int reviews,
  int dueToday,
  int media,
});

/// Writes the reference collection for performance measurement: note types
/// Vocabulary 60%, Basic 20%, Basic + Reverse 10% and Cloze 10%; cards 15%
/// new, 5% learning or relearning, 70% review, 5% suspended and 5% burned,
/// with about 300 review cards (per [ReferenceTier.scale]) due on [today];
/// 20 decks nested three levels; 2% of notes deleted with their history
/// kept; audio on 30% of Vocabulary notes.
///
/// Histories are made by the real scheduler and placed in time around
/// [today], so the collection looks the same whenever it is generated. The
/// same [seed] and [today] give the same collection. Notes are generated and
/// written in chunks, so the stress tier fits in memory.
Future<ReferenceSummary> writeReferenceCollection(
  Repositories repos,
  MediaRepository mediaRepo, {
  required ReferenceTier tier,
  required DateTime today,
  int seed = 0,
  void Function(int notesWritten, int notes)? onProgress,
}) async {
  final g = _Generator(seed, tier, today.toUtc());
  await g.writeSetup(repos);
  final total = 30000 * tier.scale;
  const chunk = 500;
  for (var start = 0; start < total; start += chunk) {
    final end = min(start + chunk, total);
    await repos.db.transaction(() async {
      for (var i = start; i < end; i++) {
        await g.writeNote(repos, mediaRepo, i);
      }
    });
    onProgress?.call(end, total);
  }
  return (
    id: g.collection.id,
    notes: total,
    deletedNotes: g.deletedNotes,
    cards: g.cards,
    reviews: g.reviews,
    dueToday: g.dueToday,
    media: g.media,
  );
}

enum _Target { newCard, learning, review, suspended, burned }

class _Generator {
  _Generator(int seed, this.tier, this.now)
    : random = Random(seed),
      ids = _IdSource(Random(seed ^ 0x5eed)) {
    collection = Collection(
      id: CollectionId.parse(ids.next()),
      name: 'Reference ${tier.name} $seed',
    );
    preset = Preset(
      id: PresetId.parse(ids.next()),
      collectionId: collection.id,
      name: 'Default',
      version: PresetVersion(id: PresetVersionId.parse(ids.next())),
    );
    settings = SchedulingSettings.fromPreset(
      preset.version,
      dayStart: collection.dayStart,
    );
    vocabulary = _noteType(
      'Vocabulary',
      ['Word', 'Reading', 'Meaning', 'Example'],
      [
        (
          'Recognition',
          basicTemplateSource(['Word', 'Reading', 'Meaning', 'Example']),
        ),
      ],
    );
    basic = _noteType(
      'Basic',
      ['Front', 'Back'],
      [
        ('Card 1', basicTemplateSource(['Front', 'Back'])),
      ],
    );
    reverse = _noteType(
      'Basic + Reverse',
      ['Front', 'Back'],
      [
        ('Forward', basicTemplateSource(['Front', 'Back'])),
        ('Backward', basicTemplateSource(['Back', 'Front'])),
      ],
    );
    cloze = _noteType('Cloze', ['Text', 'Extra'], [('Cloze', _clozeSource)]);
    decks = _deckTree();
    tags = [
      for (var i = 0; i < 50; i++)
        Tag(
          id: TagId.parse(ids.next()),
          collectionId: collection.id,
          name: 'tag$i',
        ),
    ];
    // Spread the due cards over the review cards: about 300 per scale.
    dueChance = 300 / (30000 * 1.35 * 0.70);
  }

  final ReferenceTier tier;
  final DateTime now;
  final Random random;
  final _IdSource ids;
  final engine = SchedulingEngine(
    SchedulerRegistry([const StepsSm2Scheduler()]),
  );
  late final Collection collection;
  late final Preset preset;
  late final SchedulingSettings settings;
  late final NoteType vocabulary, basic, reverse, cloze;
  late final List<Deck> decks;
  late final List<Tag> tags;
  late final double dueChance;

  var deletedNotes = 0, cards = 0, reviews = 0, dueToday = 0, media = 0;

  NoteType _noteType(
    String name,
    List<String> fields,
    List<(String, String)> templates,
  ) {
    final defs = [
      for (final (i, f) in fields.indexed)
        FieldDefinition(
          id: FieldDefinitionId.parse(ids.next()),
          name: f,
          isRequired: i == 0,
        ),
    ];
    return NoteType(
      id: NoteTypeId.parse(ids.next()),
      collectionId: collection.id,
      name: name,
      fields: defs,
      templates: [
        for (final (template, source) in templates)
          StudyCardTemplate(
            id: StudyCardTemplateId.parse(ids.next()),
            name: template,
            source: source,
          ),
      ],
      duplicateCheck: defs.first.id,
    );
  }

  static final _clozeSource = () {
    const clozed = MarkNode(
      'field',
      args: ['Text'],
      named: {'display': 'cloze', 'role': 'answer'},
    );
    return writeContent(const [
      MarkNode('front', content: [clozed]),
      TextNode('\n'),
      MarkNode(
        'back',
        content: [
          clozed,
          TextNode('\n'),
          MarkNode(
            'if',
            args: ['Extra'],
            content: [
              MarkNode('field', args: ['Extra'], named: {'role': 'example'}),
            ],
          ),
        ],
      ),
    ]);
  }();

  /// 4 top-level decks with 2 children each, and 8 grandchildren: 20 decks,
  /// parents before children.
  List<Deck> _deckTree() {
    Deck deck(String name, Deck? parent) => Deck(
      id: DeckId.parse(ids.next()),
      collectionId: collection.id,
      parentId: parent?.id,
      name: name,
    );
    final out = <Deck>[];
    for (var a = 0; a < 4; a++) {
      final top = deck('Deck $a', null);
      out.add(top);
      for (var b = 0; b < 2; b++) {
        final mid = deck('Deck $a.$b', top);
        out.add(mid);
        out.add(deck('Deck $a.$b.0', mid));
      }
    }
    return out;
  }

  Future<void> writeSetup(Repositories repos) async {
    await repos.collections.createCollection(collection, defaultPreset: preset);
    for (final t in [vocabulary, basic, reverse, cloze]) {
      await repos.noteTypes.createNoteType(t);
    }
    for (final d in decks) {
      await repos.collections.createDeck(d);
    }
    for (final t in tags) {
      await repos.tags.createTag(t);
    }
  }

  Future<void> writeNote(
    Repositories repos,
    MediaRepository mediaRepo,
    int i,
  ) async {
    final roll = random.nextDouble();
    final (type, values) = switch (roll) {
      < 0.6 => (vocabulary, await _vocabulary(mediaRepo, i)),
      < 0.8 => (basic, [_word(random), 'meaning $i']),
      < 0.9 => (reverse, [_word(random), 'meaning $i']),
      _ => (cloze, [_clozeText(i), random.nextBool() ? 'extra $i' : '']),
    };
    final fields = {for (final (j, f) in type.fields.indexed) f.id: values[j]};
    final note = Note(
      id: NoteId.parse(ids.next()),
      collectionId: collection.id,
      noteTypeId: type.id,
      fields: fields,
    );
    await repos.notes.createNote(note);
    for (var t = random.nextInt(4); t > 0; t--) {
      await repos.notes.addTag(note.id, tags[random.nextInt(tags.length)].id);
    }
    final deck = decks[random.nextInt(decks.length)];
    for (final made in cardsMade(type, fields)) {
      final target = _pickTarget();
      final card = StudyCard(
        noteId: note.id,
        templateId: made.template.id,
        deckId: deck.id,
        cloze: made.cloze,
        suspended: target == _Target.suspended,
      );
      await repos.cards.createCard(card);
      cards++;
      final (events, state) = _history(card.id, target);
      for (final e in events) {
        await repos.reviews.append(e);
      }
      reviews += events.length;
      if (state != null) await repos.cards.saveSchedulingState(state);
    }
    if (random.nextDouble() < 0.02) {
      await repos.notes.deleteNote(note.id);
      deletedNotes++;
    }
  }

  Future<List<String>> _vocabulary(MediaRepository mediaRepo, int i) async {
    final word = _word(random);
    var meaning = 'meaning $i';
    if (random.nextDouble() < 0.3) {
      final name = 'ref-audio-$i.mp3';
      await mediaRepo.addMedia(
        collection.id,
        Stream.value(_silentMp3(i)),
        name: name,
      );
      media++;
      meaning = '$meaning {audio $name}';
    }
    return [
      word,
      _word(random),
      meaning,
      random.nextBool() ? 'example $i' : '',
    ];
  }

  /// 2 to 5 cloze numbers, about 3.4 cards per note, so the tier lands near
  /// 40,000 cards.
  String _clozeText(int i) => [
    for (var n = 1, count = 2 + random.nextInt(4); n <= count; n++)
      '{cloze $n | ${_word(random)}}',
  ].join(' and ');

  _Target _pickTarget() => switch (random.nextDouble()) {
    < 0.15 => _Target.newCard,
    < 0.20 => _Target.learning,
    < 0.90 => _Target.review,
    < 0.95 => _Target.suspended,
    _ => _Target.burned,
  };

  static final _grades = [
    for (var i = 0; i < 10; i++) Grade.again,
    for (var i = 0; i < 8; i++) Grade.hard,
    for (var i = 0; i < 75; i++) Grade.good,
    for (var i = 0; i < 7; i++) Grade.easy,
  ];

  /// The history of a card that ends in [target], made by the scheduler
  /// from an arbitrary start, then moved by whole days to sit around [now].
  (List<ReviewEvent>, SchedulingState?) _history(
    StudyCardId card,
    _Target target,
  ) {
    if (target == _Target.newCard) return (const [], null);
    final length = switch (target) {
      _Target.learning => 1 + random.nextInt(25),
      _Target.review => 5 + random.nextInt(50),
      _Target.suspended => 3 + random.nextInt(30),
      _Target.burned => 10 + random.nextInt(60),
      _Target.newCard => 0,
    };
    final relearn = target == _Target.learning && random.nextBool();
    var state = engine.initial(card);
    var at = DateTime.utc(2000);
    final events = <ReviewEvent>[];

    void add(ReviewEventKind kind, Grade? grade) {
      final event = ReviewEvent(
        id: ReviewEventId.parse(ids.next()),
        studyCardId: card,
        kind: kind,
        at: at,
        utcOffset: Duration.zero,
        stateBefore: state.state,
        grade: grade,
        responseTime: grade == null
            ? null
            : Duration(milliseconds: 800 + random.nextInt(8000)),
        dueBefore: state.due,
        schedulerId: 'memuki.steps-sm2',
        schedulerVersion: const StepsSm2Scheduler().version,
        presetVersionId: preset.version.id,
      );
      final next = engine.apply(state, event, settings);
      events.add(event.copyWith(dueAfter: next.due));
      state = next;
      // The next review comes when the card is due, a little late.
      if (next.due case final due?) {
        final learning =
            next.state == StudyCardState.learning ||
            next.state == StudyCardState.relearning;
        at = due.add(
          learning
              ? Duration(minutes: random.nextInt(10))
              : Duration(hours: random.nextInt(48)),
        );
      }
    }

    Grade pick() => _grades[random.nextInt(_grades.length)];

    if (target == _Target.learning && !relearn) {
      // A new card still in its learning steps.
      for (var n = 1 + random.nextInt(2); n > 0; n--) {
        add(
          ReviewEventKind.review,
          random.nextBool() ? Grade.again : Grade.good,
        );
      }
    } else {
      // Past its planned length, a history ends at a random review card, so
      // review intervals range from young to mature.
      for (var n = 0; ; n++) {
        if (n >= length &&
            (target == _Target.burned ||
                (state.state == StudyCardState.review &&
                    random.nextDouble() < 0.15))) {
          break;
        }
        var grade = pick();
        if (target != _Target.burned) {
          // Stop short of the automatic burn at the threshold: a review card
          // about to pass it lapses while its history is shorter than
          // planned, as struggling cards do, and otherwise ends it as a
          // mature card.
          final trial = engine.apply(
            state,
            ReviewEvent(
              id: ReviewEventId.parse(ids.peek()),
              studyCardId: card,
              kind: ReviewEventKind.review,
              at: at,
              utcOffset: Duration.zero,
              stateBefore: state.state,
              grade: grade,
              schedulerId: 'memuki.steps-sm2',
              schedulerVersion: const StepsSm2Scheduler().version,
              presetVersionId: preset.version.id,
            ),
            settings,
          );
          if (trial.state == StudyCardState.burned) {
            if (state.state == StudyCardState.review && n >= length) break;
            grade = Grade.again;
          }
        }
        add(ReviewEventKind.review, grade);
        if (state.state == StudyCardState.burned) break;
        if (n > length + 40) break; // Safety: a run of lapses.
      }
      if (target == _Target.burned && state.state != StudyCardState.burned) {
        add(ReviewEventKind.burn, null);
      }
      if (relearn) add(ReviewEventKind.review, Grade.again);
    }

    // Move the history so it ends before now. Only some learning cards were
    // studied today; everything else was last studied a day or more ago, so
    // today's history stays the size of a real day's.
    final last = events.last.at;
    final dayAgo = now.subtract(const Duration(days: 1));
    final DateTime targetLast;
    switch (target) {
      case _Target.review when state.due != null:
        final interval = state.due!.difference(last);
        final hours = interval.inHours;
        targetLast = switch (random.nextDouble() < dueChance) {
          // Due today: it fell due in the last three days.
          true => _earlier(
            dayAgo,
            now
                .subtract(Duration(hours: random.nextInt(72)))
                .subtract(interval),
          ),
          // Due from tomorrow on, studied a day or more ago.
          false when hours > 48 =>
            now
                .subtract(interval)
                .add(Duration(hours: 24 + random.nextInt(hours - 47))),
          // Too short an interval for that: studied today.
          false => now.subtract(Duration(minutes: random.nextInt(600))),
        };
      case _Target.learning when random.nextDouble() < 0.1:
        targetLast = now.subtract(Duration(minutes: 30 + random.nextInt(600)));
      case _Target.learning:
        targetLast = dayAgo.subtract(Duration(hours: random.nextInt(24 * 13)));
      default:
        targetLast = dayAgo.subtract(Duration(hours: random.nextInt(24 * 365)));
    }
    // Whole days keep the scheduler's day boundaries in place; rounding down
    // keeps the last event no later than intended.
    final days = Duration(
      days: (targetLast.difference(last).inMinutes / (24 * 60)).floor(),
    );
    DateTime? move(DateTime? t) => t?.add(days);
    if (target == _Target.review && !move(state.due)!.isAfter(now)) dueToday++;
    return (
      [
        for (final e in events)
          e.copyWith(
            at: e.at.add(days),
            dueBefore: move(e.dueBefore),
            dueAfter: move(e.dueAfter),
          ),
      ],
      state.copyWith(due: move(state.due)),
    );
  }
}

/// A quarter second of silence as MP3 (MPEG-1 Layer III, 32 kbit/s, 44.1 kHz,
/// mono; an all-zero frame body decodes to silence), with an ID3v1 tag that
/// makes each file distinct.
List<int> _silentMp3(int i) {
  const frame = [0xFF, 0xFB, 0x10, 0xC4];
  final tag = List.filled(128, 0)
    ..setAll(0, 'TAGmemuki placeholder $i'.codeUnits);
  return [
    for (var f = 0; f < 10; f++) ...[...frame, ...List.filled(100, 0)],
    ...tag,
  ];
}

DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

/// UUIDv7 strings from a seeded random source, a millisecond apart.
class _IdSource {
  _IdSource(this._random);

  static const _uuid = Uuid();
  static final _epoch = DateTime.utc(2026).millisecondsSinceEpoch;

  final Random _random;
  var _millis = _epoch;

  String next() => _uuid.v7(
    config: V7Options(_millis++, [
      for (var i = 0; i < 10; i++) _random.nextInt(256),
    ]),
  );

  /// An ID for a throwaway value, without using up the sequence.
  String peek() => _uuid.v7(config: V7Options(_millis, List.filled(10, 0)));
}

const _kana = 'あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわん';

String _word(Random random) => String.fromCharCodes([
  for (var i = 1 + random.nextInt(4); i > 0; i--)
    _kana.codeUnitAt(random.nextInt(_kana.length)),
]);
