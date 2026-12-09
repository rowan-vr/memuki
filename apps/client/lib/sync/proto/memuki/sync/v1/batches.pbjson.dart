// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/batches.proto.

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

@$core.Deprecated('Use pushRequestDescriptor instead')
const PushRequest$json = {
  '1': 'PushRequest',
  '2': [
    {'1': 'batch_id', '3': 1, '4': 1, '5': 9, '10': 'batchId'},
    {'1': 'data', '3': 2, '4': 1, '5': 12, '10': 'data'},
  ],
};

/// Descriptor for `PushRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pushRequestDescriptor = $convert.base64Decode(
    'CgtQdXNoUmVxdWVzdBIZCghiYXRjaF9pZBgBIAEoCVIHYmF0Y2hJZBISCgRkYXRhGAIgASgMUg'
    'RkYXRh');

@$core.Deprecated('Use pushResponseDescriptor instead')
const PushResponse$json = {
  '1': 'PushResponse',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 4, '10': 'seq'},
  ],
};

/// Descriptor for `PushResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pushResponseDescriptor =
    $convert.base64Decode('CgxQdXNoUmVzcG9uc2USEAoDc2VxGAEgASgEUgNzZXE=');

@$core.Deprecated('Use batchPageDescriptor instead')
const BatchPage$json = {
  '1': 'BatchPage',
  '2': [
    {
      '1': 'batches',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.Batch',
      '10': 'batches'
    },
    {'1': 'more', '3': 2, '4': 1, '5': 8, '10': 'more'},
  ],
};

/// Descriptor for `BatchPage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List batchPageDescriptor = $convert.base64Decode(
    'CglCYXRjaFBhZ2USLwoHYmF0Y2hlcxgBIAMoCzIVLm1lbXVraS5zeW5jLnYxLkJhdGNoUgdiYX'
    'RjaGVzEhIKBG1vcmUYAiABKAhSBG1vcmU=');

@$core.Deprecated('Use batchDescriptor instead')
const Batch$json = {
  '1': 'Batch',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 4, '10': 'seq'},
    {'1': 'batch_id', '3': 2, '4': 1, '5': 9, '10': 'batchId'},
    {'1': 'data', '3': 3, '4': 1, '5': 12, '10': 'data'},
  ],
};

/// Descriptor for `Batch`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List batchDescriptor = $convert.base64Decode(
    'CgVCYXRjaBIQCgNzZXEYASABKARSA3NlcRIZCghiYXRjaF9pZBgCIAEoCVIHYmF0Y2hJZBISCg'
    'RkYXRhGAMgASgMUgRkYXRh');

@$core.Deprecated('Use collectionListDescriptor instead')
const CollectionList$json = {
  '1': 'CollectionList',
  '2': [
    {
      '1': 'collections',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.Collection',
      '10': 'collections'
    },
  ],
};

/// Descriptor for `CollectionList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List collectionListDescriptor = $convert.base64Decode(
    'Cg5Db2xsZWN0aW9uTGlzdBI8Cgtjb2xsZWN0aW9ucxgBIAMoCzIaLm1lbXVraS5zeW5jLnYxLk'
    'NvbGxlY3Rpb25SC2NvbGxlY3Rpb25z');

@$core.Deprecated('Use collectionDescriptor instead')
const Collection$json = {
  '1': 'Collection',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
    {'1': 'bytes', '3': 3, '4': 1, '5': 4, '10': 'bytes'},
    {'1': 'wrapped_key', '3': 4, '4': 1, '5': 12, '10': 'wrappedKey'},
    {'1': 'snapshot_seq', '3': 5, '4': 1, '5': 4, '10': 'snapshotSeq'},
    {'1': 'snapshot_bytes', '3': 6, '4': 1, '5': 4, '10': 'snapshotBytes'},
    {'1': 'epoch', '3': 7, '4': 1, '5': 3, '10': 'epoch'},
    {'1': 'media_bytes', '3': 8, '4': 1, '5': 4, '10': 'mediaBytes'},
  ],
};

