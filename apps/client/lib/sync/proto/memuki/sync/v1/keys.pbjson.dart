// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/keys.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use keySlotDescriptor instead')
const KeySlot$json = {
  '1': 'KeySlot',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'kind', '3': 2, '4': 1, '5': 9, '10': 'kind'},
    {'1': 'wrapped', '3': 3, '4': 1, '5': 12, '10': 'wrapped'},
    {
      '1': 'created_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {'1': 'passkey_id', '3': 5, '4': 1, '5': 12, '10': 'passkeyId'},
  ],
};

/// Descriptor for `KeySlot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List keySlotDescriptor = $convert.base64Decode(
    'CgdLZXlTbG90Eg4KAmlkGAEgASgJUgJpZBISCgRraW5kGAIgASgJUgRraW5kEhgKB3dyYXBwZW'
    'QYAyABKAxSB3dyYXBwZWQSOQoKY3JlYXRlZF9hdBgEIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5U'
    'aW1lc3RhbXBSCWNyZWF0ZWRBdBIdCgpwYXNza2V5X2lkGAUgASgMUglwYXNza2V5SWQ=');

@$core.Deprecated('Use keySlotListDescriptor instead')
const KeySlotList$json = {
  '1': 'KeySlotList',
  '2': [
    {
      '1': 'slots',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.KeySlot',
      '10': 'slots'
    },
  ],
};

/// Descriptor for `KeySlotList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List keySlotListDescriptor = $convert.base64Decode(
    'CgtLZXlTbG90TGlzdBItCgVzbG90cxgBIAMoCzIXLm1lbXVraS5zeW5jLnYxLktleVNsb3RSBX'
    'Nsb3Rz');

@$core.Deprecated('Use collectionKeyDescriptor instead')
const CollectionKey$json = {
  '1': 'CollectionKey',
  '2': [
    {'1': 'wrapped_key', '3': 1, '4': 1, '5': 12, '10': 'wrappedKey'},
  ],
};

/// Descriptor for `CollectionKey`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List collectionKeyDescriptor = $convert.base64Decode(
    'Cg1Db2xsZWN0aW9uS2V5Eh8KC3dyYXBwZWRfa2V5GAEgASgMUgp3cmFwcGVkS2V5');

@$core.Deprecated('Use deviceNameDescriptor instead')
const DeviceName$json = {
  '1': 'DeviceName',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 12, '10': 'name'},
  ],
};

/// Descriptor for `DeviceName`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deviceNameDescriptor =
    $convert.base64Decode('CgpEZXZpY2VOYW1lEhIKBG5hbWUYASABKAxSBG5hbWU=');

@$core.Deprecated('Use enrollmentDescriptor instead')
const Enrollment$json = {
  '1': 'Enrollment',
  '2': [
    {'1': 'sealed', '3': 1, '4': 1, '5': 12, '10': 'sealed'},
  ],
};

/// Descriptor for `Enrollment`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List enrollmentDescriptor =
    $convert.base64Decode('CgpFbnJvbGxtZW50EhYKBnNlYWxlZBgBIAEoDFIGc2VhbGVk');
