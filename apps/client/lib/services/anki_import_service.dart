import '../domain/collection.dart';
import '../domain/content/content_node.dart';
import '../domain/content/content_writer.dart';
import '../domain/ids.dart';
import '../domain/note.dart';
import '../domain/note_type.dart';
import '../domain/review.dart';
import '../domain/study_card.dart';
import '../import/anki/anki_fields.dart';
import '../import/anki/anki_import_plan.dart';
import '../import/anki/anki_package.dart';
import '../scheduler/anki_history_scheduler.dart';
import '../scheduler/scheduler_registry.dart';
import '../scheduler/steps_sm2/steps_sm2_config.dart';
import '../storage/database.dart';
import '../storage/repositories/collection_repository.dart';
import '../storage/repositories/media_repository.dart';
import '../storage/repositories/note_repository.dart';
import '../storage/repositories/note_type_repository.dart';
import '../storage/repositories/preset_repository.dart';
import '../storage/repositories/review_repository.dart';
import '../storage/repositories/study_card_repository.dart';
import '../storage/repositories/tag_repository.dart';

/// What an import brought in.
typedef AnkiImportResult = ({
  CollectionId collectionId,
  int notes,
  int cards,
  int reviews,
  int media,
  int missingMedia,

  /// Of [notes]: those an earlier import brought, and of them the ones
  /// whose fields changed.
  int existingNotes,
  int updatedNotes,
});

/// What an import would bring into a collection: [notes], [cards] and
/// [reviews] it does not have yet, and [existingNotes] an earlier import
/// brought, which are updated instead of added again.
typedef AnkiImportPreview = ({
  int notes,
  int cards,
  int reviews,
  int existingNotes,
});

/// The part of an import that is running.
enum AnkiImportPhase { media, notes, tags }

/// How far an import is: [done] of [total] in [phase], and the share of
/// all its work done, from 0 to 1.
typedef AnkiImportProgress = ({
  AnkiImportPhase phase,
  int done,
  int total,
  double overall,
});

