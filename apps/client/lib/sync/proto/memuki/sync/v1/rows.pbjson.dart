// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/rows.proto.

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

@$core.Deprecated('Use syncBatchDescriptor instead')
const SyncBatch$json = {
  '1': 'SyncBatch',
  '2': [
    {
      '1': 'rows',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.Row',
      '10': 'rows'
    },
  ],
};

/// Descriptor for `SyncBatch`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List syncBatchDescriptor = $convert.base64Decode(
    'CglTeW5jQmF0Y2gSJwoEcm93cxgBIAMoCzITLm1lbXVraS5zeW5jLnYxLlJvd1IEcm93cw==');

@$core.Deprecated('Use rowDescriptor instead')
const Row$json = {
  '1': 'Row',
  '2': [
    {'1': 'table', '3': 1, '4': 1, '5': 9, '10': 'table'},
    {'1': 'key', '3': 2, '4': 1, '5': 12, '10': 'key'},
    {'1': 'hlc', '3': 3, '4': 1, '5': 9, '10': 'hlc'},
    {'1': 'deleted', '3': 4, '4': 1, '5': 8, '10': 'deleted'},
    {
      '1': 'columns',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.Row.ColumnsEntry',
      '10': 'columns'
    },
  ],
  '3': [Row_ColumnsEntry$json],
};

@$core.Deprecated('Use rowDescriptor instead')
const Row_ColumnsEntry$json = {
  '1': 'ColumnsEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {
      '1': 'value',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.memuki.sync.v1.Value',
      '10': 'value'
    },
  ],
  '7': {'7': true},
};

/// Descriptor for `Row`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rowDescriptor = $convert.base64Decode(
    'CgNSb3cSFAoFdGFibGUYASABKAlSBXRhYmxlEhAKA2tleRgCIAEoDFIDa2V5EhAKA2hsYxgDIA'
    'EoCVIDaGxjEhgKB2RlbGV0ZWQYBCABKAhSB2RlbGV0ZWQSOgoHY29sdW1ucxgFIAMoCzIgLm1l'
    'bXVraS5zeW5jLnYxLlJvdy5Db2x1bW5zRW50cnlSB2NvbHVtbnMaUQoMQ29sdW1uc0VudHJ5Eh'
    'AKA2tleRgBIAEoCVIDa2V5EisKBXZhbHVlGAIgASgLMhUubWVtdWtpLnN5bmMudjEuVmFsdWVS'
    'BXZhbHVlOgI4AQ==');

@$core.Deprecated('Use valueDescriptor instead')
const Value$json = {
  '1': 'Value',
  '2': [
    {'1': 'integer', '3': 1, '4': 1, '5': 3, '9': 0, '10': 'integer'},
    {'1': 'real', '3': 2, '4': 1, '5': 1, '9': 0, '10': 'real'},
    {'1': 'text', '3': 3, '4': 1, '5': 9, '9': 0, '10': 'text'},
    {'1': 'blob', '3': 4, '4': 1, '5': 12, '9': 0, '10': 'blob'},
    {'1': 'null_value', '3': 5, '4': 1, '5': 8, '9': 0, '10': 'nullValue'},
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Value`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List valueDescriptor = $convert.base64Decode(
    'CgVWYWx1ZRIaCgdpbnRlZ2VyGAEgASgDSABSB2ludGVnZXISFAoEcmVhbBgCIAEoAUgAUgRyZW'
    'FsEhQKBHRleHQYAyABKAlIAFIEdGV4dBIUCgRibG9iGAQgASgMSABSBGJsb2ISHwoKbnVsbF92'
    'YWx1ZRgFIAEoCEgAUgludWxsVmFsdWVCBgoEa2luZA==');
