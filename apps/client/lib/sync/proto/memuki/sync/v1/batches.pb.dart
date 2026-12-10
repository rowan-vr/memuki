// This is a generated file - do not edit.
//
// Generated from memuki/sync/v1/batches.proto.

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

/// POST /v1/collections/{collection_id}/batches. The first push to a collection
/// ID claims it for the account; a collection of another account answers 404.
/// Answers PushResponse, 413 when data is over 1 MiB, or 507 when the batch
/// would take the account over its storage quota.
class PushRequest extends $pb.GeneratedMessage {
  factory PushRequest({
    $core.String? batchId,
    $core.List<$core.int>? data,
  }) {
    final result = PushRequest._();
    if (batchId != null) result.batchId = batchId;
    if (data != null) result.data = data;
    return result;
  }

  PushRequest._();

  factory PushRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushRequest()..mergeFromBuffer(data, registry);
  factory PushRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PushRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: PushRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'batchId')
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'data', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushRequest copyWith(void Function(PushRequest) updates) =>
      super.copyWith((message) => updates(message as PushRequest))
          as PushRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PushRequest() / PushRequest.new instead')
  static PushRequest create() => PushRequest._();
  static $pb.GeneratedMessage $_createMessage() => PushRequest._();
  @$core.override
  PushRequest createEmptyInstance() => PushRequest._();
  @$core.pragma('dart2js:noInline')
  static PushRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PushRequest>(
          PushRequest.$_createMessage);
  static PushRequest? _defaultInstance;

  /// A UUID made by the client. Pushing the same ID again, such as after a lost
  /// response, stores nothing and answers the batch's first sequence number.
  @$pb.TagNumber(1)
  $core.String get batchId => $_getSZ(0);
  @$pb.TagNumber(1)
  set batchId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasBatchId() => $_has(0);
  @$pb.TagNumber(1)
  void clearBatchId() => $_clearField(1);

  /// The batch, encrypted by the client. The server does not read it.
  @$pb.TagNumber(2)
  $core.List<$core.int> get data => $_getN(1);
  @$pb.TagNumber(2)
  set data($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasData() => $_has(1);
  @$pb.TagNumber(2)
  void clearData() => $_clearField(2);
}

class PushResponse extends $pb.GeneratedMessage {
  factory PushResponse({
    $fixnum.Int64? seq,
  }) {
    final result = PushResponse._();
    if (seq != null) result.seq = seq;
    return result;
  }

  PushResponse._();

  factory PushResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushResponse()..mergeFromBuffer(data, registry);
  factory PushResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PushResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PushResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: PushResponse.$_createMessage)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PushResponse copyWith(void Function(PushResponse) updates) =>
      super.copyWith((message) => updates(message as PushResponse))
          as PushResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PushResponse() / PushResponse.new instead')
  static PushResponse create() => PushResponse._();
  static $pb.GeneratedMessage $_createMessage() => PushResponse._();
  @$core.override
  PushResponse createEmptyInstance() => PushResponse._();
  @$core.pragma('dart2js:noInline')
  static PushResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PushResponse>(
          PushResponse.$_createMessage);
  static PushResponse? _defaultInstance;

  /// The batch's place in the collection: 1 for the first batch, then one more
  /// for each batch, without gaps.
  @$pb.TagNumber(1)
  $fixnum.Int64 get seq => $_getI64(0);
  @$pb.TagNumber(1)
  set seq($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSeq() => $_has(0);
  @$pb.TagNumber(1)
  void clearSeq() => $_clearField(1);
}

/// `GET /v1/collections/{collection_id}/batches?after=<seq>` answers a
/// BatchPage of the batches after seq (0 for all), oldest first. A collection
/// nobody has pushed to yet answers 404. Answers 410 when seq is older than the
/// collection's snapshot, which replaced the batches up to its seq: get the
/// snapshot, then pull after its seq.
class BatchPage extends $pb.GeneratedMessage {
  factory BatchPage({
    $core.Iterable<Batch>? batches,
    $core.bool? more,
  }) {
    final result = BatchPage._();
    if (batches != null) result.batches.addAll(batches);
    if (more != null) result.more = more;
    return result;
  }

  BatchPage._();

