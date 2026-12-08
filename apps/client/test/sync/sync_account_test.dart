import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/providers.dart';
import 'package:memuki/sync/oauth.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/accounts.pb.dart';
import 'package:memuki/sync/sync_account.dart';
import 'package:memuki/sync/sync_api.dart';
import 'package:protobuf/protobuf.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

final server = Uri.parse('https://sync.test');
const idp = 'https://idp.test';

final dex = AuthProvider(
  id: 'dex',
  name: 'Dex',
  issuer: idp,
  clientId: 'desktop',
  native: true,
);
final apple = AuthProvider(id: 'apple', name: 'Apple');

String _challenge(String verifier) => base64Url
    .encode(sha256.convert(ascii.encode(verifier)).bytes)
    .replaceAll('=', '');

/// A sync server and an OpenID provider, answering the app's requests.
class FakeServer {
  final requests = <String>[];
  final opened = <Uri>[];

  /// What the next browser page sends back to the app: a code, or an error.
  String? browserError;
  int? status;
  var refreshes = 0;
  var sessions = 0;
  var expired = false;

  /// The PKCE challenge of the last page the browser opened.
  String? challenge;

  Session session() => Session(
    accessToken: 'access-${++sessions}',
    accessExpiresAt: Timestamp.fromDateTime(
      DateTime.now().add(Duration(minutes: expired ? 0 : 5)),
    ),
    refreshToken: 'refresh-$sessions',
    accountId: 'account',
    deviceId: 'device',
  );

  AccountInfo info() => AccountInfo(
    methods: [SignInMethod(id: 'identity:x', name: 'Dex')],
  );

  Future<http.Response> handle(http.Request request) async {
    final path = '${request.method} ${Uri.decodeComponent(request.url.path)}';
    requests.add(path);
    http.Response proto(GeneratedMessage m) =>
        http.Response.bytes(m.writeToBuffer(), 200);
    if (request.url.origin == idp) {
      return switch (path) {
        'GET /.well-known/openid-configuration' => http.Response(
          jsonEncode({
            'authorization_endpoint': '$idp/authorize',
            'token_endpoint': '$idp/token',
          }),
          200,
        ),
        'POST /token'
            when _challenge(request.bodyFields['code_verifier']!) ==
                challenge =>
          http.Response(jsonEncode({'id_token': 'id-token'}), 200),
        _ => http.Response('bad token request', 400),
      };
    }
    if (status case final s?) return http.Response('refused', s);
    return switch (path) {
      'GET /v1/auth/methods' => proto(
        AuthMethods(providers: [dex, apple], passkeys: true),
      ),
      'POST /v1/auth/oidc/nonce' => proto(OidcNonce(nonce: 'nonce')),
      'POST /v1/auth/oidc' => proto(session()),
      'POST /v1/auth/code' => switch (CodeSignInRequest.fromBuffer(
        request.bodyBytes,
      )) {
        final r when _challenge(r.codeVerifier) == challenge => proto(
          session(),
        ),
        _ => http.Response('code or verifier does not match', 401),
      },
      'POST /v1/auth/refresh' => () {
        refreshes++;
        return proto(session());
      }(),
      'POST /v1/account/passkey-ticket' => proto(PasskeyTicket(ticket: 't')),
      'GET /v1/account' ||
      'POST /v1/account/confirm' ||
      'POST /v1/account/methods' ||
      'DELETE /v1/account/methods/identity:x' => proto(info()),
      'GET /v1/devices' => proto(DeviceList(devices: [Device(id: 'device')])),
      'DELETE /v1/devices/other' ||
      'DELETE /v1/account' ||
      'POST /v1/auth/signout' => http.Response('', 204),
      _ => http.Response('not found', 404),
    };
  }

