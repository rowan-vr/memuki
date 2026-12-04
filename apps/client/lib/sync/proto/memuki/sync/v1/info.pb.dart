// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/info.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

/// What a server tells clients before they sync, served at GET /v1/info.
class ServerInfo extends $pb.GeneratedMessage {
  factory ServerInfo({
    $core.Iterable<$core.int>? protocolVersions,
  }) {
    final result = ServerInfo._();
    if (protocolVersions != null)
      result.protocolVersions.addAll(protocolVersions);
    return result;
  }

  ServerInfo._();

  factory ServerInfo.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ServerInfo()..mergeFromBuffer(data, registry);
  factory ServerInfo.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ServerInfo()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ServerInfo',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: ServerInfo.$_createMessage)
    ..p<$core.int>(
        1, _omitFieldNames ? '' : 'protocolVersions', $pb.PbFieldType.KU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ServerInfo clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ServerInfo copyWith(void Function(ServerInfo) updates) =>
      super.copyWith((message) => updates(message as ServerInfo)) as ServerInfo;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ServerInfo() / ServerInfo.new instead')
  static ServerInfo create() => ServerInfo._();
  static $pb.GeneratedMessage $_createMessage() => ServerInfo._();
  @$core.override
  ServerInfo createEmptyInstance() => ServerInfo._();
  @$core.pragma('dart2js:noInline')
  static ServerInfo getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ServerInfo>(ServerInfo.$_createMessage);
  static ServerInfo? _defaultInstance;

  /// Protocol versions the server accepts, oldest first.
  @$pb.TagNumber(1)
  $pb.PbList<$core.int> get protocolVersions => $_getList(0);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