  factory BatchPage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BatchPage()..mergeFromBuffer(data, registry);
  factory BatchPage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BatchPage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BatchPage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: BatchPage.$_createMessage)
    ..pPM<Batch>(1, _omitFieldNames ? '' : 'batches',
        subBuilder: Batch.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'more')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BatchPage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BatchPage copyWith(void Function(BatchPage) updates) =>
      super.copyWith((message) => updates(message as BatchPage)) as BatchPage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BatchPage() / BatchPage.new instead')
  static BatchPage create() => BatchPage._();
  static $pb.GeneratedMessage $_createMessage() => BatchPage._();
  @$core.override
  BatchPage createEmptyInstance() => BatchPage._();
  @$core.pragma('dart2js:noInline')
  static BatchPage getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BatchPage>(BatchPage.$_createMessage);
  static BatchPage? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Batch> get batches => $_getList(0);

  /// Whether more batches follow; pull again after the last one's seq.
  @$pb.TagNumber(2)
  $core.bool get more => $_getBF(1);
  @$pb.TagNumber(2)
  set more($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMore() => $_has(1);
  @$pb.TagNumber(2)
  void clearMore() => $_clearField(2);
}

class Batch extends $pb.GeneratedMessage {
  factory Batch({
    $fixnum.Int64? seq,
    $core.String? batchId,
    $core.List<$core.int>? data,
  }) {
    final result = Batch._();
    if (seq != null) result.seq = seq;
    if (batchId != null) result.batchId = batchId;
    if (data != null) result.data = data;
    return result;
  }

  Batch._();

