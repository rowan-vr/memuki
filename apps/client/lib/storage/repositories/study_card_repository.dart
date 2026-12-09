import 'package:drift/drift.dart';

import '../../domain/ids.dart';
import '../../domain/invariants.dart';
import '../../domain/review.dart';
import '../../domain/study_card.dart';
import '../converters.dart';
import '../database.dart';
import '../sync/change_recorder.dart';
import 'repository_exceptions.dart';
import 'tree_queries.dart';
import 'visibility.dart';

/// Cards and their scheduling state.
class StudyCardRepository {
  StudyCardRepository(this._db)
    : _changes = ChangeRecorder(_db),
      _deckTree = TreeQueries(_db, _db.decks, deckIdConverter);

  final MemukiDatabase _db;
  final ChangeRecorder _changes;
  final TreeQueries<DeckId> _deckTree;

  Future<StudyCard?> card(StudyCardId id) async {
    final row = await _cardRow(id);
    return row == null ? null : _card(row);
  }

  /// The visible cards among [ids].
  Future<List<StudyCard>> cards(Iterable<StudyCardId> ids) =>
      (_db.select(_db.studyCards)
            ..where((c) => c.id.isInValues(ids) & _db.isVisibleCard(c.id)))
          .map(_card)
          .get();

  Future<List<StudyCard>> cardsOfNote(NoteId noteId) =>
      (_db.select(_db.studyCards)..where(
            (c) => c.noteId.equalsValue(noteId) & _db.isVisibleCard(c.id),
          ))
          .map(_card)
          .get();

  /// The cards of [noteIds].
  Future<List<StudyCard>> cardsOfNotes(Iterable<NoteId> noteIds) =>
      (_db.select(_db.studyCards)..where(
            (c) => c.noteId.isInValues(noteIds) & _db.isVisibleCard(c.id),
          ))
          .map(_card)
          .get();

  /// Cards in [deckId], and in the decks below it if [includeSubdecks].
  Future<List<StudyCard>> cardsInDeck(
    DeckId deckId, {
    bool includeSubdecks = false,
  }) async =>
      (await _cardsInDeckQuery(deckId, includeSubdecks)).map(_card).get();

  Stream<List<StudyCard>> watchCardsInDeck(
    DeckId deckId, {
    bool includeSubdecks = false,
  }) async* {
    yield* (await _cardsInDeckQuery(
      deckId,
      includeSubdecks,
    )).map(_card).watch();
  }

  /// The cards in [deckId] and the decks below it that a study queue can
  /// show at [now], with their scheduling state: cards that are not
  /// suspended or buried, and that are new, or due before [dueBefore] and
  /// not burned. Oldest note first and a note's cards in template order. The
  /// state is null for a card that has none saved.
  Future<List<(StudyCard, SchedulingState?)>> queueCandidates(
    DeckId deckId, {
    required DateTime now,
    required DateTime dueBefore,
  }) async => queueCandidatesIn(
    (await _deckTree.subtree(deckId)).toList(),
    now: now,
    dueBefore: dueBefore,
  );

  /// The cards in [deckIds] that a study queue can show, as
  /// [queueCandidates] does.
  Future<List<(StudyCard, SchedulingState?)>> queueCandidatesIn(
    List<DeckId> deckIds, {
    required DateTime now,
    required DateTime dueBefore,
  }) async {
    final millis = const UtcMillisConverter().toSql;
    final cards = _db.studyCards;
    final templates = _db.studyCardTemplates;
    final states = _db.schedulingStates;
    final query =
        _db.select(cards).join([
            innerJoin(templates, templates.id.equalsExp(cards.templateId)),
            leftOuterJoin(states, states.studyCardId.equalsExp(cards.id)),
          ])
          ..where(
            cards.deckId.isInValues(deckIds) &
                _db.isVisibleCard(cards.id) &
                cards.suspended.not() &
                (cards.buriedUntil.isNull() |
                    cards.buriedUntil.isSmallerOrEqualValue(millis(now))) &
                (states.studyCardId.isNull() |
                    states.state.equalsValue(StudyCardState.newCard) |
                    (states.state.equalsValue(StudyCardState.burned).not() &
                        states.due.isSmallerThanValue(millis(dueBefore)))),
          )
          // Note IDs are UUIDv7, so they sort by creation time.
          ..orderBy([
            OrderingTerm(expression: cards.noteId),
            OrderingTerm(expression: templates.position),
          ]);
    return [
      for (final row in await query.get())
        (
          _card(row.readTable(cards)),
          switch (row.readTableOrNull(states)) {
            final state? => _state(state),
            null => null,
          },
        ),
    ];
  }

