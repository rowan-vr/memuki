import 'dart:convert';
import 'dart:typed_data';

/// The fields of one protobuf message: field number → values in order.
///
/// Varints become [int]; length-delimited values stay [Uint8List] (strings,
/// bytes and nested messages). Fixed-width values are skipped because none of
/// the Anki messages the importer reads use them.
typedef ProtoFields = Map<int, List<Object>>;

ProtoFields readProto(Uint8List bytes) {
  final fields = <int, List<Object>>{};
  var i = 0;
  int varint() {
    var result = 0;
    var shift = 0;
    while (true) {
      if (i >= bytes.length) throw const FormatException('Truncated protobuf');
      final b = bytes[i++];
      result |= (b & 0x7f) << shift;
      if (b < 0x80) return result;
      shift += 7;
    }
  }

  while (i < bytes.length) {
    final key = varint();
    final Object? value = switch (key & 7) {
      0 => varint(),
      2 => () {
        final length = varint();
        if (i + length > bytes.length) {
          throw const FormatException('Truncated protobuf');
        }
        return Uint8List.sublistView(bytes, i, i += length);
      }(),
      1 => (i += 8, null).$2,
      5 => (i += 4, null).$2,
      _ => throw FormatException('Unsupported protobuf wire type ${key & 7}'),
    };
    if (value != null) (fields[key >> 3] ??= []).add(value);
  }
  return fields;
}

extension ProtoFieldsRead on ProtoFields {
  int integer(int field) => (this[field]?.last as int?) ?? 0;

  String string(int field) {
    final value = this[field]?.last;
    return value == null ? '' : utf8.decode(value as Uint8List);
  }

  ProtoFields? message(int field) {
    final value = this[field]?.last;
    return value == null ? null : readProto(value as Uint8List);
  }

  Iterable<ProtoFields> messages(int field) =>
      (this[field] ?? const []).map((v) => readProto(v as Uint8List));
}