  factory Batch.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Batch()..mergeFromBuffer(data, registry);
  factory Batch.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Batch()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Batch',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Batch.$_createMessage)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(2, _omitFieldNames ? '' : 'batchId')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'data', $pb.PbFieldType.OY)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Batch clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Batch copyWith(void Function(Batch) updates) =>
      super.copyWith((message) => updates(message as Batch)) as Batch;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Batch() / Batch.new instead')
  static Batch create() => Batch._();
  static $pb.GeneratedMessage $_createMessage() => Batch._();
  @$core.override
  Batch createEmptyInstance() => Batch._();
  @$core.pragma('dart2js:noInline')
  static Batch getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Batch>(Batch.$_createMessage);
  static Batch? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get seq => $_getI64(0);
  @$pb.TagNumber(1)
  set seq($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSeq() => $_has(0);
  @$pb.TagNumber(1)
  void clearSeq() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get batchId => $_getSZ(1);
  @$pb.TagNumber(2)
  set batchId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBatchId() => $_has(1);
  @$pb.TagNumber(2)
  void clearBatchId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get data => $_getN(2);
  @$pb.TagNumber(3)
  set data($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasData() => $_has(2);
  @$pb.TagNumber(3)
  void clearData() => $_clearField(3);
}

/// GET /v1/collections: the account's synced collections.
class CollectionList extends $pb.GeneratedMessage {
  factory CollectionList({
    $core.Iterable<Collection>? collections,
  }) {
    final result = CollectionList._();
    if (collections != null) result.collections.addAll(collections);
    return result;
  }

  CollectionList._();

  factory CollectionList.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CollectionList()..mergeFromBuffer(data, registry);
  factory CollectionList.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CollectionList()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CollectionList',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: CollectionList.$_createMessage)
    ..pPM<Collection>(1, _omitFieldNames ? '' : 'collections',
        subBuilder: Collection.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CollectionList clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CollectionList copyWith(void Function(CollectionList) updates) =>
      super.copyWith((message) => updates(message as CollectionList))
          as CollectionList;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CollectionList() / CollectionList.new instead')
  static CollectionList create() => CollectionList._();
  static $pb.GeneratedMessage $_createMessage() => CollectionList._();
  @$core.override
  CollectionList createEmptyInstance() => CollectionList._();
  @$core.pragma('dart2js:noInline')
  static CollectionList getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CollectionList>(
          CollectionList.$_createMessage);
  static CollectionList? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Collection> get collections => $_getList(0);
}

class Collection extends $pb.GeneratedMessage {
  factory Collection({
    $core.String? id,
    $fixnum.Int64? seq,
    $fixnum.Int64? bytes,
    $core.List<$core.int>? wrappedKey,
    $fixnum.Int64? snapshotSeq,
    $fixnum.Int64? snapshotBytes,
    $fixnum.Int64? epoch,
    $fixnum.Int64? mediaBytes,
  }) {
    final result = Collection._();
    if (id != null) result.id = id;
    if (seq != null) result.seq = seq;
    if (bytes != null) result.bytes = bytes;
    if (wrappedKey != null) result.wrappedKey = wrappedKey;
    if (snapshotSeq != null) result.snapshotSeq = snapshotSeq;
    if (snapshotBytes != null) result.snapshotBytes = snapshotBytes;
    if (epoch != null) result.epoch = epoch;
    if (mediaBytes != null) result.mediaBytes = mediaBytes;
    return result;
  }

  Collection._();

  factory Collection.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Collection()..mergeFromBuffer(data, registry);
  factory Collection.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Collection()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Collection',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Collection.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'bytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'wrappedKey', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'snapshotSeq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'snapshotBytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(7, _omitFieldNames ? '' : 'epoch')
    ..a<$fixnum.Int64>(
        8, _omitFieldNames ? '' : 'mediaBytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Collection clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Collection copyWith(void Function(Collection) updates) =>
      super.copyWith((message) => updates(message as Collection)) as Collection;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Collection() / Collection.new instead')
  static Collection create() => Collection._();
  static $pb.GeneratedMessage $_createMessage() => Collection._();
  @$core.override
  Collection createEmptyInstance() => Collection._();
  @$core.pragma('dart2js:noInline')
  static Collection getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Collection>(Collection.$_createMessage);
  static Collection? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// The sequence number of the latest batch.
  @$pb.TagNumber(2)
  $fixnum.Int64 get seq => $_getI64(1);
  @$pb.TagNumber(2)
  set seq($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeq() => $_clearField(2);

  /// The size of the collection's batches and snapshot.
  @$pb.TagNumber(3)
  $fixnum.Int64 get bytes => $_getI64(2);
  @$pb.TagNumber(3)
  set bytes($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBytes() => $_has(2);
  @$pb.TagNumber(3)
  void clearBytes() => $_clearField(3);

  /// The collection's key, wrapped by the account's data key; empty until a
  /// device sets it (PUT /v1/collections/{id}/key).
  @$pb.TagNumber(4)
  $core.List<$core.int> get wrappedKey => $_getN(3);
  @$pb.TagNumber(4)
  set wrappedKey($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasWrappedKey() => $_has(3);
  @$pb.TagNumber(4)
  void clearWrappedKey() => $_clearField(4);

  /// The batch the latest snapshot is taken at, and its size; 0 without one.
  @$pb.TagNumber(5)
  $fixnum.Int64 get snapshotSeq => $_getI64(4);
  @$pb.TagNumber(5)
  set snapshotSeq($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSnapshotSeq() => $_has(4);
  @$pb.TagNumber(5)
  void clearSnapshotSeq() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get snapshotBytes => $_getI64(5);
  @$pb.TagNumber(6)
  set snapshotBytes($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSnapshotBytes() => $_has(5);
  @$pb.TagNumber(6)
  void clearSnapshotBytes() => $_clearField(6);

  /// When the server created the collection, in microseconds since the Unix
  /// epoch. It changes when the collection is deleted from the server and
  /// pushed again, which tells a device to upload all of it again.
  @$pb.TagNumber(7)
  $fixnum.Int64 get epoch => $_getI64(6);
  @$pb.TagNumber(7)
  set epoch($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasEpoch() => $_has(6);
  @$pb.TagNumber(7)
  void clearEpoch() => $_clearField(7);

  /// The size of the collection's media files, uploaded or being uploaded.
  @$pb.TagNumber(8)
  $fixnum.Int64 get mediaBytes => $_getI64(7);
  @$pb.TagNumber(8)
  set mediaBytes($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasMediaBytes() => $_has(7);
  @$pb.TagNumber(8)
  void clearMediaBytes() => $_clearField(8);
}

/// A snapshot is a SyncBatch of every row of a collection as of batch seq,
/// encrypted by the client and cut into chunks of at most 1 MiB. Upload each
/// chunk with `PUT /v1/collections/{id}/snapshot/{upload_id}/{index}` (the raw
/// bytes; uploading index 0 drops an unfinished upload), then commit it with
/// `POST /v1/collections/{id}/snapshot` and a SnapshotCommit. Committing
/// replaces the previous snapshot and deletes the batches up to seq. It answers
/// 409 when chunks are missing or seq is not newer than the current snapshot.
/// A chunk answers 507 when it would take the account over its quota.
class SnapshotCommit extends $pb.GeneratedMessage {
  factory SnapshotCommit({
    $core.String? uploadId,
    $fixnum.Int64? seq,
    $core.int? chunks,
  }) {
    final result = SnapshotCommit._();
    if (uploadId != null) result.uploadId = uploadId;
    if (seq != null) result.seq = seq;
    if (chunks != null) result.chunks = chunks;
    return result;
  }

  SnapshotCommit._();

  factory SnapshotCommit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotCommit()..mergeFromBuffer(data, registry);
  factory SnapshotCommit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SnapshotCommit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SnapshotCommit',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: SnapshotCommit.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'uploadId')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'chunks', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotCommit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SnapshotCommit copyWith(void Function(SnapshotCommit) updates) =>
      super.copyWith((message) => updates(message as SnapshotCommit))
          as SnapshotCommit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SnapshotCommit() / SnapshotCommit.new instead')
  static SnapshotCommit create() => SnapshotCommit._();
  static $pb.GeneratedMessage $_createMessage() => SnapshotCommit._();
  @$core.override
  SnapshotCommit createEmptyInstance() => SnapshotCommit._();
  @$core.pragma('dart2js:noInline')
  static SnapshotCommit getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SnapshotCommit>(
          SnapshotCommit.$_createMessage);
  static SnapshotCommit? _defaultInstance;

  /// A UUID made by the client for this upload.
  @$pb.TagNumber(1)
  $core.String get uploadId => $_getSZ(0);
  @$pb.TagNumber(1)
  set uploadId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUploadId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUploadId() => $_clearField(1);

  /// The last batch the snapshot includes; at most the collection's seq.
  @$pb.TagNumber(2)
  $fixnum.Int64 get seq => $_getI64(1);
  @$pb.TagNumber(2)
  set seq($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeq() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get chunks => $_getIZ(2);
  @$pb.TagNumber(3)
  set chunks($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasChunks() => $_has(2);
  @$pb.TagNumber(3)
  void clearChunks() => $_clearField(3);
}

/// `GET /v1/collections/{id}/snapshot` answers the current snapshot, or 404
/// without one. Its chunks are at `GET /v1/collections/{id}/snapshot/
/// {upload_id}/{index}`; they answer 404 once a newer snapshot replaced it.
class Snapshot extends $pb.GeneratedMessage {
  factory Snapshot({
    $core.String? uploadId,
    $fixnum.Int64? seq,
    $core.int? chunks,
    $fixnum.Int64? bytes,
  }) {
    final result = Snapshot._();
    if (uploadId != null) result.uploadId = uploadId;
    if (seq != null) result.seq = seq;
    if (chunks != null) result.chunks = chunks;
    if (bytes != null) result.bytes = bytes;
    return result;
  }

  Snapshot._();

  factory Snapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Snapshot()..mergeFromBuffer(data, registry);
  factory Snapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Snapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Snapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: Snapshot.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'uploadId')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'chunks', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(4, _omitFieldNames ? '' : 'bytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Snapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Snapshot copyWith(void Function(Snapshot) updates) =>
      super.copyWith((message) => updates(message as Snapshot)) as Snapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Snapshot() / Snapshot.new instead')
  static Snapshot create() => Snapshot._();
  static $pb.GeneratedMessage $_createMessage() => Snapshot._();
  @$core.override
  Snapshot createEmptyInstance() => Snapshot._();
  @$core.pragma('dart2js:noInline')
  static Snapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Snapshot>(Snapshot.$_createMessage);
  static Snapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get uploadId => $_getSZ(0);
  @$pb.TagNumber(1)
  set uploadId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUploadId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUploadId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get seq => $_getI64(1);
  @$pb.TagNumber(2)
  set seq($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeq() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get chunks => $_getIZ(2);
  @$pb.TagNumber(3)
  set chunks($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasChunks() => $_has(2);
  @$pb.TagNumber(3)
  void clearChunks() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get bytes => $_getI64(3);
  @$pb.TagNumber(4)
  set bytes($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBytes() => $_has(3);
  @$pb.TagNumber(4)
  void clearBytes() => $_clearField(4);
}

/// GET /v1/collections/{id}/media: the collection's uploaded media files.
/// With ?staged=1, also those being uploaded, with their staged chunks, so a
/// client can resume uploads without asking about each file.
class MediaList extends $pb.GeneratedMessage {
  factory MediaList({
    $core.Iterable<MediaObject>? objects,
  }) {
    final result = MediaList._();
    if (objects != null) result.objects.addAll(objects);
    return result;
  }

  MediaList._();

  factory MediaList.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaList()..mergeFromBuffer(data, registry);
  factory MediaList.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaList()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MediaList',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: MediaList.$_createMessage)
    ..pPM<MediaObject>(1, _omitFieldNames ? '' : 'objects',
        subBuilder: MediaObject.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaList clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaList copyWith(void Function(MediaList) updates) =>
      super.copyWith((message) => updates(message as MediaList)) as MediaList;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MediaList() / MediaList.new instead')
  static MediaList create() => MediaList._();
  static $pb.GeneratedMessage $_createMessage() => MediaList._();
  @$core.override
  MediaList createEmptyInstance() => MediaList._();
  @$core.pragma('dart2js:noInline')
  static MediaList getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MediaList>(MediaList.$_createMessage);
  static MediaList? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<MediaObject> get objects => $_getList(0);
}

/// A media file, encrypted by the client in chunks of at most 1 MiB. Its ID is
/// a keyed hash of its contents that only the account's devices can compute.
class MediaObject extends $pb.GeneratedMessage {
  factory MediaObject({
    $core.String? id,
    $core.int? chunks,
    $fixnum.Int64? bytes,
    $core.bool? committed,
    $core.Iterable<$core.int>? staged,
  }) {
    final result = MediaObject._();
    if (id != null) result.id = id;
    if (chunks != null) result.chunks = chunks;
    if (bytes != null) result.bytes = bytes;
    if (committed != null) result.committed = committed;
    if (staged != null) result.staged.addAll(staged);
    return result;
  }

  MediaObject._();

  factory MediaObject.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaObject()..mergeFromBuffer(data, registry);
  factory MediaObject.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaObject()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MediaObject',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: MediaObject.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aI(2, _omitFieldNames ? '' : 'chunks', fieldType: $pb.PbFieldType.OU3)
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'bytes', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(4, _omitFieldNames ? '' : 'committed')
    ..p<$core.int>(5, _omitFieldNames ? '' : 'staged', $pb.PbFieldType.KU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaObject clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaObject copyWith(void Function(MediaObject) updates) =>
      super.copyWith((message) => updates(message as MediaObject))
          as MediaObject;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MediaObject() / MediaObject.new instead')
  static MediaObject create() => MediaObject._();
  static $pb.GeneratedMessage $_createMessage() => MediaObject._();
  @$core.override
  MediaObject createEmptyInstance() => MediaObject._();
  @$core.pragma('dart2js:noInline')
  static MediaObject getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MediaObject>(
          MediaObject.$_createMessage);
  static MediaObject? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get chunks => $_getIZ(1);
  @$pb.TagNumber(2)
  set chunks($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasChunks() => $_has(1);
  @$pb.TagNumber(2)
  void clearChunks() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get bytes => $_getI64(2);
  @$pb.TagNumber(3)
  set bytes($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBytes() => $_has(2);
  @$pb.TagNumber(3)
  void clearBytes() => $_clearField(3);

  /// False while it is being uploaded.
  @$pb.TagNumber(4)
  $core.bool get committed => $_getBF(3);
  @$pb.TagNumber(4)
  set committed($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCommitted() => $_has(3);
  @$pb.TagNumber(4)
  void clearCommitted() => $_clearField(4);

  /// The chunks stored so far, for resuming an upload (GET …/media/{object}).
  @$pb.TagNumber(5)
  $pb.PbList<$core.int> get staged => $_getList(4);
}

/// POST /v1/collections/{id}/media/{object}: the upload is complete.
class MediaCommit extends $pb.GeneratedMessage {
  factory MediaCommit({
    $core.int? chunks,
  }) {
    final result = MediaCommit._();
    if (chunks != null) result.chunks = chunks;
    return result;
  }

  MediaCommit._();

  factory MediaCommit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaCommit()..mergeFromBuffer(data, registry);
  factory MediaCommit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaCommit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MediaCommit',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'memuki.sync.v1'),
      createEmptyInstance: MediaCommit.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'chunks', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaCommit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaCommit copyWith(void Function(MediaCommit) updates) =>
      super.copyWith((message) => updates(message as MediaCommit))
          as MediaCommit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MediaCommit() / MediaCommit.new instead')
  static MediaCommit create() => MediaCommit._();
  static $pb.GeneratedMessage $_createMessage() => MediaCommit._();
  @$core.override
  MediaCommit createEmptyInstance() => MediaCommit._();
  @$core.pragma('dart2js:noInline')
  static MediaCommit getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MediaCommit>(
          MediaCommit.$_createMessage);
  static MediaCommit? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get chunks => $_getIZ(0);
  @$pb.TagNumber(1)
  set chunks($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasChunks() => $_has(0);
  @$pb.TagNumber(1)
  void clearChunks() => $_clearField(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