/// Writes an [AnkiImportPlan] into a collection through the repositories,
/// with each card's Anki progress: its review log as history, and its
/// current state as a reschedule event.
class AnkiImportService {
  AnkiImportService({
    required this._db,
    required this._collections,
    required this._tags,
    required this._noteTypes,
    required this._notes,
    required this._presets,
    required this._cards,
    required this._reviews,
    required this._media,
    required this._schedulers,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final MemukiDatabase _db;
  final CollectionRepository _collections;
  final TagRepository _tags;
  final NoteTypeRepository _noteTypes;
  final NoteRepository _notes;
  final PresetRepository _presets;
  final StudyCardRepository _cards;
  final ReviewRepository _reviews;
  final MediaRepository _media;
  final SchedulerRegistry _schedulers;
  final DateTime Function() _now;

  /// Imports [plan] into the collection [into], or into a new collection
  /// named [newCollection]. [onProgress] hears every few items, after
  /// which the import pauses for a frame so progress can be drawn.
  Future<AnkiImportResult> run(
    AnkiImportPlan plan, {
    CollectionId? into,
    String? newCollection,
    void Function(AnkiImportProgress progress)? onProgress,
  }) async {
    assert((into == null) != (newCollection == null));
    final pkg = plan.package;
    final collectionId = into ?? CollectionId.generate();
    if (newCollection != null) {
      await _collections.createCollection(
        Collection(id: collectionId, name: newCollection),
      );
    }
    final preset = await _presets.defaultPreset(collectionId);
    final scheduler = _schedulers.latest(preset.version.schedulerId);
    final steps = StepsSm2Config.fromJson(preset.version.schedulerConfig);

    final types = {for (final t in plan.included) t.type.id: t};
    final notes = [
      for (final n in pkg.notes)
        if (types.containsKey(n.noteTypeId)) n,
    ];
    final noteIds = {for (final n in notes) n.id};
    final cardsByNote = <int, List<AnkiCard>>{};
    for (final c in pkg.cards) {
      if (noteIds.contains(c.noteId)) (cardsByNote[c.noteId] ??= []).add(c);
    }
    final reviewsByCard = <int, List<AnkiReview>>{};
    for (final r in pkg.reviews) {
      (reviewsByCard[r.cardId] ??= []).add(r);
    }

    final decks = await _importDecks(plan, collectionId);
    final mediaNames = {
      for (final n in notes)
        for (final f in n.fields) ...ankiMediaRefs(f),
    };
    // Media, notes and tags each count as one unit per item.
    final units = mediaNames.length + notes.length;
    var unitsDone = 0;
    Future<void> report(AnkiImportPhase phase, int done, int total) async {
      final isLast = done == total;
      unitsDone++;
      if (done % 25 != 0 && !isLast) return;
      onProgress?.call((
        phase: phase,
        done: done,
        total: total,
        overall: units == 0 ? 1 : (unitsDone / units).clamp(0, 1),
      ));
      await Future<void>.delayed(Duration.zero);
    }

    final (:media, :missing) = await _importMedia(
      pkg,
      mediaNames,
      collectionId,
      (done) => report(AnkiImportPhase.media, done, mediaNames.length),
    );
    // Each Anki note type's Memuki type, and by Anki position the field and
    // template its fields and cards go to.
    final targets =
        <
          int,
          ({
            NoteType type,
            List<FieldDefinitionId?> fields,
            List<StudyCardTemplateId?> templates,
          })
        >{};
    final builtIns = <NoteTypeId, NoteType>{};
    for (final t in types.values) {
      if (t.mapping case final m?) {
        var type = m.target;
        if (m.create) {
          type = builtIns[type.id] ??= await _createBuiltIn(type, collectionId);
        }
        targets[t.type.id] = (
          type: type,
          fields: m.fields,
          templates: m.templates,
        );
      } else {
        final type = await _importNoteType(t, collectionId);
        targets[t.type.id] = (
          type: type,
          fields: [for (final f in type.fields) f.id],
          templates: [for (final x in type.templates) x.id],
        );
      }
    }

    final furiganaFields = {
      for (final t in types.values) t.type.id: _furiganaFields(t.type),
    };
    final tagIds = <String, TagId>{};
    final tagged = <TagId, List<NoteId>>{};
    final importedAt = _now().toUtc();
    var cardCount = 0;
    var reviewCount = 0;
    const chunk = 200;
    var notesDone = 0;
    // Notes an earlier import brought, by `anki:<guid>`, to update instead
    // of adding again.
    final known = into == null
        ? const <String, ({Note note, DateTime changed})>{}
        : await _notes.notesBySource(collectionId, 'anki:');
    var existingCount = 0;
    var updatedCount = 0;
    for (var start = 0; start < notes.length; start += chunk) {
      final group = notes.skip(start).take(chunk).toList();
      final newNotes = <Note>[];
      final newCards = <StudyCard>[];
      final events = <ReviewEvent>[];
      final states = <SchedulingState>[];
      final cardIds = <StudyCardId>{};
      final updated = <Note>[];
      final existingCards = {
        for (final c in await _cards.cardsOfNotes([
          for (final a in group) ?known['anki:${a.guid}']?.note.id,
        ]))
          c.id,
      };
      final history = await _reviews.eventsOf(existingCards);
      for (final anki in group) {
        final target = targets[anki.noteTypeId]!;
        final cloze = types[anki.noteTypeId]!.type.isCloze;
        final furigana = furiganaFields[anki.noteTypeId]!;
        final old = known['anki:${anki.guid}'];
        // shortcut: a note an earlier import put in another note type is
        // left as it is; move it when re-importing needs to change types.
        if (old != null && old.note.noteTypeId != target.type.id) continue;
        if (old != null) existingCount++;
        final noteId = old?.note.id ?? NoteId.generate();
        final values = _fieldValues(
          anki,
          target.fields,
          (i, value) => convertAnkiField(
            value,
            (n) => media[n],
            furigana: furigana.contains(i),
          ),
        );
        if (old == null) {
          newNotes.add(
            Note(
              id: noteId,
              collectionId: collectionId,
              noteTypeId: target.type.id,
              fields: values,
              source: SourceAttribution(
                kind: SourceKind.import,
                reference: 'anki:${anki.guid}',
              ),
            ),
          );
        } else if (anki.modifiedSecs * 1000 >
            old.changed.millisecondsSinceEpoch) {
          // Anki changed it last: its values replace those of the fields it
          // maps to, and the note's other fields stay.
          final merged = {...old.note.fields}
            ..removeWhere((id, _) => target.fields.contains(id))
            ..addAll(values);
          if (merged.length != old.note.fields.length ||
              merged.entries.any((e) => old.note.fields[e.key] != e.value)) {
            updated.add(old.note.copyWith(fields: merged));
          }
        }
        for (final tag in anki.tags) {
          final id = tagIds[tag.toLowerCase()] ??= await _tag(
            collectionId,
            tag,
          );
          (tagged[id] ??= []).add(noteId);
        }
        for (final card in cardsByNote[anki.id] ?? const <AnkiCard>[]) {
          final deck = decks[AnkiImportPlan.deckOf(card)];
          final templateId = target.templates.elementAtOrNull(
            cloze ? 0 : card.ord,
          );
          if (deck == null || templateId == null) continue;
          final studyCard = StudyCard(
            noteId: noteId,
            templateId: templateId,
            deckId: deck,
            cloze: cloze ? card.ord + 1 : 0,
            suspended: card.queue == -1,
          );
          // Two Anki templates mapped onto one make one card, the first.
          if (!cardIds.add(studyCard.id)) continue;
          final exists = existingCards.contains(studyCard.id);
          if (!exists) newCards.add(studyCard);
          reviewCount += _importProgress(
            pkg,
            card,
            studyCard.id,
            reviewsByCard[card.id] ?? const [],
            events,
            states,
            known: history.ids,
            latest: exists ? history.latest[studyCard.id] : null,
            existing: exists,
            presetVersion: preset.version.id,
            steps: steps,
            scheduler: (scheduler.id, scheduler.version),
            importedAt: importedAt,
          );
        }
      }
      await _db.transaction(() async {
        await _notes.createNotes(newNotes);
        for (final note in updated) {
          await _notes.updateNote(note);
        }
        await _cards.createCards(newCards);
        await _reviews.appendAll(events);
        await _cards.saveSchedulingStates(states);
      });
      cardCount += newCards.length;
      updatedCount += updated.length;
      for (final _ in group) {
        await report(AnkiImportPhase.notes, ++notesDone, notes.length);
      }
    }
    var tagsDone = 0;
    for (final MapEntry(key: tag, value: ids) in tagged.entries) {
      await _notes.addTagToNotes(ids, tag);
      onProgress?.call((
        phase: AnkiImportPhase.tags,
        done: ++tagsDone,
        total: tagged.length,
        overall: 1,
      ));
    }
    return (
      collectionId: collectionId,
      existingNotes: existingCount,
      updatedNotes: updatedCount,
      notes: notes.length,
      cards: cardCount,
      reviews: reviewCount,
      media: media.length,
      missingMedia: missing,
    );
  }

  /// What importing [plan] into [into] would bring, without writing
  /// anything. Into a new collection, that is everything the plan holds.
  Future<AnkiImportPreview> preview(
    AnkiImportPlan plan, {
    CollectionId? into,
  }) async {
    final pkg = plan.package;
    final types = {for (final t in plan.included) t.type.id: t};
    final known = into == null
        ? const <String, ({Note note, DateTime changed})>{}
        : await _notes.notesBySource(into, 'anki:');
    final existingCards = into == null
        ? const <StudyCardId>{}
        : {
            for (final c in await _cards.cardsOfNotes([
              for (final k in known.values) k.note.id,
            ]))
              c.id,
          };
    final events = into == null
        ? const <ReviewEventId>{}
        : (await _reviews.eventsOf(existingCards)).ids;
    final cardsByNote = <int, List<AnkiCard>>{};
    for (final c in pkg.cards) {
      (cardsByNote[c.noteId] ??= []).add(c);
    }
    final reviewsByCard = <int, List<AnkiReview>>{};
    for (final r in pkg.reviews) {
      if (_grade(r, pkg.schedulerVersion) != null) {
        (reviewsByCard[r.cardId] ??= []).add(r);
      }
    }
    var notes = 0, existing = 0, cards = 0, reviews = 0;
    for (final anki in pkg.notes) {
      final t = types[anki.noteTypeId];
      if (t == null) continue;
      final old = known['anki:${anki.guid}'];
      final mapping = t.mapping;
      // A note of an earlier import stays in its type; see run.
      if (old != null && old.note.noteTypeId != mapping?.target.id) {
        existing++;
        continue;
      }
      if (old == null) notes++;
      if (old != null) existing++;
      for (final card in cardsByNote[anki.id] ?? const <AnkiCard>[]) {
        final ord = t.type.isCloze ? 0 : card.ord;
        final template = mapping == null
            ? (ord < t.type.templates.length ? 0 : null)
            : mapping.templates.elementAtOrNull(ord);
        if (template == null) continue;
        final log = reviewsByCard[card.id] ?? const <AnkiReview>[];
        if (old == null) {
          cards++;
          reviews += log.length;
          continue;
        }
        final id = StudyCardId.derive(
          old.note.id,
          mapping!.templates[ord]!,
          cloze: t.type.isCloze ? card.ord + 1 : 0,
        );
        if (!existingCards.contains(id)) cards++;
        reviews += log
            .where((r) => !events.contains(ReviewEventId.derive(id, r.id)))
            .length;
      }
    }
    return (
      notes: notes,
      cards: cards,
      reviews: reviews,
      existingNotes: existing,
    );
  }

  /// Creates the planned decks, or finds them by name in an existing
  /// collection. Returns the Memuki deck of each Anki deck ID.
  Future<Map<int, DeckId>> _importDecks(
    AnkiImportPlan plan,
    CollectionId collectionId,
  ) async {
    final existing = await _collections.decks(collectionId);
    final byPath = <String, DeckId>{};
    String path(Deck d) {
      final parent = existing.where((e) => e.id == d.parentId).firstOrNull;
      return parent == null ? d.name : '${path(parent)}::${d.name}';
    }

    for (final d in existing) {
      byPath[path(d).toLowerCase()] = d.id;
    }
    final result = <int, DeckId>{};
    for (final planned in plan.decks) {
      final parts = planned.deck.name.split('::');
      DeckId? parent;
      for (var i = 0; i < parts.length; i++) {
        final key = parts.take(i + 1).join('::').toLowerCase();
        parent = byPath[key] ??= await () async {
          final deck = Deck(
            id: DeckId.generate(),
            collectionId: collectionId,
            parentId: parent,
            name: parts[i],
          );
          await _collections.createDeck(deck);
          return deck.id;
        }();
      }
      result[planned.deck.id] = parent!;
    }
    return result;
  }

  /// Adds the media the notes refer to. Returns each Anki name's Memuki
  /// name, and how many referenced files the package lacks.
  Future<({Map<String, String> media, int missing})> _importMedia(
    AnkiPackage pkg,
    Set<String> names,
    CollectionId collectionId,
    Future<void> Function(int done) onFile,
  ) async {
    final result = <String, String>{};
    var missing = 0;
    var done = 0;
    const chunk = 100;
    final all = names.toList();
    for (var start = 0; start < all.length; start += chunk) {
      final files = <({List<int> bytes, String name})>[];
      for (final name in all.skip(start).take(chunk)) {
        if (pkg.readMedia(name) case final bytes?) {
          files.add((bytes: bytes, name: name));
        } else {
          missing++;
        }
      }
      final assets = await _media.addMediaBatch(collectionId, files);
      for (final (i, asset) in assets.indexed) {
        result[files[i].name] = asset.originalName ?? files[i].name;
      }
      for (var k = 0; k < chunk && done < all.length; k++) {
        await onFile(++done);
      }
    }
    return (media: result, missing: missing);
  }

  Future<NoteType> _importNoteType(
    PlannedNoteType planned,
    CollectionId collectionId,
  ) async {
    final anki = planned.type;
    final clozeField = anki.isCloze
        ? (RegExp(r'\{\{cloze:([^}]+)\}\}')
              .firstMatch(anki.templates.firstOrNull?.front ?? '')?[1])
        : null;
    final type = NoteType(
      id: NoteTypeId.generate(),
      collectionId: collectionId,
      name: anki.name,
      fields: [
        for (final name in anki.fields)
          FieldDefinition(id: FieldDefinitionId.generate(), name: name),
      ],
      templates: [
        for (final layout
            in anki.isCloze ? planned.layouts.take(1) : planned.layouts)
          StudyCardTemplate(
            id: StudyCardTemplateId.generate(),
            name: layout.name,
            source: _templateSource(anki.fields, layout, clozeField),
          ),
      ],
    );
    await _noteTypes.createNoteType(type);
    return type;
  }

  /// Creates [builtIn], a built-in note type picked as a mapping target,
  /// in the collection.
  Future<NoteType> _createBuiltIn(
    NoteType builtIn,
    CollectionId collectionId,
  ) async {
    final type = builtIn.copyWith(collectionId: collectionId);
    await _noteTypes.createNoteType(type);
    return type;
  }

  /// [anki]'s field values by the field each goes to in [fields], by
  /// position; values going to the same field are joined by line breaks.
  static Map<FieldDefinitionId, String> _fieldValues(
    AnkiNote anki,
    List<FieldDefinitionId?> fields,
    String Function(int index, String value) convert,
  ) {
    final values = <FieldDefinitionId, String>{};
    for (final (i, value) in anki.fields.indexed) {
      final id = fields.elementAtOrNull(i);
      if (id == null) continue;
      final v = convert(i, value);
      if (v.isEmpty) continue;
      values[id] = values[id] == null ? v : '${values[id]}\n$v';
    }
    return values;
  }

  /// A template placing [layout]'s fields in the Anki field order, the
  /// first on each side as its prompt or answer; [clozeField] shows as a
  /// cloze on both sides.
  static String _templateSource(
    List<String> fields,
    CardLayout layout,
    String? clozeField,
  ) {
    List<ContentNode> side(
      Set<String> names,
      String role, {
      bool cloze = false,
    }) {
      final placed = [
        if (cloze && clozeField != null)
          ContentNode.mark(
            'field',
            args: [clozeField],
            named: const {'display': 'cloze', 'role': 'answer'},
          ),
        for (final (i, name) in [
          for (final f in fields)
            if (names.contains(f) && f != clozeField) f,
        ].indexed)
          ContentNode.mark(
            'field',
            args: [name],
            named: {if (i == 0 && clozeField == null) 'role': role},
          ),
      ];
      return [
        for (final (i, node) in placed.indexed) ...[
          if (i > 0) const ContentNode.text('\n'),
          node,
        ],
      ];
    }

    return writeContent([
      ContentNode.mark(
        'front',
        content: side(layout.front, 'prompt', cloze: true),
      ),
      const ContentNode.text('\n'),
      ContentNode.mark(
        'back',
        content: side(layout.back, 'answer', cloze: true),
      ),
    ]);
  }

  Future<TagId> _tag(CollectionId collectionId, String name) async {
    final existing = await _tags.tags(collectionId);
    TagId? parent;
    for (final part in name.split('::').where((p) => p.isNotEmpty)) {
      final found = existing.where(
        (t) =>
            t.parentId == parent && t.name.toLowerCase() == part.toLowerCase(),
      );
      if (found.firstOrNull case final tag?) {
        parent = tag.id;
        continue;
      }
      final tag = Tag(
        id: TagId.generate(),
        collectionId: collectionId,
        parentId: parent,
        name: part,
      );
      await _tags.createTag(tag);
      existing.add(tag);
      parent = tag.id;
    }
    return parent!;
  }

  /// Adds [card]'s review log to [events], leaving out reviews already in
  /// [known], and, unless it is new, its current state to [events] and
  /// [states]. For an [existing] card the state comes only if Anki's last
  /// review is after [latest], the card's latest event, so studying in
  /// either app counts. Returns the number of reviews recorded.
  int _importProgress(
    AnkiPackage pkg,
    AnkiCard card,
    StudyCardId cardId,
    List<AnkiReview> log,
    List<ReviewEvent> events,
    List<SchedulingState> states, {
    required Set<ReviewEventId> known,
    required DateTime? latest,
    required bool existing,
    required PresetVersionId presetVersion,
    required StepsSm2Config steps,
    required (String, int) scheduler,
    required DateTime importedAt,
  }) {
    var recorded = 0;
    var first = true;
    for (final r in log) {
      final grade = _grade(r, pkg.schedulerVersion);
      if (grade == null) continue;
      final at = DateTime.fromMillisecondsSinceEpoch(r.id, isUtc: true);
      final id = ReviewEventId.derive(cardId, r.id);
      final stateBefore = switch (r.type) {
        0 when first => StudyCardState.newCard,
        0 => StudyCardState.learning,
        2 => StudyCardState.relearning,
        _ => StudyCardState.review,
      };
      first = false;
      if (known.contains(id)) continue;
      events.add(
        ReviewEvent(
          id: id,
          studyCardId: cardId,
          kind: ReviewEventKind.review,
          at: at,
          utcOffset: _offset(at),
          stateBefore: stateBefore,
          grade: grade,
          responseTime: Duration(milliseconds: r.timeMs.clamp(0, 1 << 31)),
          dueAfter: switch (r.interval) {
            > 0 => at.add(Duration(days: r.interval)),
            < 0 => at.add(Duration(seconds: -r.interval)),
            _ => null,
          },
          schedulerId: const AnkiHistoryScheduler().id,
          schedulerVersion: const AnkiHistoryScheduler().version,
          presetVersionId: presetVersion,
        ),
      );
      recorded++;
    }
    if (existing) {
      final ankiLast = log.isEmpty
          ? null
          : DateTime.fromMillisecondsSinceEpoch(log.last.id, isUtc: true);
      if (ankiLast == null || latest != null && !ankiLast.isAfter(latest)) {
        return recorded;
      }
    }

    // A card reset to new in Anki still needs an event if it has history,
    // or replaying that history would leave it with reviews counted.
    final to =
        _state(card, pkg, steps) ??
        (recorded == 0
            ? null
            : (
                state: RescheduledState(
                  state: StudyCardState.newCard,
                  lapses: card.lapses,
                  reviewCount: card.reps,
                ),
                due: null,
              ));
    if (to == null) return recorded;
    final event = ReviewEvent(
      id: ReviewEventId.generate(),
      studyCardId: cardId,
      kind: ReviewEventKind.reschedule,
      at: importedAt,
      utcOffset: _offset(importedAt),
      // Imported reviews replay without changing the state.
      stateBefore: StudyCardState.newCard,
      dueAfter: to.due,
      rescheduledTo: to.state,
      schedulerId: scheduler.$1,
      schedulerVersion: scheduler.$2,
      presetVersionId: presetVersion,
    );
    events.add(event);
    final s = to.state;
    states.add(
      SchedulingState(
        studyCardId: cardId,
        state: s.state,
        due: to.due,
        interval: s.interval,
        ease: s.ease,
        step: s.step,
        lapses: s.lapses,
        reviewCount: s.reviewCount,
        lastEventId: event.id,
      ),
    );
    return recorded;
  }

  /// The fields, by position, that [type]'s templates show with
  /// `furigana:`, `kana:` or `kanji:`, so whose `漢字[かんじ]` is a reading.
  static Set<int> _furiganaFields(AnkiNoteType type) {
    final names = {
      for (final t in type.templates)
        for (final m in RegExp(
          r'\{\{[^{}]*\b(?:furigana|kana|kanji):([^{}:]+)\}\}',
        ).allMatches(t.front + t.back))
          m[1]!.trim(),
    };
    return {
      for (final (i, name) in type.fields.indexed)
        if (names.contains(name)) i,
    };
  }

  /// The preset step a learning or relearning card is on: as many steps
  /// from the end as it has left in Anki, whose `left` keeps that count in
  /// its last three digits.
  static int _step(AnkiCard card, StudyCardState state, StepsSm2Config c) {
    final steps = switch (state) {
      StudyCardState.learning => c.learningSteps,
      StudyCardState.relearning => c.relearningSteps,
      _ => const <Duration>[],
    };
    if (steps.isEmpty) return 0;
    final left = card.left % 1000;
    return (steps.length - left).clamp(0, steps.length - 1);
  }

  static Duration _offset(DateTime at) => at.toLocal().timeZoneOffset;

  /// The grade of an Anki review, or null for entries that are not
  /// reviews, such as manual due-date changes.
  static Grade? _grade(AnkiReview r, int schedulerVersion) {
    if (r.ease < 1 || r.ease > 4 || r.type > 3) return null;
    // The v1 scheduler had three buttons while learning: Again, Good, Easy.
    if (schedulerVersion == 1 && (r.type == 0 || r.type == 2)) {
      return const [Grade.again, Grade.good, Grade.easy][r.ease.clamp(1, 3) -
          1];
    }
    return Grade.values[r.ease - 1];
  }

  /// [card]'s Anki state, or null for a new card.
  static ({RescheduledState state, DateTime? due})? _state(
    AnkiCard card,
    AnkiPackage pkg,
    StepsSm2Config config,
  ) {
    final state = switch (card.type) {
      1 => StudyCardState.learning,
      2 => StudyCardState.review,
      3 => StudyCardState.relearning,
      _ => null,
    };
    if (state == null) return null;
    final due = card.originalDeckId != 0 && card.originalDue != 0
        ? card.originalDue
        : card.due;
    // Queue 1 counts in epoch seconds; the others in Anki days.
    final dueAt = card.queue == 1 || (card.queue < 0 && due > 1000000000)
        ? DateTime.fromMillisecondsSinceEpoch(due * 1000, isUtc: true)
        : pkg.dayStart(due).toUtc();
    final graduated = state != StudyCardState.learning;
    return (
      state: RescheduledState(
        state: state,
        step: _step(card, state, config),
        interval: graduated ? Duration(days: card.interval) : Duration.zero,
        ease: graduated && card.factor > 0 ? card.factor / 1000 : null,
        lapses: card.lapses,
        reviewCount: card.reps,
      ),
      due: dueAt,
    );
  }
}