  /// The browser: it sends a code (or [browserError]) to the app's loopback
  /// address, as the provider or the server's page would.
  Future<void> open(Uri uri) async {
    opened.add(uri);
    final q = uri.queryParameters;
    challenge = q['code_challenge'];
    final back = Uri.parse(q['redirect_uri']!).replace(
      queryParameters: {
        'state': q['state'],
        if (browserError case final e?) 'error': e else 'code': 'code',
      },
    );
    // Not awaited: the app answers once open has returned.
    unawaited(
      HttpClient()
          .getUrl(back)
          .then((r) => r.close())
          .then((r) => r.drain<void>()),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer fake;
  late MemoryDevicePreferences prefs;
  late ProviderContainer container;

  SyncAccountNotifier sync() => container.read(syncAccountProvider.notifier);
  SyncAccount? account() => container.read(syncAccountProvider);

  ProviderContainer newContainer() => ProviderContainer(
    overrides: [
      devicePreferencesProvider.overrideWithValue(prefs),
      syncHttpClientProvider.overrideWithValue(MockClient(fake.handle)),
      openBrowserProvider.overrideWithValue(fake.open),
    ],
  );

  setUp(() {
    // The binding fakes HttpClient; the browser needs the app's real
    // loopback server.
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    fake = FakeServer();
    prefs = MemoryDevicePreferences();
    container = newContainer();
    addTearDown(() => container.dispose());
  });

  Future<String?> refreshToken() =>
      container.read(secureStorageProvider).read(key: 'sync.refreshToken');

  test('signs in with a provider the app uses itself', () async {
    await sync().signIn(server, dex);

    expect(fake.opened.single.toString(), startsWith('$idp/authorize?'));
    expect(fake.opened.single.queryParameters['nonce'], 'nonce');
    expect(fake.requests, contains('POST /v1/auth/oidc'));
    expect(account()!.method, 'Dex');
    expect(account()!.server, server);
    expect(await refreshToken(), 'refresh-1');

    // Kept on the device for the next start.
    final restarted = newContainer();
    addTearDown(restarted.dispose);
    expect(restarted.read(syncAccountProvider)!.accountId, 'account');
    expect(restarted.read(syncAccountProvider.notifier).server, server);
  });

  test('signs in through the server page for other providers', () async {
    await sync().signIn(server, apple);

    expect(
      fake.opened.single.toString(),
      startsWith('$server/account/app/apple?'),
    );
    expect(fake.requests, contains('POST /v1/auth/code'));
    expect(account()!.method, 'Apple');
  });

  test('a cancelled sign-in signs nothing in', () async {
    fake.browserError = 'access_denied';
    await expectLater(
      sync().signIn(server, apple),
      throwsA(isA<SignInCancelled>()),
    );
    await expectLater(
      sync().signIn(server, dex),
      throwsA(isA<SignInCancelled>()),
    );
    expect(account(), isNull);
  });

  test('passkeys sign in and create accounts on the server page', () async {
    await sync().signInWithPasskey(server, create: true);
    expect(fake.opened.last.path, '/account/app/passkey');
    expect(fake.opened.last.queryParameters['mode'], 'create');
    expect(account()!.method, passkeyMethod);

    await sync().signInWithPasskey(server, create: false);
    expect(fake.opened.last.queryParameters['mode'], 'signin');
  });

  test('refreshes an expired access token once for parallel calls', () async {
    fake.expired = true;
    await sync().signIn(server, dex);
    fake.expired = false;

    await (sync().account(), sync().devices()).wait;
    expect(fake.refreshes, 1);
    expect(await refreshToken(), 'refresh-2');
  });

  test('forgets the account when the server no longer knows it', () async {
    await sync().signIn(server, dex);
    fake.status = 401;
    await expectLater(
      sync().account(),
      throwsA(isA<SyncApiException>().having((e) => e.signedOut, '401', true)),
    );
    expect(account(), isNull);
    expect(await refreshToken(), isNull);
  });

  test('forgets the account when there is no refresh token', () async {
    fake.expired = true;
    await sync().signIn(server, dex);
    await container.read(secureStorageProvider).deleteAll();
    await expectLater(sync().account(), throwsA(isA<SyncApiException>()));
    expect(account(), isNull);
  });

  test('manages the account', () async {
    await sync().signIn(server, dex);

    expect((await sync().account()).methods.single.name, 'Dex');
    expect((await sync().devices()).devices.single.id, 'device');
    await sync().removeDevice('other');
    await sync().confirm(dex);
    await sync().link(apple);
    await sync().unlink('identity:x');

    await sync().confirmWithPasskey();
    expect(fake.opened.last.queryParameters, containsPair('mode', 'confirm'));
    expect(fake.opened.last.queryParameters, containsPair('ticket', 't'));
    await sync().addPasskey();
    expect(fake.opened.last.queryParameters, containsPair('mode', 'add'));

    await sync().deleteAccount();
    expect(fake.requests, contains('DELETE /v1/account'));
    expect(account(), isNull);
  });

  test('signs out even when the server cannot be reached', () async {
    await sync().signOut();
    expect(fake.requests, isEmpty);

    await sync().signIn(server, dex);
    fake.status = 500;
    await sync().signOut();
    expect(account(), isNull);
    expect(await refreshToken(), isNull);
  });

  test('a failed request says why', () async {
    final api = SyncApi(
      server,
      client: MockClient((_) => throw const SocketException('offline')),
    );
    await expectLater(
      api.methods(),
      throwsA(isA<SyncApiException>().having((e) => e.status, 'status', null)),
    );
    const e = SyncApiException(409, 'used by another account');
    expect([e.conflict, e.needsConfirm, e.signedOut], [true, false, false]);
    expect('$e', contains('409'));
    expect(
      await sync().methods(server),
      isA<AuthMethods>().having((m) => m.passkeys, 'passkeys', true),
    );
  });

  test('the server defaults to memuki.app', () {
    expect(sync().server, defaultSyncServer);
    expect(account(), isNull);
  });
}