  /// The burned cards in [deckId] and the decks below it that are not
  /// suspended, or buried at [now], the ones whose last review, burn, or
  /// unburn is oldest first.
  Future<List<StudyCardId>> burnedCards(
    DeckId deckId, {
    required DateTime now,
  }) async {
    final millis = const UtcMillisConverter().toSql;
    final deckIds = (await _deckTree.subtree(deckId)).toList();
    final cards = _db.studyCards;
    final states = _db.schedulingStates;
    final query =
        _db.select(cards).join([
            innerJoin(states, states.studyCardId.equalsExp(cards.id)),
          ])
          ..where(
            cards.deckId.isInValues(deckIds) &
                _db.isVisibleCard(cards.id) &
                cards.suspended.not() &
                (cards.buriedUntil.isNull() |
                    cards.buriedUntil.isSmallerOrEqualValue(millis(now))) &
                states.state.equalsValue(StudyCardState.burned),
          )
          // Event IDs are UUIDv7, so they sort by time.
          ..orderBy([OrderingTerm(expression: states.lastEventId)]);
    return [for (final row in await query.get()) row.readTable(cards).id];
  }

  /// How many burned cards each of [deckIds] holds itself, counted as
  /// [burnedCards] does. Decks without any are left out.
  Future<Map<DeckId, int>> burnedCounts(
    List<DeckId> deckIds, {
    required DateTime now,
  }) async {
    final millis = const UtcMillisConverter().toSql;
    final cards = _db.studyCards;
    final states = _db.schedulingStates;
    final count = cards.id.count();
    final query =
        _db.selectOnly(cards).join([
            innerJoin(states, states.studyCardId.equalsExp(cards.id)),
          ])
          ..addColumns([cards.deckId, count])
          ..where(
            cards.deckId.isInValues(deckIds) &
                _db.isVisibleCard(cards.id) &
                cards.suspended.not() &
                (cards.buriedUntil.isNull() |
                    cards.buriedUntil.isSmallerOrEqualValue(millis(now))) &
                states.state.equalsValue(StudyCardState.burned),
          )
          ..groupBy([cards.deckId]);
    return {
      for (final row in await query.get())
        deckIdConverter.fromSql(row.read(cards.deckId)!): row.read(count)!,
    };
  }

  /// Creates a card in a deck of its note's collection, with a new-card
  /// scheduling state. The template must belong to the note's note type.
  ///
  /// The note may be hidden because none of its cards are visible; a new
  /// card shows it again. A deleted note gets no cards.
  ///
  /// A card's ID is derived from its note and template, so creating a card
  /// that was deleted or hidden before revives it in [StudyCard.deckId],
  /// with the given suspended and buried status, keeping its review history
  /// and scheduling state.
  Future<void> createCard(StudyCard card) => createCards([card]);

