import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:protobuf/protobuf.dart';

import 'proto/memuki/sync/v1/accounts.pb.dart';
import 'proto/memuki/sync/v1/batches.pb.dart';
import 'proto/memuki/sync/v1/info.pb.dart';
import 'proto/memuki/sync/v1/keys.pb.dart';

/// A request to the sync server that did not succeed. [status] is the HTTP
/// status, or null when the server could not be reached.
class SyncApiException implements Exception {
  const SyncApiException(this.status, this.message);

  final int? status;
  final String message;

  /// Whether the server no longer accepts the device's tokens.
  bool get signedOut => status == 401;

  /// Whether the device must confirm it's the account's owner first.
  bool get needsConfirm => status == 403;

  /// Whether the server could not find what the request names.
  bool get notFound => status == 404;

  /// Whether the server refused because of the account's state: the sign-in
  /// is used by another account, or it is the account's only method.
  bool get conflict => status == 409;

  /// Whether a snapshot replaced the batches asked for.
  bool get gone => status == 410;

  @override
  String toString() => 'SyncApiException($status): $message';
}

/// The server doesn't speak this app's sync protocol version (426). When
/// [serverOlder], the server needs updating; otherwise the app does.
class SyncProtocolMismatch extends SyncApiException {
  const SyncProtocolMismatch({required this.serverOlder})
    : super(426, 'sync protocol not supported');

  final bool serverOlder;
}

/// The sync server's HTTP API at [server].
class SyncApi {
  SyncApi(this.server, {http.Client? client})
    : _client = client ?? http.Client();

  /// The sync protocol version this app speaks, sent with every request.
  static const protocolVersion = 1;

  final Uri server;
  final http.Client _client;

  /// The server's time minus the device's, from the `Date` header of the
  /// last response that had one.
  Duration? clockOffset;

  Future<AuthMethods> methods() =>
      _call('GET', '/v1/auth/methods', null, AuthMethods.fromBuffer);

  Future<String> oidcNonce() async => (await _call(
    'POST',
    '/v1/auth/oidc/nonce',
    null,
    OidcNonce.fromBuffer,
  )).nonce;

  Future<Session> oidcSignIn(String provider, String idToken) => _call(
    'POST',
    '/v1/auth/oidc',
    OidcSignInRequest(provider: provider, idToken: idToken),
    Session.fromBuffer,
  );

  Future<Session> codeSignIn(String code, String verifier) => _call(
    'POST',
    '/v1/auth/code',
    CodeSignInRequest(code: code, codeVerifier: verifier),
    Session.fromBuffer,
  );

  /// Begins a passkey ceremony in [mode] for the system passkey API; its
  /// code will be for [challenge].
  Future<PasskeyBegin> passkeyBegin(
    String mode,
    String challenge, {
    String? ticket,
  }) => _call(
    'POST',
    '/v1/auth/passkey/begin',
    PasskeyBeginRequest(mode: mode, codeChallenge: challenge, ticket: ticket),
    PasskeyBegin.fromBuffer,
  );

  /// Finishes [ceremony] with the passkey's [credential] (WebAuthn JSON) and
  /// returns the code for [codeSignIn].
  Future<String> passkeyFinish(
    String ceremony,
    String credential,
  ) async => (await _call(
    'POST',
    '/v1/auth/passkey/finish?ceremony=${Uri.encodeQueryComponent(ceremony)}',
    null,
    PasskeyCode.fromBuffer,
    raw: utf8.encode(credential),
  )).code;

  Future<Session> refresh(String refreshToken) => _call(
    'POST',
    '/v1/auth/refresh',
    RefreshRequest(refreshToken: refreshToken),
    Session.fromBuffer,
  );

  Future<void> signOut(String accessToken) =>
      _call('POST', '/v1/auth/signout', null, (_) {}, accessToken: accessToken);

  Future<AccountInfo> account(String access) => _call(
    'GET',
    '/v1/account',
    null,
    AccountInfo.fromBuffer,
    accessToken: access,
  );

