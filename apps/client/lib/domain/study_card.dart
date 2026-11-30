import 'package:freezed_annotation/freezed_annotation.dart';

import 'ids.dart';
import 'invariants.dart';

part 'study_card.freezed.dart';

/// A card generated from a note by one card template. Its identity is the
/// (note, template, cloze) triple; [id] is derived from it.
@freezed
abstract class StudyCard with _$StudyCard {
  StudyCard._() {
    requireUtc(buriedUntil, 'buriedUntil');
    if (cloze < 0) {
      throw ArgumentError.value(cloze, 'cloze', 'must not be negative');
    }
  }

  factory StudyCard({
    required NoteId noteId,
    required StudyCardTemplateId templateId,
    required DeckId deckId,

    /// The number of the cloze deletions this card asks for, or 0 for a card
    /// that is not a cloze.
    @Default(0) int cloze,

    /// A suspended card keeps its scheduling state but is left out of every
    /// queue until it is unsuspended.
    @Default(false) bool suspended,

    /// A buried card is left out of queues until this time.
    DateTime? buriedUntil,
  }) = _StudyCard;

  StudyCardId get id => StudyCardId.derive(noteId, templateId, cloze: cloze);
}