  /// Creates cards as [createCard] does, as one change. Throws if any of
  /// them is invalid, creating none.
  Future<void> createCards(List<StudyCard> cards) =>
      _changes.write((hlc) async {
        final noteIds = {for (final c in cards) c.noteId};
        final notes = {
          for (final n
              in await (_db.select(_db.notes)..where(
                    (n) =>
                        n.id.isInValues(noteIds) &
                        n.deleted.equals(false) &
                        _db.isVisibleNoteType(n.noteTypeId),
                  ))
                  .get())
            n.id: n,
        };
        final templates = {
          for (final t
              in await (_db.select(_db.studyCardTemplates)..where(
                    (t) =>
                        t.id.isInValues({for (final c in cards) c.templateId}) &
                        _db.isVisibleTemplate(t.id),
                  ))
                  .get())
            t.id: t,
        };
        final decks = {
          for (final d
              in await (_db.select(_db.decks)..where(
                    (d) =>
                        d.id.isInValues({for (final c in cards) c.deckId}) &
                        _db.isVisibleDeck(d.id),
                  ))
                  .get())
            d.id: d,
        };
        final taken = {
          for (final c
              in await (_db.select(_db.studyCards)..where(
                    (c) =>
                        c.id.isInValues({for (final c in cards) c.id}) &
                        _db.isVisibleCard(c.id),
                  ))
                  .get())
            c.id,
        };
        for (final card in cards) {
          final note = notes[card.noteId];
          if (note == null) {
            throw EntityNotFoundException('Note ${card.noteId} does not exist');
          }
          final template = templates[card.templateId];
          if (template == null) {
            throw EntityNotFoundException(
              'Card template ${card.templateId} does not exist',
            );
          }
          if (template.noteTypeId != note.noteTypeId) {
            throw NoteTypeMismatchException(
              'Card template ${card.templateId} is not a template of note '
              '${card.noteId}\'s note type',
            );
          }
          final deck = decks[card.deckId];
          if (deck == null) {
            throw EntityNotFoundException('Deck ${card.deckId} does not exist');
          }
          if (deck.collectionId != note.collectionId) {
            throw CrossCollectionException(
              'Deck ${card.deckId} is in another collection',
            );
          }
          if (!taken.add(card.id)) {
            throw DuplicateEntityException('Card ${card.id} already exists');
          }
        }
        await _db.batch((b) {
          b.insertAllOnConflictUpdate(_db.studyCards, [
            for (final card in cards)
              StudyCardsCompanion.insert(
                id: card.id,
                collectionId: notes[card.noteId]!.collectionId,
                noteId: card.noteId,
                templateId: card.templateId,
                deckId: card.deckId,
                cloze: Value(card.cloze),
                suspended: Value(card.suspended),
                buriedUntil: Value(card.buriedUntil),
                hlc: hlc,
                deleted: const Value(false),
              ),
          ]);
          b.insertAll(_db.schedulingStates, [
            for (final card in cards)
              _stateCompanion(
                SchedulingState(
                  studyCardId: card.id,
                  state: StudyCardState.newCard,
                ),
              ),
          ], mode: InsertMode.insertOrIgnore);
        });
      });

  /// Moves a card to another deck of the same collection.
  Future<void> moveCard(StudyCardId id, DeckId deckId) =>
      moveCards([id], deckId);

  /// Moves cards to another deck of their collection. Throws if any of them
  /// does not exist, changing none.
  Future<void> moveCards(Iterable<StudyCardId> ids, DeckId deckId) =>
      _changes.write((hlc) async {
        for (final id in ids) {
          final card = await _cardRow(id);
          if (card == null) throw _notFound(id);
          await _requireDeck(deckId, card.collectionId);
          await (_db.update(
            _db.studyCards,
          )..where((c) => c.id.equalsValue(id))).write(
            StudyCardsCompanion(deckId: Value(deckId), hlc: Value(hlc)),
          );
        }
      });

  /// Suspends or unsuspends cards. Throws if any of them does not exist,
  /// changing none.
  Future<void> setSuspended(Iterable<StudyCardId> ids, bool suspended) =>
      _setStatus(ids, StudyCardsCompanion(suspended: Value(suspended)));

  /// Buries cards until [until], or unburies them if it is null. Throws if
  /// any of them does not exist, changing none.
  Future<void> setBuriedUntil(Iterable<StudyCardId> ids, DateTime? until) {
    requireUtc(until, 'until');
    return _setStatus(ids, StudyCardsCompanion(buriedUntil: Value(until)));
  }

  Future<void> _setStatus(
    Iterable<StudyCardId> ids,
    StudyCardsCompanion status,
  ) => _changes.write((hlc) async {
    for (final id in ids) {
      if (await _cardRow(id) == null) throw _notFound(id);
      await (_db.update(_db.studyCards)..where((c) => c.id.equalsValue(id)))
          .write(status.copyWith(hlc: Value(hlc)));
    }
  });

  /// Deletes a card. Its review history is kept. Deleting a note's last card
  /// hides the note.
  Future<void> deleteCard(StudyCardId id) => _changes.write((hlc) async {
    if (await _cardRow(id) == null) throw _notFound(id);
    await (_db.update(
      _db.studyCards,
    )..where((c) => c.id.equalsValue(id))).write(
      StudyCardsCompanion(deleted: const Value(true), hlc: Value(hlc)),
    );
  });

  // Scheduling state

