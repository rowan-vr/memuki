/// Entity IDs are client-generated UUIDv7 strings in canonical lowercase form.
/// They sort by creation time to the millisecond; ordering of changes comes
/// from HLC timestamps, not IDs.
///
/// Each entity has its own extension type, so IDs of different entities cannot
/// be mixed up. They are plain strings at runtime.
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import 'package:uuid/validation.dart';

const _uuid = Uuid();

String _generate() => _uuid.v7();

String _parse(String value) {
  UuidValidation.isValidOrThrow(fromString: value);
  return value.toLowerCase();
}

extension type const CollectionId._(String value) implements Object {
  CollectionId.generate() : this._(_generate());
  CollectionId.parse(String value) : this._(_parse(value));
}

extension type const DeckId._(String value) implements Object {
  DeckId.generate() : this._(_generate());
  DeckId.parse(String value) : this._(_parse(value));
}

extension type const NoteTypeId._(String value) implements Object {
  NoteTypeId.generate() : this._(_generate());
  NoteTypeId.parse(String value) : this._(_parse(value));
}

extension type const FieldDefinitionId._(String value) implements Object {
  FieldDefinitionId.generate() : this._(_generate());
  FieldDefinitionId.parse(String value) : this._(_parse(value));
}

extension type const StudyCardTemplateId._(String value) implements Object {
  StudyCardTemplateId.generate() : this._(_generate());
  StudyCardTemplateId.parse(String value) : this._(_parse(value));
}

extension type const NoteId._(String value) implements Object {
  NoteId.generate() : this._(_generate());
  NoteId.parse(String value) : this._(_parse(value));
}

extension type const TagId._(String value) implements Object {
  TagId.generate() : this._(_generate());
  TagId.parse(String value) : this._(_parse(value));
}

extension type const PresetId._(String value) implements Object {
  PresetId.generate() : this._(_generate());
  PresetId.parse(String value) : this._(_parse(value));
}

extension type const PresetVersionId._(String value) implements Object {
  PresetVersionId.generate() : this._(_generate());
  PresetVersionId.parse(String value) : this._(_parse(value));
}

extension type const ReviewEventId._(String value) implements Object {
  ReviewEventId.generate() : this._(_generate());
  ReviewEventId.parse(String value) : this._(_parse(value));

  /// An imported review's ID, derived from its card and the ID [source] it
  /// had where it came from, such as an Anki review log ID, so importing it
  /// again finds it. A UUIDv8 built like [StudyCardId.derive]'s.
  factory ReviewEventId.derive(StudyCardId card, int source) {
    final digest = sha256.convert([
      ...Uuid.parse(card.value),
      for (var shift = 56; shift >= 0; shift -= 8) (source >> shift) & 0xff,
    ]);
    final bytes = Uint8List.fromList(digest.bytes.sublist(0, 16));
    bytes[6] = (bytes[6] & 0x0f) | 0x80; // version 8
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 9562 variant
    return ReviewEventId._(Uuid.unparse(bytes));
  }
}

/// A card is identified by its note, card template, and cloze number. Its ID
/// is derived from them, so devices that create the same card independently
/// produce the same ID.
///
/// The derived ID is a UUIDv8 (RFC 9562) built from the first 16 bytes of
/// SHA-256 over both IDs' bytes, followed by the cloze number as four bytes,
/// big-endian, when it is not 0. A card that is not a cloze keeps the ID it
/// had before cloze numbers.
extension type const StudyCardId._(String value) implements Object {
  factory StudyCardId.derive(
    NoteId note,
    StudyCardTemplateId template, {
    int cloze = 0,
  }) {
    final digest = sha256.convert([
      ...Uuid.parse(note.value),
      ...Uuid.parse(template.value),
      if (cloze != 0)
        for (final shift in [24, 16, 8, 0]) (cloze >> shift) & 0xff,
    ]);
    final bytes = Uint8List.fromList(digest.bytes.sublist(0, 16));
    bytes[6] = (bytes[6] & 0x0f) | 0x80; // version 8
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 9562 variant
    return StudyCardId._(Uuid.unparse(bytes));
  }

  StudyCardId.parse(String value) : this._(_parse(value));
}

/// SHA-256 of a media file's contents, as 64 lowercase hex characters.
extension type const ContentHash._(String value) implements Object {
  factory ContentHash.of(List<int> bytes) =>
      ContentHash._(sha256.convert(bytes).toString());

  factory ContentHash.parse(String value) {
    final lower = value.toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(lower)) {
      throw FormatException('Not a SHA-256 hex digest', value);
    }
    return ContentHash._(lower);
  }
}