  /// Confirms this device is the account's owner with a fresh sign-in.
  Future<AccountInfo> confirm(String access, ProviderProof proof) => _call(
    'POST',
    '/v1/account/confirm',
    proof,
    AccountInfo.fromBuffer,
    accessToken: access,
  );

  /// Adds the sign-in in [proof] to the account's methods.
  Future<AccountInfo> link(String access, ProviderProof proof) => _call(
    'POST',
    '/v1/account/methods',
    proof,
    AccountInfo.fromBuffer,
    accessToken: access,
  );

  Future<AccountInfo> unlink(String access, String method) => _call(
    'DELETE',
    '/v1/account/methods/${Uri.encodeComponent(method)}',
    null,
    AccountInfo.fromBuffer,
    accessToken: access,
  );

  Future<void> deleteAccount(String access) =>
      _call('DELETE', '/v1/account', null, (_) {}, accessToken: access);

  Future<DeviceList> devices(String access) => _call(
    'GET',
    '/v1/devices',
    null,
    DeviceList.fromBuffer,
    accessToken: access,
  );

  Future<void> removeDevice(String access, String device) => _call(
    'DELETE',
    '/v1/devices/${Uri.encodeComponent(device)}',
    null,
    (_) {},
    accessToken: access,
  );

  /// The account's key slots; none until a device sets encryption up.
  Future<KeySlotList> keySlots(String access) => _call(
    'GET',
    '/v1/keys',
    null,
    KeySlotList.fromBuffer,
    accessToken: access,
  );

  /// Sets the account's encryption up with its recovery slot. Answers 409
  /// when another device was first.
  Future<KeySlotList> setUpKeys(String access, List<int> recoverySlot) => _call(
    'POST',
    '/v1/keys',
    KeySlot(kind: 'recovery', wrapped: recoverySlot),
    KeySlotList.fromBuffer,
    accessToken: access,
  );

  /// Replaces the recovery slot; needs a recent confirmation.
  Future<KeySlotList> replaceRecovery(String access, List<int> slot) => _call(
    'PUT',
    '/v1/keys/recovery',
    KeySlot(kind: 'recovery', wrapped: slot),
    KeySlotList.fromBuffer,
    accessToken: access,
  );

  /// Sets the slot of the account's passkey [passkey].
  Future<KeySlotList> setPasskeySlot(
    String access,
    List<int> passkey,
    List<int> wrapped,
  ) => _call(
    'PUT',
    '/v1/keys/passkey',
    KeySlot(kind: 'passkey', passkeyId: passkey, wrapped: wrapped),
    KeySlotList.fromBuffer,
    accessToken: access,
  );

  /// Holds the data key, sealed with an enrollment code, for five minutes.
  Future<void> startEnrollment(String access, List<int> sealed) => _call(
    'PUT',
    '/v1/enrollment',
    Enrollment(sealed: sealed),
    (_) {},
    accessToken: access,
  );

  /// The enrollment in progress; 404 when there is none.
  Future<List<int>> enrollment(String access) async => (await _call(
    'GET',
    '/v1/enrollment',
    null,
    Enrollment.fromBuffer,
    accessToken: access,
  )).sealed;

  Future<void> endEnrollment(String access) =>
      _call('DELETE', '/v1/enrollment', null, (_) {}, accessToken: access);

  /// Sets [collection]'s wrapped key unless it has one, and answers the one
  /// it has.
  Future<List<int>> setCollectionKey(
    String access,
    String collection,
    List<int> wrapped,
  ) async => (await _call(
    'PUT',
    '/v1/collections/${Uri.encodeComponent(collection)}/key',
    CollectionKey(wrappedKey: wrapped),
    CollectionKey.fromBuffer,
    accessToken: access,
  )).wrappedKey;

  /// The account's synced collections.
  Future<CollectionList> collections(String access) => _call(
    'GET',
    '/v1/collections',
    null,
    CollectionList.fromBuffer,
    accessToken: access,
  );

