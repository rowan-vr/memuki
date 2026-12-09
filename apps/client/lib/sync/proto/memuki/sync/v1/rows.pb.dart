// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/rows.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

/// The plaintext of a batch's data, which the client encrypts with the
/// collection's key. The server never sees it. A snapshot is the same message
/// with every current row of the collection.
class SyncBatch extends $pb.GeneratedMessage {
  factory SyncBatch({
    $core.Iterable<Row>? rows,
  }) {
    final result = SyncBatch._();
    if (rows != null) result.rows.addAll(rows);
    return result;
  }

  SyncBatch._();

  factory SyncBatch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncBatch()..mergeFromBuffer(data, registry);
  factory SyncBatch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SyncBatch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SyncBatch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: SyncBatch.$_createMessage)
    ..pPM<Row>(1, _omitFieldNames ? '' : 'rows',
        subBuilder: Row.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncBatch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SyncBatch copyWith(void Function(SyncBatch) updates) =>
      super.copyWith((message) => updates(message as SyncBatch)) as SyncBatch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SyncBatch() / SyncBatch.new instead')
  static SyncBatch create() => SyncBatch._();
  static $pb.GeneratedMessage $_createMessage() => SyncBatch._();
  @$core.override
  SyncBatch createEmptyInstance() => SyncBatch._();
  @$core.pragma('dart2js:noInline')
  static SyncBatch getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SyncBatch>(SyncBatch.$_createMessage);
  static SyncBatch? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Row> get rows => $_getList(0);
}

/// One synced row in its current state. A newer hlc replaces an older one; a
/// row with an equal or older hlc is ignored.
class Row extends $pb.GeneratedMessage {
  factory Row({
    $core.String? table,
    $core.List<$core.int>? key,
    $core.String? hlc,
    $core.bool? deleted,
    $core.Iterable<$core.MapEntry<$core.String, Value>>? columns,
  }) {
    final result = Row._();
    if (table != null) result.table = table;
    if (key != null) result.key = key;
    if (hlc != null) result.hlc = hlc;
    if (deleted != null) result.deleted = deleted;
    if (columns != null) result.columns.addEntries(columns);
    return result;
  }

  Row._();

  factory Row.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Row()..mergeFromBuffer(data, registry);
  factory Row.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Row()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Row',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Row.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'table')
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'key', $pb.PbFieldType.OY)
    ..aOS(3, _omitFieldNames ? '' : 'hlc')
    ..aOB(4, _omitFieldNames ? '' : 'deleted')
    ..m<$core.String, Value>(5, _omitFieldNames ? '' : 'columns',
        entryClassName: 'Row.ColumnsEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OM,
        valueCreator: Value.$_createMessage,
        valueDefaultOrMaker: Value.getDefault,
        packageName: const $pb.PackageName('memuki.sync.v1'))
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Row clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Row copyWith(void Function(Row) updates) =>
      super.copyWith((message) => updates(message as Row)) as Row;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Row() / Row.new instead')
  static Row create() => Row._();
  static $pb.GeneratedMessage $_createMessage() => Row._();
  @$core.override
  Row createEmptyInstance() => Row._();
  @$core.pragma('dart2js:noInline')
  static Row getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Row>(Row.$_createMessage);
  static Row? _defaultInstance;

  /// The local table name, such as "notes".
  @$pb.TagNumber(1)
  $core.String get table => $_getSZ(0);
  @$pb.TagNumber(1)
  set table($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTable() => $_has(0);
  @$pb.TagNumber(1)
  void clearTable() => $_clearField(1);

  /// The row's primary key; composite keys are their parts' bytes concatenated.
  @$pb.TagNumber(2)
  $core.List<$core.int> get key => $_getN(1);
  @$pb.TagNumber(2)
  set key($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearKey() => $_clearField(2);

  /// The HLC timestamp of the row's last change.
  @$pb.TagNumber(3)
  $core.String get hlc => $_getSZ(2);
  @$pb.TagNumber(3)
  set hlc($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHlc() => $_has(2);
  @$pb.TagNumber(3)
  void clearHlc() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get deleted => $_getBF(3);
  @$pb.TagNumber(4)
  set deleted($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDeleted() => $_has(3);
  @$pb.TagNumber(4)
  void clearDeleted() => $_clearField(4);

  /// Every other column by name. A client ignores columns it does not know.
  @$pb.TagNumber(5)
  $pb.PbMap<$core.String, Value> get columns => $_getMap(4);
}

enum Value_Kind { integer, real, text, blob, nullValue, notSet }

class Value extends $pb.GeneratedMessage {
  factory Value({
    $fixnum.Int64? integer,
    $core.double? real,
    $core.String? text,
    $core.List<$core.int>? blob,
    $core.bool? nullValue,
  }) {
    final result = Value._();
    if (integer != null) result.integer = integer;
    if (real != null) result.real = real;
    if (text != null) result.text = text;
    if (blob != null) result.blob = blob;
    if (nullValue != null) result.nullValue = nullValue;
    return result;
  }

  Value._();

  factory Value.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Value()..mergeFromBuffer(data, registry);
  factory Value.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Value()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Value_Kind> _Value_KindByTag = {
    1: Value_Kind.integer,
    2: Value_Kind.real,
    3: Value_Kind.text,
    4: Value_Kind.blob,
    5: Value_Kind.nullValue,
    0: Value_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Value',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Value.$_createMessage)
    ..oo(0, [1, 2, 3, 4, 5])
    ..aInt64(1, _omitFieldNames ? '' : 'integer')
    ..aD(2, _omitFieldNames ? '' : 'real')
    ..aOS(3, _omitFieldNames ? '' : 'text')
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'blob', $pb.PbFieldType.OY)
    ..aOB(5, _omitFieldNames ? '' : 'nullValue')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Value clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Value copyWith(void Function(Value) updates) =>
      super.copyWith((message) => updates(message as Value)) as Value;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Value() / Value.new instead')
  static Value create() => Value._();
  static $pb.GeneratedMessage $_createMessage() => Value._();
  @$core.override
  Value createEmptyInstance() => Value._();
  @$core.pragma('dart2js:noInline')
  static Value getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Value>(Value.$_createMessage);
  static Value? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  Value_Kind whichKind() => _Value_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  void clearKind() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $fixnum.Int64 get integer => $_getI64(0);
  @$pb.TagNumber(1)
  set integer($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasInteger() => $_has(0);
  @$pb.TagNumber(1)
  void clearInteger() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.double get real => $_getN(1);
  @$pb.TagNumber(2)
  set real($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasReal() => $_has(1);
  @$pb.TagNumber(2)
  void clearReal() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get text => $_getSZ(2);
  @$pb.TagNumber(3)
  set text($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasText() => $_has(2);
  @$pb.TagNumber(3)
  void clearText() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get blob => $_getN(3);
  @$pb.TagNumber(4)
  set blob($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBlob() => $_has(3);
  @$pb.TagNumber(4)
  void clearBlob() => $_clearField(4);

  /// Set for SQL NULL; its value is ignored.
  @$pb.TagNumber(5)
  $core.bool get nullValue => $_getBF(4);
  @$pb.TagNumber(5)
  set nullValue($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasNullValue() => $_has(4);
  @$pb.TagNumber(5)
  void clearNullValue() => $_clearField(5);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
