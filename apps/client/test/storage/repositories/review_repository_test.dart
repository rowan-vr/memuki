import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/storage/repositories/repository_exceptions.dart';

import '../../helpers/test_database.dart';

void main() {
  late Repositories repos;
  late SeededCollection japanese;

  setUp(() async {
    repos = Repositories(openTestDatabase());
    japanese = await repos.seedCollection();
  });

  ReviewEvent event(StudyCardId cardId, DateTime at, {ReviewEventId? undoes}) =>
      ReviewEvent(
        id: ReviewEventId.generate(),
        studyCardId: cardId,
        kind: undoes == null ? ReviewEventKind.review : ReviewEventKind.undo,
        at: at,
        utcOffset: Duration.zero,
        stateBefore: StudyCardState.newCard,
        grade: undoes == null ? Grade.good : null,
        responseTime: const Duration(milliseconds: 3200),
        undoneEventId: undoes,
        schedulerId: 'sm2',
        schedulerVersion: 1,
        presetVersionId: japanese.preset.version.id,
      );

  test('history is in order of time', () async {
    final (_, card) = await japanese.addNote('猫');
    final later = event(card.id, DateTime.utc(2026, 10, 30));
    final earlier = event(card.id, DateTime.utc(2026, 10, 29));
    await repos.reviews.append(later);
    await repos.reviews.append(earlier);
    expect(await repos.reviews.history(card.id), [earlier, later]);
  });

  test('an undo must refer to an event of the same card', () async {
    final (_, card) = await japanese.addNote('猫');
    final (_, other) = await japanese.addNote('犬');
    final review = event(other.id, DateTime.utc(2026, 10, 29));
    await repos.reviews.append(review);

    await expectLater(
      repos.reviews.append(
        event(card.id, DateTime.utc(2026, 10, 30), undoes: review.id),
      ),
      throwsA(isA<EntityNotFoundException>()),
    );
    await repos.reviews.append(
      event(other.id, DateTime.utc(2026, 10, 30), undoes: review.id),
    );
  });

  test(
    'eventsSince returns the recent events of a collection by card',
    () async {
      final (_, recent) = await japanese.addNote('猫');
      final (_, old) = await japanese.addNote('犬');
      final (_, other) = await (await repos.seedCollection(name: 'Other'))
          .addNote('鳥');
      final first = event(recent.id, DateTime.utc(2026, 10, 29));
      final second = event(recent.id, DateTime.utc(2026, 10, 30));
      for (final e in [
        second,
        first,
        event(recent.id, DateTime.utc(2026, 10, 1)),
        event(old.id, DateTime.utc(2026, 10, 28)),
        event(other.id, DateTime.utc(2026, 10, 29)),
      ]) {
        await repos.reviews.append(e);
      }

      expect(
        await repos.reviews.eventsSince(
          japanese.id,
          DateTime.utc(2026, 10, 29),
        ),
        {
          recent.id: [first, second],
        },
      );
    },
  );

  group('undo', () {
    late StudyCardId cardId;
    late ReviewEvent r1;
    late ReviewEvent r2;
    var minute = 0;

    DateTime next() => DateTime.utc(2026, 10, 29, 12, minute++);

    Future<ReviewEvent> undo(ReviewEvent target) async {
      final undo = event(cardId, next(), undoes: target.id);
      await repos.reviews.append(undo);
      return undo;
    }

    Matcher rejects() => throwsA(isA<InvalidReviewEventException>());

    setUp(() async {
      final (_, card) = await japanese.addNote('猫');
      cardId = card.id;
      r1 = event(cardId, next());
      r2 = event(cardId, next());
      await repos.reviews.append(r1);
      await repos.reviews.append(r2);
    });

    test('only the latest action in effect can be undone', () async {
      await expectLater(undo(r1), rejects());
      await undo(r2);
      await expectLater(undo(r2), rejects());
      await undo(r1);
    });

    test('only the latest undo can be redone', () async {
      final u1 = await undo(r2);
      final u2 = await undo(r1);
      await expectLater(undo(u1), rejects());
      await undo(u2);
      await undo(u1);
    });

    test('a redo cannot be undone; the action is undone again', () async {
      final u1 = await undo(r2);
      final redo = await undo(u1);
      await expectLater(undo(redo), rejects());
      await undo(r2);
    });

    test('a new action ends what can be redone', () async {
      final u1 = await undo(r2);
      await repos.reviews.append(event(cardId, next()));
      await expectLater(undo(u1), rejects());
    });
  });

  test('events need an existing card', () async {
    await expectLater(
      repos.reviews.append(
        event(
          StudyCardId.derive(NoteId.generate(), StudyCardTemplateId.generate()),
          DateTime.utc(2026, 10, 29),
        ),
      ),
      throwsA(isA<EntityNotFoundException>()),
    );
  });

  group('appendAll', () {
    test('appends events of several cards as one change', () async {
      final (_, cat) = await japanese.addNote('猫');
      final (_, dog) = await japanese.addNote('犬');
      final a = event(cat.id, DateTime.utc(2026, 1, 1));
      final b = event(dog.id, DateTime.utc(2026, 1, 2));
      await repos.reviews.appendAll([a, b]);
      expect(await repos.reviews.history(cat.id), [a]);
      expect(await repos.reviews.history(dog.id), [b]);
    });

    test('refuses undo events and missing cards, appending none', () async {
      final (_, cat) = await japanese.addNote('猫');
      final review = event(cat.id, DateTime.utc(2026, 1, 1));
      await expectLater(
        repos.reviews.appendAll([
          review,
          event(cat.id, DateTime.utc(2026, 1, 2), undoes: review.id),
        ]),
        throwsArgumentError,
      );
      await expectLater(
        repos.reviews.appendAll([
          review,
          event(
            StudyCardId.derive(
              NoteId.generate(),
              StudyCardTemplateId.generate(),
            ),
            DateTime.utc(2026, 1, 2),
          ),
        ]),
        throwsA(isA<EntityNotFoundException>()),
      );
      expect(await repos.reviews.history(cat.id), isEmpty);
    });
  });

  test('eventsOf lists event IDs and each card\'s latest time', () async {
    final (_, cat) = await japanese.addNote('猫');
    final (_, dog) = await japanese.addNote('犬');
    final early = event(cat.id, DateTime.utc(2026, 1, 1));
    final late = event(cat.id, DateTime.utc(2026, 1, 3));
    await repos.reviews.appendAll([late, early]);
    final events = await repos.reviews.eventsOf([cat.id, dog.id]);
    expect(events.ids, {early.id, late.id});
    expect(events.latest, {cat.id: DateTime.utc(2026, 1, 3)});
  });
}