  /// Pushes a batch to [collection] and answers its sequence number. Pushing
  /// the same [batchId] again stores nothing.
  Future<int> push(
    String access,
    String collection,
    String batchId,
    List<int> data,
  ) async => (await _call(
    'POST',
    '/v1/collections/${Uri.encodeComponent(collection)}/batches',
    PushRequest(batchId: batchId, data: data),
    PushResponse.fromBuffer,
    accessToken: access,
  )).seq.toInt();

  /// The batches of [collection] after [after], oldest first. Answers 404 for
  /// a collection nobody pushed to yet.
  Future<BatchPage> pull(String access, String collection, int after) => _call(
    'GET',
    '/v1/collections/${Uri.encodeComponent(collection)}/batches?after=$after',
    null,
    BatchPage.fromBuffer,
    accessToken: access,
  );

  /// [collection]'s current snapshot; 404 without one.
  Future<Snapshot> snapshot(String access, String collection) => _call(
    'GET',
    '/v1/collections/${Uri.encodeComponent(collection)}/snapshot',
    null,
    Snapshot.fromBuffer,
    accessToken: access,
  );

  /// Chunk [index] of snapshot [upload]; 404 once a newer one replaced it.
  Future<List<int>> snapshotChunk(
    String access,
    String collection,
    String upload,
    int index,
  ) => _call(
    'GET',
    '/v1/collections/${Uri.encodeComponent(collection)}/snapshot/$upload/$index',
    null,
    (bytes) => bytes,
    accessToken: access,
  );

  /// Uploads chunk [index] of snapshot [upload].
  Future<void> putSnapshotChunk(
    String access,
    String collection,
    String upload,
    int index,
    List<int> data,
  ) => _call(
    'PUT',
    '/v1/collections/${Uri.encodeComponent(collection)}/snapshot/$upload/$index',
    null,
    (_) {},
    accessToken: access,
    raw: data,
  );

  /// Makes snapshot [upload] [collection]'s snapshot at batch [seq]; 409 when
  /// a chunk is missing or a newer snapshot exists.
  Future<void> commitSnapshot(
    String access,
    String collection,
    String upload,
    int seq,
    int chunks,
  ) => _call(
    'POST',
    '/v1/collections/${Uri.encodeComponent(collection)}/snapshot',
    SnapshotCommit(uploadId: upload, seq: Int64(seq), chunks: chunks),
    (_) {},
    accessToken: access,
  );

  /// Deletes [collection] from the server: its batches, snapshot, and media.
  Future<void> deleteCollection(String access, String collection) => _call(
    'DELETE',
    '/v1/collections/${Uri.encodeComponent(collection)}',
    null,
    (_) {},
    accessToken: access,
  );

  String _media(String collection, [String? object, int? index]) => [
    '/v1/collections/${Uri.encodeComponent(collection)}/media',
    ?object,
    if (index != null) '$index',
  ].join('/');

  /// [collection]'s uploaded media files.
  Future<MediaList> mediaList(String access, String collection) => _call(
    'GET',
    _media(collection),
    null,
    MediaList.fromBuffer,
    accessToken: access,
  );

  /// Media file [object], committed or being uploaded, with the chunks
  /// stored so far; 404 if there is none.
  Future<MediaObject> media(String access, String collection, String object) =>
      _call(
        'GET',
        _media(collection, object),
        null,
        MediaObject.fromBuffer,
        accessToken: access,
      );

  Future<void> putMediaChunk(
    String access,
    String collection,
    String object,
    int index,
    List<int> data,
  ) => _call(
    'PUT',
    _media(collection, object, index),
    null,
    (_) {},
    accessToken: access,
    raw: data,
  );

  /// Completes the upload of [object]; 409 when a chunk is missing.
  Future<void> commitMedia(
    String access,
    String collection,
    String object,
    int chunks,
  ) => _call(
    'POST',
    _media(collection, object),
    MediaCommit(chunks: chunks),
    (_) {},
    accessToken: access,
  );