  Future<SchedulingState?> schedulingState(StudyCardId id) async {
    final row = await (_db.select(
      _db.schedulingStates,
    )..where((s) => s.studyCardId.equalsValue(id))).getSingleOrNull();
    return row == null ? null : _state(row);
  }

  /// The scheduling states of every card in [collection], in one query.
  Future<Map<StudyCardId, SchedulingState>> schedulingStatesIn(
    CollectionId collection,
  ) async {
    final query = _db.select(_db.schedulingStates).join([
      innerJoin(
        _db.studyCards,
        _db.studyCards.id.equalsExp(_db.schedulingStates.studyCardId),
      ),
    ])..where(_db.studyCards.collectionId.equalsValue(collection));
    return {
      for (final row in await query.get())
        row.readTable(_db.schedulingStates).studyCardId: _state(
          row.readTable(_db.schedulingStates),
        ),
    };
  }

  /// Replaces a card's scheduling state. The state is a local cache of the
  /// review history and is not synced.
  Future<void> saveSchedulingState(SchedulingState state) =>
      saveSchedulingStates([state]);

  /// Replaces cards' scheduling states as [saveSchedulingState] does.
  /// Throws if any of the cards does not exist, saving none.
  Future<void> saveSchedulingStates(List<SchedulingState> states) =>
      _db.transaction(() async {
        final ids = {for (final s in states) s.studyCardId};
        final found =
            await (_db.select(
                  _db.studyCards,
                )..where((c) => c.id.isInValues(ids) & _db.isVisibleCard(c.id)))
                .map((c) => c.id)
                .get();
        if (ids.difference(found.toSet()).firstOrNull case final missing?) {
          throw _notFound(missing);
        }
        await _db.batch(
          (b) => b.insertAllOnConflictUpdate(_db.schedulingStates, [
            for (final state in states) _stateCompanion(state),
          ]),
        );
      });

  Future<StudyCardRow?> _cardRow(StudyCardId id) =>
      (_db.select(_db.studyCards)
            ..where((c) => c.id.equalsValue(id) & _db.isVisibleCard(c.id)))
          .getSingleOrNull();

  Future<SimpleSelectStatement<$StudyCardsTable, StudyCardRow>>
  _cardsInDeckQuery(DeckId deckId, bool includeSubdecks) async {
    final deckIds = includeSubdecks
        ? (await _deckTree.subtree(deckId)).toList()
        : [deckId];
    return _db.select(_db.studyCards)
      ..where((c) => c.deckId.isInValues(deckIds) & _db.isVisibleCard(c.id))
      ..orderBy([(c) => OrderingTerm(expression: c.noteId)]);
  }

  Future<void> _requireDeck(DeckId deckId, CollectionId collectionId) async {
    final deck =
        await (_db.select(
              _db.decks,
            )..where((d) => d.id.equalsValue(deckId) & _db.isVisibleDeck(d.id)))
            .getSingleOrNull();
    if (deck == null) {
      throw EntityNotFoundException('Deck $deckId does not exist');
    }
    if (deck.collectionId != collectionId) {
      throw CrossCollectionException('Deck $deckId is in another collection');
    }
  }
}

StudyCard _card(StudyCardRow row) => StudyCard(
  noteId: row.noteId,
  templateId: row.templateId,
  deckId: row.deckId,
  cloze: row.cloze,
  suspended: row.suspended,
  buriedUntil: row.buriedUntil,
);

SchedulingState _state(SchedulingStateRow row) => SchedulingState(
  studyCardId: row.studyCardId,
  state: row.state,
  due: row.due,
  interval: row.interval,
  ease: row.ease,
  step: row.step,
  lapses: row.lapses,
  reviewCount: row.reviewCount,
  lastEventId: row.lastEventId,
);

SchedulingStatesCompanion _stateCompanion(SchedulingState state) =>
    SchedulingStatesCompanion.insert(
      studyCardId: state.studyCardId,
      state: state.state,
      due: Value(state.due),
      interval: state.interval,
      ease: Value(state.ease),
      step: state.step,
      lapses: state.lapses,
      reviewCount: state.reviewCount,
      lastEventId: Value(state.lastEventId),
    );

EntityNotFoundException _notFound(StudyCardId id) =>
    EntityNotFoundException('Card $id does not exist');
