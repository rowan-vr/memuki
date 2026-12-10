// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/accounts.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $0;

import 'accounts.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'accounts.pbenum.dart';

/// Tokens for a signed-in device. The access token is sent as
/// `Authorization: Bearer <token>` and expires after a few minutes; the refresh
/// token gets a new pair from POST /v1/auth/refresh and can be used once.
class Session extends $pb.GeneratedMessage {
  factory Session({
    $core.String? accountId,
    $core.String? deviceId,
    $core.String? accessToken,
    $0.Timestamp? accessExpiresAt,
    $core.String? refreshToken,
  }) {
    final result = Session._();
    if (accountId != null) result.accountId = accountId;
    if (deviceId != null) result.deviceId = deviceId;
    if (accessToken != null) result.accessToken = accessToken;
    if (accessExpiresAt != null) result.accessExpiresAt = accessExpiresAt;
    if (refreshToken != null) result.refreshToken = refreshToken;
    return result;
  }

  Session._();

  factory Session.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Session()..mergeFromBuffer(data, registry);
  factory Session.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Session()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Session',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Session.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'accountId')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..aOS(3, _omitFieldNames ? '' : 'accessToken')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'accessExpiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOS(5, _omitFieldNames ? '' : 'refreshToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Session clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Session copyWith(void Function(Session) updates) =>
      super.copyWith((message) => updates(message as Session)) as Session;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Session() / Session.new instead')
  static Session create() => Session._();
  static $pb.GeneratedMessage $_createMessage() => Session._();
  @$core.override
  Session createEmptyInstance() => Session._();
  @$core.pragma('dart2js:noInline')
  static Session getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Session>(Session.$_createMessage);
  static Session? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get accountId => $_getSZ(0);
  @$pb.TagNumber(1)
  set accountId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAccountId() => $_has(0);
  @$pb.TagNumber(1)
  void clearAccountId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get accessToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set accessToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAccessToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearAccessToken() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Timestamp get accessExpiresAt => $_getN(3);
  @$pb.TagNumber(4)
  set accessExpiresAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasAccessExpiresAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearAccessExpiresAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureAccessExpiresAt() => $_ensure(3);

  @$pb.TagNumber(5)
  $core.String get refreshToken => $_getSZ(4);
  @$pb.TagNumber(5)
  set refreshToken($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRefreshToken() => $_has(4);
  @$pb.TagNumber(5)
  void clearRefreshToken() => $_clearField(5);
}

/// POST /v1/auth/dev: creates an account and signs this device in. Only on
/// servers started with MEMUKI_DEV_SIGNIN=1, for development and tests.
class DevSignInRequest extends $pb.GeneratedMessage {
  factory DevSignInRequest({
    $core.List<$core.int>? deviceName,
  }) {
    final result = DevSignInRequest._();
    if (deviceName != null) result.deviceName = deviceName;
    return result;
  }

  DevSignInRequest._();

  factory DevSignInRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DevSignInRequest()..mergeFromBuffer(data, registry);
  factory DevSignInRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DevSignInRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DevSignInRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: DevSignInRequest.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'deviceName', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DevSignInRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DevSignInRequest copyWith(void Function(DevSignInRequest) updates) =>
      super.copyWith((message) => updates(message as DevSignInRequest))
          as DevSignInRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DevSignInRequest() / DevSignInRequest.new instead')
  static DevSignInRequest create() => DevSignInRequest._();
  static $pb.GeneratedMessage $_createMessage() => DevSignInRequest._();
  @$core.override
  DevSignInRequest createEmptyInstance() => DevSignInRequest._();
  @$core.pragma('dart2js:noInline')
  static DevSignInRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DevSignInRequest>(
          DevSignInRequest.$_createMessage);
  static DevSignInRequest? _defaultInstance;

  /// The device's name, encrypted by the client.
  @$pb.TagNumber(1)
  $core.List<$core.int> get deviceName => $_getN(0);
  @$pb.TagNumber(1)
  set deviceName($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDeviceName() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeviceName() => $_clearField(1);
}

/// POST /v1/auth/refresh. Reusing a refresh token signs the device out, since
/// it means the token was copied.
class RefreshRequest extends $pb.GeneratedMessage {
  factory RefreshRequest({
    $core.String? refreshToken,
  }) {
    final result = RefreshRequest._();
    if (refreshToken != null) result.refreshToken = refreshToken;
    return result;
  }

  RefreshRequest._();

  factory RefreshRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RefreshRequest()..mergeFromBuffer(data, registry);
  factory RefreshRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RefreshRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RefreshRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: RefreshRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'refreshToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RefreshRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RefreshRequest copyWith(void Function(RefreshRequest) updates) =>
      super.copyWith((message) => updates(message as RefreshRequest))
          as RefreshRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RefreshRequest() / RefreshRequest.new instead')
  static RefreshRequest create() => RefreshRequest._();
  static $pb.GeneratedMessage $_createMessage() => RefreshRequest._();
  @$core.override
  RefreshRequest createEmptyInstance() => RefreshRequest._();
  @$core.pragma('dart2js:noInline')
  static RefreshRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RefreshRequest>(
          RefreshRequest.$_createMessage);
  static RefreshRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get refreshToken => $_getSZ(0);
  @$pb.TagNumber(1)
  set refreshToken($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRefreshToken() => $_has(0);
  @$pb.TagNumber(1)
  void clearRefreshToken() => $_clearField(1);
}

class Device extends $pb.GeneratedMessage {
  factory Device({
    $core.String? id,
    DeviceKind? kind,
    $core.List<$core.int>? name,
    $0.Timestamp? createdAt,
    $0.Timestamp? lastSeenAt,
    $core.bool? current,
  }) {
    final result = Device._();
    if (id != null) result.id = id;
    if (kind != null) result.kind = kind;
    if (name != null) result.name = name;
    if (createdAt != null) result.createdAt = createdAt;
    if (lastSeenAt != null) result.lastSeenAt = lastSeenAt;
    if (current != null) result.current = current;
    return result;
  }

  Device._();

  factory Device.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Device()..mergeFromBuffer(data, registry);
  factory Device.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Device()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Device',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Device.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aE<DeviceKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: DeviceKind.values)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'name', $pb.PbFieldType.OY)
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'lastSeenAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(6, _omitFieldNames ? '' : 'current')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Device clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Device copyWith(void Function(Device) updates) =>
      super.copyWith((message) => updates(message as Device)) as Device;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Device() / Device.new instead')
  static Device create() => Device._();
  static $pb.GeneratedMessage $_createMessage() => Device._();
  @$core.override
  Device createEmptyInstance() => Device._();
  @$core.pragma('dart2js:noInline')
  static Device getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Device>(Device.$_createMessage);
  static Device? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  DeviceKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(DeviceKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// Encrypted by the client; empty for browsers.
  @$pb.TagNumber(3)
  $core.List<$core.int> get name => $_getN(2);
  @$pb.TagNumber(3)
  set name($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasName() => $_has(2);
  @$pb.TagNumber(3)
  void clearName() => $_clearField(3);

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

  @$pb.TagNumber(5)
  $0.Timestamp get lastSeenAt => $_getN(4);
  @$pb.TagNumber(5)
  set lastSeenAt($0.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasLastSeenAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearLastSeenAt() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.Timestamp ensureLastSeenAt() => $_ensure(4);

  /// Whether this is the device making the request.
  @$pb.TagNumber(6)
  $core.bool get current => $_getBF(5);
  @$pb.TagNumber(6)
  set current($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCurrent() => $_has(5);
  @$pb.TagNumber(6)
  void clearCurrent() => $_clearField(6);
}

/// GET /v1/devices. DELETE /v1/devices/{id} signs a device out;
/// POST /v1/auth/signout signs out the device making the request.
class DeviceList extends $pb.GeneratedMessage {
  factory DeviceList({
    $core.Iterable<Device>? devices,
  }) {
    final result = DeviceList._();
    if (devices != null) result.devices.addAll(devices);
    return result;
  }

  DeviceList._();

  factory DeviceList.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceList()..mergeFromBuffer(data, registry);
  factory DeviceList.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeviceList()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeviceList',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: DeviceList.$_createMessage)
    ..pPM<Device>(1, _omitFieldNames ? '' : 'devices',
        subBuilder: Device.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceList clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeviceList copyWith(void Function(DeviceList) updates) =>
      super.copyWith((message) => updates(message as DeviceList)) as DeviceList;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeviceList() / DeviceList.new instead')
  static DeviceList create() => DeviceList._();
  static $pb.GeneratedMessage $_createMessage() => DeviceList._();
  @$core.override
  DeviceList createEmptyInstance() => DeviceList._();
  @$core.pragma('dart2js:noInline')
  static DeviceList getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeviceList>(DeviceList.$_createMessage);
  static DeviceList? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Device> get devices => $_getList(0);
}

/// GET /v1/auth/methods: how apps can sign in to this server.
class AuthMethods extends $pb.GeneratedMessage {
  factory AuthMethods({
    $core.Iterable<AuthProvider>? providers,
    $core.bool? passkeys,
    $core.bool? nativePasskeys,
    $core.String? passkeyRpId,
  }) {
    final result = AuthMethods._();
    if (providers != null) result.providers.addAll(providers);
    if (passkeys != null) result.passkeys = passkeys;
    if (nativePasskeys != null) result.nativePasskeys = nativePasskeys;
    if (passkeyRpId != null) result.passkeyRpId = passkeyRpId;
    return result;
  }

  AuthMethods._();

  factory AuthMethods.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthMethods()..mergeFromBuffer(data, registry);
  factory AuthMethods.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthMethods()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthMethods',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: AuthMethods.$_createMessage)
    ..pPM<AuthProvider>(1, _omitFieldNames ? '' : 'providers',
        subBuilder: AuthProvider.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'passkeys')
    ..aOB(3, _omitFieldNames ? '' : 'nativePasskeys')
    ..aOS(4, _omitFieldNames ? '' : 'passkeyRpId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthMethods clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthMethods copyWith(void Function(AuthMethods) updates) =>
      super.copyWith((message) => updates(message as AuthMethods))
          as AuthMethods;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AuthMethods() / AuthMethods.new instead')
  static AuthMethods create() => AuthMethods._();
  static $pb.GeneratedMessage $_createMessage() => AuthMethods._();
  @$core.override
  AuthMethods createEmptyInstance() => AuthMethods._();
  @$core.pragma('dart2js:noInline')
  static AuthMethods getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AuthMethods>(
          AuthMethods.$_createMessage);
  static AuthMethods? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<AuthProvider> get providers => $_getList(0);

  /// Whether the server has passkeys. Apps without a system passkey API use
  /// them through /account/app/passkey in the browser.
  @$pb.TagNumber(2)
  $core.bool get passkeys => $_getBF(1);
  @$pb.TagNumber(2)
  set passkeys($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPasskeys() => $_has(1);
  @$pb.TagNumber(2)
  void clearPasskeys() => $_clearField(2);

  /// Whether apps may use the system passkey API (POST /v1/auth/passkey/...):
  /// the server serves the association files that let the official app use
  /// its passkeys, and accepts the app's origins.
  @$pb.TagNumber(3)
  $core.bool get nativePasskeys => $_getBF(2);
  @$pb.TagNumber(3)
  set nativePasskeys($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNativePasskeys() => $_has(2);
  @$pb.TagNumber(3)
  void clearNativePasskeys() => $_clearField(3);

  /// The domain passkeys are bound to. The iOS app also needs it listed in its
  /// own entitlements, so it uses the system API only on servers it knows.
  @$pb.TagNumber(4)
  $core.String get passkeyRpId => $_getSZ(3);
  @$pb.TagNumber(4)
  set passkeyRpId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPasskeyRpId() => $_has(3);
  @$pb.TagNumber(4)
  void clearPasskeyRpId() => $_clearField(4);
}

class AuthProvider extends $pb.GeneratedMessage {
  factory AuthProvider({
    $core.String? id,
    $core.String? name,
    $core.String? issuer,
    $core.String? clientId,
    $core.String? clientSecret,
    $core.bool? native,
    $core.String? iosClientId,
    $core.String? androidClientId,
    $core.bool? iosNative,
  }) {
    final result = AuthProvider._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (issuer != null) result.issuer = issuer;
    if (clientId != null) result.clientId = clientId;
    if (clientSecret != null) result.clientSecret = clientSecret;
    if (native != null) result.native = native;
    if (iosClientId != null) result.iosClientId = iosClientId;
    if (androidClientId != null) result.androidClientId = androidClientId;
    if (iosNative != null) result.iosNative = iosNative;
    return result;
  }

  AuthProvider._();

  factory AuthProvider.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthProvider()..mergeFromBuffer(data, registry);
  factory AuthProvider.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthProvider()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthProvider',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: AuthProvider.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'issuer')
    ..aOS(4, _omitFieldNames ? '' : 'clientId')
    ..aOS(5, _omitFieldNames ? '' : 'clientSecret')
    ..aOB(6, _omitFieldNames ? '' : 'native')
    ..aOS(7, _omitFieldNames ? '' : 'iosClientId')
    ..aOS(8, _omitFieldNames ? '' : 'androidClientId')
    ..aOB(9, _omitFieldNames ? '' : 'iosNative')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthProvider clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthProvider copyWith(void Function(AuthProvider) updates) =>
      super.copyWith((message) => updates(message as AuthProvider))
          as AuthProvider;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AuthProvider() / AuthProvider.new instead')
  static AuthProvider create() => AuthProvider._();
  static $pb.GeneratedMessage $_createMessage() => AuthProvider._();
  @$core.override
  AuthProvider createEmptyInstance() => AuthProvider._();
  @$core.pragma('dart2js:noInline')
  static AuthProvider getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AuthProvider>(
          AuthProvider.$_createMessage);
  static AuthProvider? _defaultInstance;

  /// Used in requests, such as "google".
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Shown on the button.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// The OpenID issuer; the app reads its endpoints from the issuer's
  /// /.well-known/openid-configuration.
  @$pb.TagNumber(3)
  $core.String get issuer => $_getSZ(2);
  @$pb.TagNumber(3)
  set issuer($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasIssuer() => $_has(2);
  @$pb.TagNumber(3)
  void clearIssuer() => $_clearField(3);

  /// The app's own OAuth client. Desktop clients are public, so the secret,
  /// where a provider wants one (Google), is not confidential.
  @$pb.TagNumber(4)
  $core.String get clientId => $_getSZ(3);
  @$pb.TagNumber(4)
  set clientId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasClientId() => $_has(3);
  @$pb.TagNumber(4)
  void clearClientId() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get clientSecret => $_getSZ(4);
  @$pb.TagNumber(5)
  set clientSecret($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasClientSecret() => $_has(4);
  @$pb.TagNumber(5)
  void clearClientSecret() => $_clearField(5);

  /// Whether the app signs in with the provider itself and sends the ID token
  /// to POST /v1/auth/oidc. Otherwise (Apple off Apple devices) it opens
  /// /account/app/{id} in the browser and exchanges the code it gets back at
  /// POST /v1/auth/code.
  @$pb.TagNumber(6)
  $core.bool get native => $_getBF(5);
  @$pb.TagNumber(6)
  set native($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasNative() => $_has(5);
  @$pb.TagNumber(6)
  void clearNative() => $_clearField(6);

  /// Google's iOS client: the iOS app signs in with it itself, redirected to
  /// its reversed ID, such as com.googleusercontent.apps.123:/oauthredirect.
  @$pb.TagNumber(7)
  $core.String get iosClientId => $_getSZ(6);
  @$pb.TagNumber(7)
  set iosClientId($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasIosClientId() => $_has(6);
  @$pb.TagNumber(7)
  void clearIosClientId() => $_clearField(7);

  /// The client Android's Credential Manager issues the ID token for (Google's
  /// web client), set once the server has an Android client registered.
  @$pb.TagNumber(8)
  $core.String get androidClientId => $_getSZ(7);
  @$pb.TagNumber(8)
  set androidClientId($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasAndroidClientId() => $_has(7);
  @$pb.TagNumber(8)
  void clearAndroidClientId() => $_clearField(8);

  /// Whether the iOS app uses the system's own sign-in (Sign in with Apple).
  @$pb.TagNumber(9)
  $core.bool get iosNative => $_getBF(8);
  @$pb.TagNumber(9)
  set iosNative($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasIosNative() => $_has(8);
  @$pb.TagNumber(9)
  void clearIosNative() => $_clearField(9);
}

/// POST /v1/auth/oidc/nonce: a nonce for one app sign-in, valid for five
/// minutes. The provider puts it in the ID token, so a token can be used once.
class OidcNonce extends $pb.GeneratedMessage {
  factory OidcNonce({
    $core.String? nonce,
  }) {
    final result = OidcNonce._();
    if (nonce != null) result.nonce = nonce;
    return result;
  }

  OidcNonce._();

  factory OidcNonce.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OidcNonce()..mergeFromBuffer(data, registry);
  factory OidcNonce.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OidcNonce()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OidcNonce',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: OidcNonce.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'nonce')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OidcNonce clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OidcNonce copyWith(void Function(OidcNonce) updates) =>
      super.copyWith((message) => updates(message as OidcNonce)) as OidcNonce;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use OidcNonce() / OidcNonce.new instead')
  static OidcNonce create() => OidcNonce._();
  static $pb.GeneratedMessage $_createMessage() => OidcNonce._();
  @$core.override
  OidcNonce createEmptyInstance() => OidcNonce._();
  @$core.pragma('dart2js:noInline')
  static OidcNonce getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<OidcNonce>(OidcNonce.$_createMessage);
  static OidcNonce? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get nonce => $_getSZ(0);
  @$pb.TagNumber(1)
  set nonce($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNonce() => $_has(0);
  @$pb.TagNumber(1)
  void clearNonce() => $_clearField(1);
}

/// POST /v1/auth/oidc: signs the app in with an ID token from a provider whose
/// nonce came from POST /v1/auth/oidc/nonce. Answers a Session; an identity the
/// server has not seen gets a new account.
class OidcSignInRequest extends $pb.GeneratedMessage {
  factory OidcSignInRequest({
    $core.String? provider,
    $core.String? idToken,
    $core.List<$core.int>? deviceName,
  }) {
    final result = OidcSignInRequest._();
    if (provider != null) result.provider = provider;
    if (idToken != null) result.idToken = idToken;
    if (deviceName != null) result.deviceName = deviceName;
    return result;
  }

  OidcSignInRequest._();

  factory OidcSignInRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OidcSignInRequest()..mergeFromBuffer(data, registry);
  factory OidcSignInRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OidcSignInRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OidcSignInRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: OidcSignInRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'provider')
    ..aOS(2, _omitFieldNames ? '' : 'idToken')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'deviceName', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OidcSignInRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OidcSignInRequest copyWith(void Function(OidcSignInRequest) updates) =>
      super.copyWith((message) => updates(message as OidcSignInRequest))
          as OidcSignInRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use OidcSignInRequest() / OidcSignInRequest.new instead')
  static OidcSignInRequest create() => OidcSignInRequest._();
  static $pb.GeneratedMessage $_createMessage() => OidcSignInRequest._();
  @$core.override
  OidcSignInRequest createEmptyInstance() => OidcSignInRequest._();
  @$core.pragma('dart2js:noInline')
  static OidcSignInRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<OidcSignInRequest>(
          OidcSignInRequest.$_createMessage);
  static OidcSignInRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get provider => $_getSZ(0);
  @$pb.TagNumber(1)
  set provider($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProvider() => $_has(0);
  @$pb.TagNumber(1)
  void clearProvider() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get idToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set idToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIdToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearIdToken() => $_clearField(2);

  /// The device's name, encrypted by the client.
  @$pb.TagNumber(3)
  $core.List<$core.int> get deviceName => $_getN(2);
  @$pb.TagNumber(3)
  set deviceName($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDeviceName() => $_has(2);
  @$pb.TagNumber(3)
  void clearDeviceName() => $_clearField(3);
}

/// POST /v1/auth/code: swaps the code a browser sign-in sent to the app's
/// loopback address for a Session. The verifier is the PKCE verifier whose
/// S256 challenge the app passed to /account/app/{provider}.
class CodeSignInRequest extends $pb.GeneratedMessage {
  factory CodeSignInRequest({
    $core.String? code,
    $core.String? codeVerifier,
    $core.List<$core.int>? deviceName,
  }) {
    final result = CodeSignInRequest._();
    if (code != null) result.code = code;
    if (codeVerifier != null) result.codeVerifier = codeVerifier;
    if (deviceName != null) result.deviceName = deviceName;
    return result;
  }

  CodeSignInRequest._();

  factory CodeSignInRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CodeSignInRequest()..mergeFromBuffer(data, registry);
  factory CodeSignInRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CodeSignInRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CodeSignInRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: CodeSignInRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'code')
    ..aOS(2, _omitFieldNames ? '' : 'codeVerifier')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'deviceName', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CodeSignInRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CodeSignInRequest copyWith(void Function(CodeSignInRequest) updates) =>
      super.copyWith((message) => updates(message as CodeSignInRequest))
          as CodeSignInRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CodeSignInRequest() / CodeSignInRequest.new instead')
  static CodeSignInRequest create() => CodeSignInRequest._();
  static $pb.GeneratedMessage $_createMessage() => CodeSignInRequest._();
  @$core.override
  CodeSignInRequest createEmptyInstance() => CodeSignInRequest._();
  @$core.pragma('dart2js:noInline')
  static CodeSignInRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CodeSignInRequest>(
          CodeSignInRequest.$_createMessage);
  static CodeSignInRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get code => $_getSZ(0);
  @$pb.TagNumber(1)
  set code($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearCode() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get codeVerifier => $_getSZ(1);
  @$pb.TagNumber(2)
  set codeVerifier($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCodeVerifier() => $_has(1);
  @$pb.TagNumber(2)
  void clearCodeVerifier() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get deviceName => $_getN(2);
  @$pb.TagNumber(3)
  set deviceName($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDeviceName() => $_has(2);
  @$pb.TagNumber(3)
  void clearDeviceName() => $_clearField(3);
}

/// GET /v1/account: the account as the app's settings show it.
class AccountInfo extends $pb.GeneratedMessage {
  factory AccountInfo({
    $core.Iterable<SignInMethod>? methods,
    $fixnum.Int64? storageUsed,
    $fixnum.Int64? storageQuota,
    $0.Timestamp? verifiedUntil,
  }) {
    final result = AccountInfo._();
    if (methods != null) result.methods.addAll(methods);
    if (storageUsed != null) result.storageUsed = storageUsed;
    if (storageQuota != null) result.storageQuota = storageQuota;
    if (verifiedUntil != null) result.verifiedUntil = verifiedUntil;
    return result;
  }

  AccountInfo._();

  factory AccountInfo.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountInfo()..mergeFromBuffer(data, registry);
  factory AccountInfo.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AccountInfo()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AccountInfo',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: AccountInfo.$_createMessage)
    ..pPM<SignInMethod>(1, _omitFieldNames ? '' : 'methods',
        subBuilder: SignInMethod.$_createMessage)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'storageUsed', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'storageQuota', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'verifiedUntil',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountInfo clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AccountInfo copyWith(void Function(AccountInfo) updates) =>
      super.copyWith((message) => updates(message as AccountInfo))
          as AccountInfo;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AccountInfo() / AccountInfo.new instead')
  static AccountInfo create() => AccountInfo._();
  static $pb.GeneratedMessage $_createMessage() => AccountInfo._();
  @$core.override
  AccountInfo createEmptyInstance() => AccountInfo._();
  @$core.pragma('dart2js:noInline')
  static AccountInfo getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<AccountInfo>(
          AccountInfo.$_createMessage);
  static AccountInfo? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<SignInMethod> get methods => $_getList(0);

  /// Bytes synced, and the account's limit; 0 means no limit.
  @$pb.TagNumber(2)
  $fixnum.Int64 get storageUsed => $_getI64(1);
  @$pb.TagNumber(2)
  set storageUsed($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasStorageUsed() => $_has(1);
  @$pb.TagNumber(2)
  void clearStorageUsed() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get storageQuota => $_getI64(2);
  @$pb.TagNumber(3)
  set storageQuota($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasStorageQuota() => $_has(2);
  @$pb.TagNumber(3)
  void clearStorageQuota() => $_clearField(3);

  /// Until when this device may change sign-in methods or delete the account
  /// without confirming it's the owner again (POST /v1/account/confirm).
  @$pb.TagNumber(4)
  $0.Timestamp get verifiedUntil => $_getN(3);
  @$pb.TagNumber(4)
  set verifiedUntil($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasVerifiedUntil() => $_has(3);
  @$pb.TagNumber(4)
  void clearVerifiedUntil() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureVerifiedUntil() => $_ensure(3);
}

class SignInMethod extends $pb.GeneratedMessage {
  factory SignInMethod({
    $core.String? id,
    $core.String? name,
    $core.bool? passkey,
    $0.Timestamp? createdAt,
    $0.Timestamp? lastUsedAt,
  }) {
    final result = SignInMethod._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (passkey != null) result.passkey = passkey;
    if (createdAt != null) result.createdAt = createdAt;
    if (lastUsedAt != null) result.lastUsedAt = lastUsedAt;
    return result;
  }

  SignInMethod._();

  factory SignInMethod.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignInMethod()..mergeFromBuffer(data, registry);
  factory SignInMethod.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignInMethod()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SignInMethod',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: SignInMethod.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOB(3, _omitFieldNames ? '' : 'passkey')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'lastUsedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignInMethod clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignInMethod copyWith(void Function(SignInMethod) updates) =>
      super.copyWith((message) => updates(message as SignInMethod))
          as SignInMethod;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SignInMethod() / SignInMethod.new instead')
  static SignInMethod create() => SignInMethod._();
  static $pb.GeneratedMessage $_createMessage() => SignInMethod._();
  @$core.override
  SignInMethod createEmptyInstance() => SignInMethod._();
  @$core.pragma('dart2js:noInline')
  static SignInMethod getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SignInMethod>(
          SignInMethod.$_createMessage);
  static SignInMethod? _defaultInstance;

  /// Names the method in DELETE /v1/account/methods/{id}.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// The provider's name, such as "Google", or "Passkey".
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get passkey => $_getBF(2);
  @$pb.TagNumber(3)
  set passkey($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPasskey() => $_has(2);
  @$pb.TagNumber(3)
  void clearPasskey() => $_clearField(3);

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

  /// Passkeys only.
  @$pb.TagNumber(5)
  $0.Timestamp get lastUsedAt => $_getN(4);
  @$pb.TagNumber(5)
  set lastUsedAt($0.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasLastUsedAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearLastUsedAt() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.Timestamp ensureLastUsedAt() => $_ensure(4);
}

/// A fresh sign-in with a provider, proving who is at the device: an ID token
/// the app got itself (with a nonce from POST /v1/auth/oidc/nonce), or a code
/// and PKCE verifier from a browser sign-in at /account/app/{provider}.
///
/// POST /v1/account/confirm confirms this device is the account's owner (403
/// when the sign-in is not one of the account's methods). POST
/// /v1/account/methods adds the sign-in as a method (403 until confirmed, 409
/// when another account uses it). Both answer AccountInfo.
class ProviderProof extends $pb.GeneratedMessage {
  factory ProviderProof({
    $core.String? provider,
    $core.String? idToken,
    $core.String? code,
    $core.String? codeVerifier,
  }) {
    final result = ProviderProof._();
    if (provider != null) result.provider = provider;
    if (idToken != null) result.idToken = idToken;
    if (code != null) result.code = code;
    if (codeVerifier != null) result.codeVerifier = codeVerifier;
    return result;
  }

  ProviderProof._();

  factory ProviderProof.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProviderProof()..mergeFromBuffer(data, registry);
  factory ProviderProof.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProviderProof()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ProviderProof',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: ProviderProof.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'provider')
    ..aOS(2, _omitFieldNames ? '' : 'idToken')
    ..aOS(3, _omitFieldNames ? '' : 'code')
    ..aOS(4, _omitFieldNames ? '' : 'codeVerifier')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProviderProof clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProviderProof copyWith(void Function(ProviderProof) updates) =>
      super.copyWith((message) => updates(message as ProviderProof))
          as ProviderProof;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ProviderProof() / ProviderProof.new instead')
  static ProviderProof create() => ProviderProof._();
  static $pb.GeneratedMessage $_createMessage() => ProviderProof._();
  @$core.override
  ProviderProof createEmptyInstance() => ProviderProof._();
  @$core.pragma('dart2js:noInline')
  static ProviderProof getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ProviderProof>(
          ProviderProof.$_createMessage);
  static ProviderProof? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get provider => $_getSZ(0);
  @$pb.TagNumber(1)
  set provider($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProvider() => $_has(0);
  @$pb.TagNumber(1)
  void clearProvider() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get idToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set idToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIdToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearIdToken() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get code => $_getSZ(2);
  @$pb.TagNumber(3)
  set code($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCode() => $_has(2);
  @$pb.TagNumber(3)
  void clearCode() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get codeVerifier => $_getSZ(3);
  @$pb.TagNumber(4)
  set codeVerifier($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCodeVerifier() => $_has(3);
  @$pb.TagNumber(4)
  void clearCodeVerifier() => $_clearField(4);
}

/// POST /v1/account/passkey-ticket: lets this device's account use a passkey
/// in the browser, at `/account/app/passkey?mode=<mode>&ticket=<ticket>`. The
/// ticket works once, for five minutes. Adding a passkey needs a recent
/// confirmation (403 otherwise).
class PasskeyTicketRequest extends $pb.GeneratedMessage {
  factory PasskeyTicketRequest({
    $core.String? mode,
  }) {
    final result = PasskeyTicketRequest._();
    if (mode != null) result.mode = mode;
    return result;
  }

  PasskeyTicketRequest._();

  factory PasskeyTicketRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyTicketRequest()..mergeFromBuffer(data, registry);
  factory PasskeyTicketRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyTicketRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PasskeyTicketRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: PasskeyTicketRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'mode')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyTicketRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyTicketRequest copyWith(void Function(PasskeyTicketRequest) updates) =>
      super.copyWith((message) => updates(message as PasskeyTicketRequest))
          as PasskeyTicketRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PasskeyTicketRequest() / PasskeyTicketRequest.new instead')
  static PasskeyTicketRequest create() => PasskeyTicketRequest._();
  static $pb.GeneratedMessage $_createMessage() => PasskeyTicketRequest._();
  @$core.override
  PasskeyTicketRequest createEmptyInstance() => PasskeyTicketRequest._();
  @$core.pragma('dart2js:noInline')
  static PasskeyTicketRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PasskeyTicketRequest>(
          PasskeyTicketRequest.$_createMessage);
  static PasskeyTicketRequest? _defaultInstance;

  /// "confirm" or "add".
  @$pb.TagNumber(1)
  $core.String get mode => $_getSZ(0);
  @$pb.TagNumber(1)
  set mode($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMode() => $_has(0);
  @$pb.TagNumber(1)
  void clearMode() => $_clearField(1);
}

class PasskeyTicket extends $pb.GeneratedMessage {
  factory PasskeyTicket({
    $core.String? ticket,
  }) {
    final result = PasskeyTicket._();
    if (ticket != null) result.ticket = ticket;
    return result;
  }

  PasskeyTicket._();

  factory PasskeyTicket.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyTicket()..mergeFromBuffer(data, registry);
  factory PasskeyTicket.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyTicket()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PasskeyTicket',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: PasskeyTicket.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'ticket')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyTicket clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyTicket copyWith(void Function(PasskeyTicket) updates) =>
      super.copyWith((message) => updates(message as PasskeyTicket))
          as PasskeyTicket;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PasskeyTicket() / PasskeyTicket.new instead')
  static PasskeyTicket create() => PasskeyTicket._();
  static $pb.GeneratedMessage $_createMessage() => PasskeyTicket._();
  @$core.override
  PasskeyTicket createEmptyInstance() => PasskeyTicket._();
  @$core.pragma('dart2js:noInline')
  static PasskeyTicket getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PasskeyTicket>(
          PasskeyTicket.$_createMessage);
  static PasskeyTicket? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get ticket => $_getSZ(0);
  @$pb.TagNumber(1)
  set ticket($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTicket() => $_has(0);
  @$pb.TagNumber(1)
  void clearTicket() => $_clearField(1);
}

/// POST /v1/auth/passkey/begin: a passkey ceremony for the system passkey API,
/// in a mode as for /account/app/passkey; confirm and add need a ticket. The
/// code it ends with is for code_challenge, as in a browser sign-in.
class PasskeyBeginRequest extends $pb.GeneratedMessage {
  factory PasskeyBeginRequest({
    $core.String? mode,
    $core.String? ticket,
    $core.String? codeChallenge,
  }) {
    final result = PasskeyBeginRequest._();
    if (mode != null) result.mode = mode;
    if (ticket != null) result.ticket = ticket;
    if (codeChallenge != null) result.codeChallenge = codeChallenge;
    return result;
  }

  PasskeyBeginRequest._();

  factory PasskeyBeginRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyBeginRequest()..mergeFromBuffer(data, registry);
  factory PasskeyBeginRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyBeginRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PasskeyBeginRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: PasskeyBeginRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'mode')
    ..aOS(2, _omitFieldNames ? '' : 'ticket')
    ..aOS(3, _omitFieldNames ? '' : 'codeChallenge')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyBeginRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyBeginRequest copyWith(void Function(PasskeyBeginRequest) updates) =>
      super.copyWith((message) => updates(message as PasskeyBeginRequest))
          as PasskeyBeginRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use PasskeyBeginRequest() / PasskeyBeginRequest.new instead')
  static PasskeyBeginRequest create() => PasskeyBeginRequest._();
  static $pb.GeneratedMessage $_createMessage() => PasskeyBeginRequest._();
  @$core.override
  PasskeyBeginRequest createEmptyInstance() => PasskeyBeginRequest._();
  @$core.pragma('dart2js:noInline')
  static PasskeyBeginRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PasskeyBeginRequest>(
          PasskeyBeginRequest.$_createMessage);
  static PasskeyBeginRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get mode => $_getSZ(0);
  @$pb.TagNumber(1)
  set mode($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMode() => $_has(0);
  @$pb.TagNumber(1)
  void clearMode() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get ticket => $_getSZ(1);
  @$pb.TagNumber(2)
  set ticket($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTicket() => $_has(1);
  @$pb.TagNumber(2)
  void clearTicket() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get codeChallenge => $_getSZ(2);
  @$pb.TagNumber(3)
  set codeChallenge($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCodeChallenge() => $_has(2);
  @$pb.TagNumber(3)
  void clearCodeChallenge() => $_clearField(3);
}

class PasskeyBegin extends $pb.GeneratedMessage {
  factory PasskeyBegin({
    $core.String? ceremony,
    $core.String? optionsJson,
  }) {
    final result = PasskeyBegin._();
    if (ceremony != null) result.ceremony = ceremony;
    if (optionsJson != null) result.optionsJson = optionsJson;
    return result;
  }

  PasskeyBegin._();

  factory PasskeyBegin.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyBegin()..mergeFromBuffer(data, registry);
  factory PasskeyBegin.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyBegin()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PasskeyBegin',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: PasskeyBegin.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'ceremony')
    ..aOS(2, _omitFieldNames ? '' : 'optionsJson')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyBegin clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyBegin copyWith(void Function(PasskeyBegin) updates) =>
      super.copyWith((message) => updates(message as PasskeyBegin))
          as PasskeyBegin;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PasskeyBegin() / PasskeyBegin.new instead')
  static PasskeyBegin create() => PasskeyBegin._();
  static $pb.GeneratedMessage $_createMessage() => PasskeyBegin._();
  @$core.override
  PasskeyBegin createEmptyInstance() => PasskeyBegin._();
  @$core.pragma('dart2js:noInline')
  static PasskeyBegin getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PasskeyBegin>(
          PasskeyBegin.$_createMessage);
  static PasskeyBegin? _defaultInstance;

  /// Names the ceremony for POST /v1/auth/passkey/finish?ceremony=...
  @$pb.TagNumber(1)
  $core.String get ceremony => $_getSZ(0);
  @$pb.TagNumber(1)
  set ceremony($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCeremony() => $_has(0);
  @$pb.TagNumber(1)
  void clearCeremony() => $_clearField(1);

  /// The WebAuthn options, as navigator.credentials takes them in JSON
  /// ({"publicKey": ...}).
  @$pb.TagNumber(2)
  $core.String get optionsJson => $_getSZ(1);
  @$pb.TagNumber(2)
  set optionsJson($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOptionsJson() => $_has(1);
  @$pb.TagNumber(2)
  void clearOptionsJson() => $_clearField(2);
}

/// The answer to POST /v1/auth/passkey/finish, whose body is the credential in
/// WebAuthn JSON: a code to exchange at POST /v1/auth/code. A passkey that did
/// not work answers 400 with {"error": message}.
class PasskeyCode extends $pb.GeneratedMessage {
  factory PasskeyCode({
    $core.String? code,
  }) {
    final result = PasskeyCode._();
    if (code != null) result.code = code;
    return result;
  }

  PasskeyCode._();

  factory PasskeyCode.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyCode()..mergeFromBuffer(data, registry);
  factory PasskeyCode.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PasskeyCode()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PasskeyCode',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: PasskeyCode.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'code')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyCode clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PasskeyCode copyWith(void Function(PasskeyCode) updates) =>
      super.copyWith((message) => updates(message as PasskeyCode))
          as PasskeyCode;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PasskeyCode() / PasskeyCode.new instead')
  static PasskeyCode create() => PasskeyCode._();
  static $pb.GeneratedMessage $_createMessage() => PasskeyCode._();
  @$core.override
  PasskeyCode createEmptyInstance() => PasskeyCode._();
  @$core.pragma('dart2js:noInline')
  static PasskeyCode getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PasskeyCode>(
          PasskeyCode.$_createMessage);
  static PasskeyCode? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get code => $_getSZ(0);
  @$pb.TagNumber(1)
  set code($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearCode() => $_clearField(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