  Future<List<int>> mediaChunk(
    String access,
    String collection,
    String object,
    int index,
  ) => _call(
    'GET',
    _media(collection, object, index),
    null,
    (bytes) => bytes,
    accessToken: access,
  );

  Future<void> deleteMedia(String access, String collection, String object) =>
      _call(
        'DELETE',
        _media(collection, object),
        null,
        (_) {},
        accessToken: access,
      );

  /// Names this device, with its name encrypted.
  Future<void> nameDevice(String access, List<int> name) => _call(
    'PUT',
    '/v1/devices/current/name',
    DeviceName(name: name),
    (_) {},
    accessToken: access,
  );

  /// A single-use ticket for using a passkey of this device's account in the
  /// browser, in [mode] "confirm" or "add".
  Future<String> passkeyTicket(String access, String mode) async =>
      (await _call(
        'POST',
        '/v1/account/passkey-ticket',
        PasskeyTicketRequest(mode: mode),
        PasskeyTicket.fromBuffer,
        accessToken: access,
      )).ticket;

  /// The server's passkey page for an app waiting at [redirect], in [mode]
  /// "signin", "create", "confirm", or "add" (the last two with a [ticket]).
  Uri passkeyPage(
    String mode,
    Uri redirect,
    String state,
    String challenge, {
    String? ticket,
    String? prfKey,
  }) => server
      .resolve('/account/app/passkey')
      .replace(
        queryParameters: {
          'mode': mode,
          'redirect_uri': '$redirect',
          'state': state,
          'code_challenge': challenge,
          'ticket': ?ticket,
          'prf_key': ?prfKey,
        },
      );

  /// Where the browser starts a sign-in with [provider] for an app waiting
  /// at [redirect].
  Uri browserSignIn(
    String provider,
    Uri redirect,
    String state,
    String challenge,
  ) => server
      .resolve('/account/app/$provider')
      .replace(
        queryParameters: {
          'redirect_uri': '$redirect',
          'state': state,
          'code_challenge': challenge,
        },
      );

  Future<T> _call<T>(
    String method,
    String path,
    GeneratedMessage? body,
    T Function(List<int>) parse, {
    String? accessToken,
    List<int>? raw,
  }) async {
    final request = http.Request(method, server.resolve(path))
      ..headers['Memuki-Protocol'] = '$protocolVersion';
    if (body != null) {
      request.headers['Content-Type'] = 'application/x-protobuf';
      request.bodyBytes = body.writeToBuffer();
    } else if (raw != null) {
      request.headers['Content-Type'] = 'application/octet-stream';
      request.bodyBytes = raw;
    }
    if (accessToken != null) {
      request.headers['Authorization'] = 'Bearer $accessToken';
    }
    final http.Response response;
    final sent = DateTime.now();
    try {
      response = await http.Response.fromStream(await _client.send(request));
    } on Exception catch (e) {
      throw SyncApiException(null, '$e');
    }
    _measureClock(response, sent);
    if (response.statusCode == 426) {
      List<int> versions;
      try {
        versions = ServerInfo.fromBuffer(response.bodyBytes).protocolVersions;
      } on Exception {
        versions = const [];
      }
      throw SyncProtocolMismatch(
        serverOlder:
            versions.isNotEmpty && versions.every((v) => v < protocolVersion),
      );
    }
    if (response.statusCode >= 300) {
      throw SyncApiException(response.statusCode, response.body.trim());
    }
    return parse(response.bodyBytes);
  }

  /// The header has whole seconds, so the server's time is half a second
  /// past it on average; the device's is halfway through the request.
  void _measureClock(http.BaseResponse response, DateTime sent) {
    final date = response.headers['date'];
    if (date == null) return;
    try {
      final server = parseHttpDate(date).add(const Duration(milliseconds: 500));
      final received = DateTime.now();
      clockOffset = server.difference(
        sent.add(
          Duration(microseconds: received.difference(sent).inMicroseconds ~/ 2),
        ),
      );
    } on FormatException {
      // Some proxies rewrite the header; sync works without it.
    }
  }
}
