// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/keys.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $0;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

/// The account's data key, wrapped by the client for one way to unlock it. The
/// server never sees the data key unwrapped.
class KeySlot extends $pb.GeneratedMessage {
  factory KeySlot({
    $core.String? id,
    $core.String? kind,
    $core.List<$core.int>? wrapped,
    $0.Timestamp? createdAt,
    $core.List<$core.int>? passkeyId,
  }) {
    final result = KeySlot._();
    if (id != null) result.id = id;
    if (kind != null) result.kind = kind;
    if (wrapped != null) result.wrapped = wrapped;
    if (createdAt != null) result.createdAt = createdAt;
    if (passkeyId != null) result.passkeyId = passkeyId;
    return result;
  }

  KeySlot._();

  factory KeySlot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      KeySlot()..mergeFromBuffer(data, registry);
  factory KeySlot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      KeySlot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'KeySlot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: KeySlot.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'kind')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'wrapped', $pb.PbFieldType.OY)
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'passkeyId', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KeySlot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KeySlot copyWith(void Function(KeySlot) updates) =>
      super.copyWith((message) => updates(message as KeySlot)) as KeySlot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use KeySlot() / KeySlot.new instead')
  static KeySlot create() => KeySlot._();
  static $pb.GeneratedMessage $_createMessage() => KeySlot._();
  @$core.override
  KeySlot createEmptyInstance() => KeySlot._();
  @$core.pragma('dart2js:noInline')
  static KeySlot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<KeySlot>(KeySlot.$_createMessage);
  static KeySlot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// "recovery": wrapped with a key derived from the recovery key's words.
  /// "passkey": wrapped with a key derived from a passkey's WebAuthn PRF
  /// output.
  @$pb.TagNumber(2)
  $core.String get kind => $_getSZ(1);
  @$pb.TagNumber(2)
  set kind($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// The wrapped data key, in the client's format.
  @$pb.TagNumber(3)
  $core.List<$core.int> get wrapped => $_getN(2);
  @$pb.TagNumber(3)
  set wrapped($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasWrapped() => $_has(2);
  @$pb.TagNumber(3)
  void clearWrapped() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Timestamp get createdAt => $_getN(3);
  @$pb.TagNumber(4)
  set createdAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCreatedAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearCreatedAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureCreatedAt() => $_ensure(3);

  /// The credential ID of a passkey slot's passkey.
  @$pb.TagNumber(5)
  $core.List<$core.int> get passkeyId => $_getN(4);
  @$pb.TagNumber(5)
  set passkeyId($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPasskeyId() => $_has(4);
  @$pb.TagNumber(5)
  void clearPasskeyId() => $_clearField(5);
}

/// GET /v1/keys: the account's key slots. An account has none until a device
/// sets up its encryption.
///
/// POST /v1/keys sets the encryption up with the account's first slot, a
/// KeySlot of kind "recovery", and answers the list. When the account already
/// has slots (another device was first) it answers 409, and the device unlocks
/// with those instead.
///
/// PUT /v1/keys/recovery replaces the recovery slot with a KeySlot (403 until
/// this device confirmed it's the owner) and answers the list.
///
/// PUT /v1/keys/passkey sets the slot of one of the account's passkeys, named
/// by the KeySlot's passkey_id (404 when it is not the account's), replacing
/// any it had, and answers the list.
class KeySlotList extends $pb.GeneratedMessage {
  factory KeySlotList({
    $core.Iterable<KeySlot>? slots,
  }) {
    final result = KeySlotList._();
    if (slots != null) result.slots.addAll(slots);
    return result;
  }

  KeySlotList._();

  factory KeySlotList.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      KeySlotList()..mergeFromBuffer(data, registry);
  factory KeySlotList.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      KeySlotList()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'KeySlotList',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: KeySlotList.$_createMessage)
    ..pPM<KeySlot>(1, _omitFieldNames ? '' : 'slots',
        subBuilder: KeySlot.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KeySlotList clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  KeySlotList copyWith(void Function(KeySlotList) updates) =>
      super.copyWith((message) => updates(message as KeySlotList))
          as KeySlotList;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use KeySlotList() / KeySlotList.new instead')
  static KeySlotList create() => KeySlotList._();
  static $pb.GeneratedMessage $_createMessage() => KeySlotList._();
  @$core.override
  KeySlotList createEmptyInstance() => KeySlotList._();
  @$core.pragma('dart2js:noInline')
  static KeySlotList getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<KeySlotList>(
          KeySlotList.$_createMessage);
  static KeySlotList? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<KeySlot> get slots => $_getList(0);
}

/// PUT /v1/collections/{collection_id}/key: sets the collection's key, wrapped
/// by the data key, unless it has one already. Like a push, the first request
/// claims the collection ID for the account (404 for another account's).
/// Answers the key the collection has, which is another device's when that
/// device was first.
class CollectionKey extends $pb.GeneratedMessage {
  factory CollectionKey({
    $core.List<$core.int>? wrappedKey,
  }) {
    final result = CollectionKey._();
    if (wrappedKey != null) result.wrappedKey = wrappedKey;
    return result;
  }

  CollectionKey._();

  factory CollectionKey.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CollectionKey()..mergeFromBuffer(data, registry);
  factory CollectionKey.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CollectionKey()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CollectionKey',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: CollectionKey.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'wrappedKey', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CollectionKey clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CollectionKey copyWith(void Function(CollectionKey) updates) =>
      super.copyWith((message) => updates(message as CollectionKey))
          as CollectionKey;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CollectionKey() / CollectionKey.new instead')
  static CollectionKey create() => CollectionKey._();
  static $pb.GeneratedMessage $_createMessage() => CollectionKey._();
  @$core.override
  CollectionKey createEmptyInstance() => CollectionKey._();
  @$core.pragma('dart2js:noInline')
  static CollectionKey getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CollectionKey>(
          CollectionKey.$_createMessage);
  static CollectionKey? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get wrappedKey => $_getN(0);
  @$pb.TagNumber(1)
  set wrappedKey($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasWrappedKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearWrappedKey() => $_clearField(1);
}

/// PUT /v1/devices/current/name: names the device making the request, with
/// its name encrypted by the client. Answers 204.
class DeviceName extends $pb.GeneratedMessage {
  factory DeviceName({
    $core.List<$core.int>? name,
  }) {
    final result = DeviceName._();
    if (name != null) result.name = name;
    return result;
  }

  DeviceName._();

  factory DeviceName.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceName()..mergeFromBuffer(data, registry);
  factory DeviceName.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceName()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeviceName',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: DeviceName.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'name', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceName clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceName copyWith(void Function(DeviceName) updates) =>
      super.copyWith((message) => updates(message as DeviceName)) as DeviceName;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeviceName() / DeviceName.new instead')
  static DeviceName create() => DeviceName._();
  static $pb.GeneratedMessage $_createMessage() => DeviceName._();
  @$core.override
  DeviceName createEmptyInstance() => DeviceName._();
  @$core.pragma('dart2js:noInline')
  static DeviceName getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeviceName>(DeviceName.$_createMessage);
  static DeviceName? _defaultInstance;

  @$pb.TagNumber(1)
  $core.List<$core.int> get name => $_getN(0);
  @$pb.TagNumber(1)
  set name($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);
}

/// PUT /v1/enrollment: an unlocked device enrolls another device of the
/// account. It seals the data key with a short code it shows; the user types
/// the code on the other device, which gets this with GET /v1/enrollment and
/// opens it. An account has one enrollment at a time, for five minutes (404
/// after that, or when there is none). DELETE /v1/enrollment ends it: once
/// used, or when the unlocked device stops showing the code.
class Enrollment extends $pb.GeneratedMessage {
  factory Enrollment({
    $core.List<$core.int>? sealed,
  }) {
    final result = Enrollment._();
    if (sealed != null) result.sealed = sealed;
    return result;
  }

  Enrollment._();

  factory Enrollment.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Enrollment()..mergeFromBuffer(data, registry);
  factory Enrollment.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Enrollment()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Enrollment',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Enrollment.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'sealed', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Enrollment clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Enrollment copyWith(void Function(Enrollment) updates) =>
      super.copyWith((message) => updates(message as Enrollment)) as Enrollment;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Enrollment() / Enrollment.new instead')
  static Enrollment create() => Enrollment._();
  static $pb.GeneratedMessage $_createMessage() => Enrollment._();
  @$core.override
  Enrollment createEmptyInstance() => Enrollment._();
  @$core.pragma('dart2js:noInline')
  static Enrollment getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Enrollment>(Enrollment.$_createMessage);
  static Enrollment? _defaultInstance;

  /// The data key sealed with a key derived from the code, in the client's
  /// format.
  @$pb.TagNumber(1)
  $core.List<$core.int> get sealed => $_getN(0);
  @$pb.TagNumber(1)
  set sealed($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSealed() => $_has(0);
  @$pb.TagNumber(1)
  void clearSealed() => $_clearField(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