/// Descriptor for `Collection`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List collectionDescriptor = $convert.base64Decode(
    'CgpDb2xsZWN0aW9uEg4KAmlkGAEgASgJUgJpZBIQCgNzZXEYAiABKARSA3NlcRIUCgVieXRlcx'
    'gDIAEoBFIFYnl0ZXMSHwoLd3JhcHBlZF9rZXkYBCABKAxSCndyYXBwZWRLZXkSIQoMc25hcHNo'
    'b3Rfc2VxGAUgASgEUgtzbmFwc2hvdFNlcRIlCg5zbmFwc2hvdF9ieXRlcxgGIAEoBFINc25hcH'
    'Nob3RCeXRlcxIUCgVlcG9jaBgHIAEoA1IFZXBvY2gSHwoLbWVkaWFfYnl0ZXMYCCABKARSCm1l'
    'ZGlhQnl0ZXM=');

@$core.Deprecated('Use snapshotCommitDescriptor instead')
const SnapshotCommit$json = {
  '1': 'SnapshotCommit',
  '2': [
    {'1': 'upload_id', '3': 1, '4': 1, '5': 9, '10': 'uploadId'},
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
    {'1': 'chunks', '3': 3, '4': 1, '5': 13, '10': 'chunks'},
  ],
};

/// Descriptor for `SnapshotCommit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List snapshotCommitDescriptor = $convert.base64Decode(
    'Cg5TbmFwc2hvdENvbW1pdBIbCgl1cGxvYWRfaWQYASABKAlSCHVwbG9hZElkEhAKA3NlcRgCIA'
    'EoBFIDc2VxEhYKBmNodW5rcxgDIAEoDVIGY2h1bmtz');

@$core.Deprecated('Use snapshotDescriptor instead')
const Snapshot$json = {
  '1': 'Snapshot',
  '2': [
    {'1': 'upload_id', '3': 1, '4': 1, '5': 9, '10': 'uploadId'},
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
    {'1': 'chunks', '3': 3, '4': 1, '5': 13, '10': 'chunks'},
    {'1': 'bytes', '3': 4, '4': 1, '5': 4, '10': 'bytes'},
  ],
};

/// Descriptor for `Snapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List snapshotDescriptor = $convert.base64Decode(
    'CghTbmFwc2hvdBIbCgl1cGxvYWRfaWQYASABKAlSCHVwbG9hZElkEhAKA3NlcRgCIAEoBFIDc2'
    'VxEhYKBmNodW5rcxgDIAEoDVIGY2h1bmtzEhQKBWJ5dGVzGAQgASgEUgVieXRlcw==');

@$core.Deprecated('Use mediaListDescriptor instead')
const MediaList$json = {
  '1': 'MediaList',
  '2': [
    {
      '1': 'objects',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.memuki.sync.v1.MediaObject',
      '10': 'objects'
    },
  ],
};

/// Descriptor for `MediaList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaListDescriptor = $convert.base64Decode(
    'CglNZWRpYUxpc3QSNQoHb2JqZWN0cxgBIAMoCzIbLm1lbXVraS5zeW5jLnYxLk1lZGlhT2JqZW'
    'N0UgdvYmplY3Rz');

@$core.Deprecated('Use mediaObjectDescriptor instead')
const MediaObject$json = {
  '1': 'MediaObject',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'chunks', '3': 2, '4': 1, '5': 13, '10': 'chunks'},
    {'1': 'bytes', '3': 3, '4': 1, '5': 4, '10': 'bytes'},
    {'1': 'committed', '3': 4, '4': 1, '5': 8, '10': 'committed'},
    {'1': 'staged', '3': 5, '4': 3, '5': 13, '10': 'staged'},
  ],
};

/// Descriptor for `MediaObject`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaObjectDescriptor = $convert.base64Decode(
    'CgtNZWRpYU9iamVjdBIOCgJpZBgBIAEoCVICaWQSFgoGY2h1bmtzGAIgASgNUgZjaHVua3MSFA'
    'oFYnl0ZXMYAyABKARSBWJ5dGVzEhwKCWNvbW1pdHRlZBgEIAEoCFIJY29tbWl0dGVkEhYKBnN0'
    'YWdlZBgFIAMoDVIGc3RhZ2Vk');

@$core.Deprecated('Use mediaCommitDescriptor instead')
const MediaCommit$json = {
  '1': 'MediaCommit',
  '2': [
    {'1': 'chunks', '3': 1, '4': 1, '5': 13, '10': 'chunks'},
  ],
};

/// Descriptor for `MediaCommit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaCommitDescriptor = $convert
    .base64Decode('CgtNZWRpYUNvbW1pdBIWCgZjaHVua3MYASABKA1SBmNodW5rcw==');
