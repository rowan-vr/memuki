import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as c;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/providers.dart';
import 'package:memuki/storage/sync/sync_store.dart';
import 'package:memuki/sync/oauth.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/accounts.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/info.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/keys.pb.dart';
import 'package:memuki/sync/sync_account.dart';
import 'package:memuki/sync/sync_api.dart';
import 'package:memuki/sync/sync_engine.dart';
import 'package:memuki/sync/sync_keys.dart';
import 'package:protobuf/protobuf.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../helpers/test_database.dart';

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

  /// The account's key slots, collection keys, and this device's name, as
  /// the server stores them.
  var slots = KeySlotList();
  final collectionKeys = <String, List<int>>{};
  List<int> deviceName = const [];

  /// The enrollment in progress.
  List<int>? enrollment;

  /// Another device sets the account up between this one's GET and POST.
  var setUpElsewhere = false;

  /// The PRF output the passkey page sends back, sealed, when asked; null
  /// for a browser or passkey without PRF.
  List<int>? prfOutput;
  final passkeyId = utf8.encode('passkey-1');

  /// The browser never comes back, as when its window is closed.
  var silent = false;

  /// The server offers passkeys through the system API, bound to [rpId].
  var nativePasskeys = false;
  var rpId = 'memuki.app';

  /// The mode of the last native passkey ceremony, and the credential its
  /// finish got.
  String? passkeyMode;
  Map<String, dynamic>? passkeyCredential;

  /// The server refuses the next passkey.
  var refusePasskey = false;

  /// The account the next sign-in gets.
  var accountId = 'account';

  Session session() => Session(
    accessToken: 'access-${++sessions}',
    accessExpiresAt: Timestamp.fromDateTime(
      DateTime.now().add(Duration(minutes: expired ? 0 : 5)),
    ),
    refreshToken: 'refresh-$sessions',
    accountId: accountId,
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
        AuthMethods(
          providers: [dex, apple],
          passkeys: true,
          nativePasskeys: nativePasskeys,
          passkeyRpId: rpId,
        ),
      ),
      'POST /v1/auth/passkey/begin' => () {
        final r = PasskeyBeginRequest.fromBuffer(request.bodyBytes);
        challenge = r.codeChallenge;
        passkeyMode = r.mode;
        return proto(
          PasskeyBegin(
            ceremony: 'ceremony',
            optionsJson: jsonEncode({
              'publicKey': {'challenge': 'c', 'rpId': rpId},
            }),
          ),
        );
      }(),
      'POST /v1/auth/passkey/finish' when refusePasskey => http.Response(
        jsonEncode({'error': 'That passkey is not registered.'}),
        400,
      ),
      'POST /v1/auth/passkey/finish' => () {
        passkeyCredential = jsonDecode(request.body) as Map<String, dynamic>;
        return proto(PasskeyCode(code: 'code'));
      }(),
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
      'GET /v1/devices' => proto(
        DeviceList(
          devices: [Device(id: 'device', name: deviceName)],
        ),
      ),
      'GET /v1/keys' => proto(setUpElsewhere ? KeySlotList() : slots),
      'POST /v1/keys' when setUpElsewhere || slots.slots.isNotEmpty =>
        http.Response('encryption already set up', 409),
      'POST /v1/keys' => () {
        slots.slots.add(KeySlot.fromBuffer(request.bodyBytes));
        return proto(slots);
      }(),
      'PUT /v1/keys/recovery' => () {
        slots.slots.removeWhere((k) => k.kind == 'recovery');
        slots.slots.add(KeySlot.fromBuffer(request.bodyBytes));
        return proto(slots);
      }(),
      'PUT /v1/keys/passkey' => () {
        final slot = KeySlot.fromBuffer(request.bodyBytes);
        slots.slots.removeWhere((k) => listEquals(k.passkeyId, slot.passkeyId));
        slots.slots.add(slot);
        return proto(slots);
      }(),
      'PUT /v1/collections/c/key' => proto(
        CollectionKey(
          wrappedKey: collectionKeys.putIfAbsent(
            'c',
            () => CollectionKey.fromBuffer(request.bodyBytes).wrappedKey,
          ),
        ),
      ),
      'PUT /v1/enrollment' => () {
        enrollment = Enrollment.fromBuffer(request.bodyBytes).sealed;
        return http.Response('', 204);
      }(),
      'GET /v1/enrollment' => switch (enrollment) {
        final e? => proto(Enrollment(sealed: e)),
        null => http.Response('no enrollment in progress', 404),
      },
      'DELETE /v1/enrollment' => () {
        enrollment = null;
        return http.Response('', 204);
      }(),
      'PUT /v1/devices/current/name' => () {
        deviceName = DeviceName.fromBuffer(request.bodyBytes).name;
        return http.Response('', 204);
      }(),
      'DELETE /v1/devices/other' ||
      'DELETE /v1/account' ||
      'POST /v1/auth/signout' => http.Response('', 204),
      _ => http.Response('not found', 404),
    };
  }

  /// The system sign-in sheet on Android and iOS: it opens [url] and
  /// answers with where the page sends the browser back, the app's scheme.
  String appSheet(Uri url) {
    opened.add(url);
    final q = url.queryParameters;
    challenge = q['code_challenge'];
    return Uri.parse(q['redirect_uri']!)
        .replace(
          queryParameters: {
            'state': ?appSheetState ?? q['state'],
            if (browserError case final e?) 'error': e else 'code': 'code',
          },
        )
        .toString();
  }

  /// The state the sheet sends back instead of the app's, when set.
  String? appSheetState;

  /// The browser: it sends a code (or [browserError]) to the app's loopback
  /// address, as the provider or the server's page would.
  Future<void> open(Uri uri) async {
    opened.add(uri);
    if (silent) return;
    final q = uri.queryParameters;
    challenge = q['code_challenge'];
    final back = Uri.parse(q['redirect_uri']!).replace(
      queryParameters: {
        'state': q['state'],
        if (browserError case final e?) 'error': e else 'code': 'code',
        if ((q['prf_key'], prfOutput) case (final key?, final output?))
          ...await _sealPrf(key, passkeyId, output)
        else if (q['prf_key'] != null)
          'prf_error': 'not supported',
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

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');

/// What the server's passkey page does with a PRF output (handOffPrf in
/// passkey.js): seals it to the app's X25519 key.
Future<Map<String, String>> _sealPrf(
  String prfKey,
  List<int> passkey,
  List<int> output,
) async {
  final eph = await c.X25519().newKeyPair();
  final shared = await c.X25519().sharedSecretKey(
    keyPair: eph,
    remotePublicKey: c.SimplePublicKey(
      base64Url.decode(prfKey.padRight((prfKey.length + 3) ~/ 4 * 4, '=')),
      type: c.KeyPairType.x25519,
    ),
  );
  final key = await c.Hkdf(hmac: c.Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: shared,
    nonce: Uint8List(32),
    info: utf8.encode('memuki prf handoff'),
  );
  final box = await c.AesGcm.with256bits().encrypt(
    output,
    secretKey: key,
    aad: passkey,
  );
  return {
    'prf': _b64(box.concatenation()),
    'prf_pub': _b64((await eph.extractPublicKey()).bytes),
    'prf_cred': _b64(passkey),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // What the platform says about its passkey API; null answers a ceremony
  // with "unavailable".
  bool? passkeysAvailable;
  late FakeServer fake;
  late MemoryDevicePreferences prefs;
  late MemukiDatabase db;
  late ProviderContainer container;

  SyncAccountNotifier sync() => container.read(syncAccountProvider.notifier);
  SyncAccount? account() => container.read(syncAccountProvider);

  ProviderContainer newContainer() => ProviderContainer(
    overrides: [
      devicePreferencesProvider.overrideWithValue(prefs),
      databaseProvider.overrideWithValue(db),
      syncHttpClientProvider.overrideWithValue(MockClient(fake.handle)),
      openBrowserProvider.overrideWithValue(fake.open),
    ],
  );

  setUp(() {
    // The browser and loopback flow of desktop; flutter_test defaults to
    // Android.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    // The binding fakes HttpClient; the browser needs the app's real
    // loopback server.
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    fake = FakeServer();
    prefs = MemoryDevicePreferences();
    db = openTestDatabase();
    addTearDown(db.close);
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

  test('signing in to another account starts sync over; signing in to the '
      'same one again keeps it', () async {
    final seeded = await Repositories(db).seedCollection();
    final store = SyncStore(db);
    final unsynced = container.read(unsyncedCollectionsProvider.notifier);
    await sync().signIn(server, dex);
    await store.setEpoch(seeded.id, 7);
    await SyncStore(db).clearPushed(await store.outboxRows(seeded.id));
    await unsynced.stop(seeded.id);

    await sync().signOut();
    await sync().signIn(server, dex);
    expect(await store.state(seeded.id), isNotNull);
    expect(container.read(unsyncedCollectionsProvider), {seeded.id});

    await sync().signOut();
    fake.accountId = 'other';
    await sync().signIn(server, dex);
    expect(await store.state(seeded.id), isNull);
    expect(await store.outboxRows(seeded.id), isNotEmpty);
    expect(container.read(unsyncedCollectionsProvider), isEmpty);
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

  test('passkeys sign in on the server page', () async {
    await sync().signInWithPasskey(server);
    expect(fake.opened.last.path, '/account/app/passkey');
    expect(fake.opened.last.queryParameters['mode'], 'signin');
    expect(account()!.method, passkeyMethod);
  });

  /// The app's native side on [platform]: the system sign-in sheet, and
  /// the system sign-ins, which answer with an ID token.
  List<MethodCall> mobile(TargetPlatform platform) {
    const channel = MethodChannel('memuki/auth');
    final calls = <MethodCall>[];
    setUp(() {
      passkeysAvailable = true;
      debugDefaultTargetPlatformOverride = platform;
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            final args = call.arguments as Map<Object?, Object?>? ?? const {};
            if (fake.silent) {
              throw PlatformException(code: 'cancelled', message: 'closed');
            }
            return switch (call.method) {
              'authenticate' => fake.appSheet(
                Uri.parse(args['url']! as String),
              ),
              'google' || 'apple' => '${call.method}-token',
              'passkeyAvailable' => passkeysAvailable ?? true,
              'passkey' when passkeysAvailable == null =>
                throw PlatformException(code: 'unavailable'),
              'passkey' => {
                // As Android answers: the PRF output among the extensions.
                'credential': jsonEncode({
                  'id': _b64(fake.passkeyId),
                  'rawId': _b64(fake.passkeyId),
                  'clientExtensionResults': {
                    'credProps': {'rk': true},
                    if (fake.prfOutput case final o?)
                      'prf': {
                        'results': {'first': _b64(o)},
                      },
                  },
                  'response': <String, dynamic>{},
                }),
              },
              _ => throw MissingPluginException(),
            };
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    return calls;
  }

  group('on Android', () {
    final calls = mobile(TargetPlatform.android);

    test('signs in with the system passkey sheet, asking for the key slot '
        'secret', () async {
      fake
        ..nativePasskeys = true
        ..prfOutput = List.filled(32, 7);
      await sync().signInWithPasskey(server);
      final passkey = calls.singleWhere((c) => c.method == 'passkey');
      final args = passkey.arguments as Map;
      expect(args['create'], isFalse);
      expect(jsonDecode(args['options'] as String), {
        'challenge': 'c',
        'rpId': 'memuki.app',
        'extensions': {
          'prf': {
            'eval': {
              'first': _b64(
                sha256.convert(utf8.encode('memuki key slot')).bytes,
              ),
            },
          },
        },
      });
      expect(fake.passkeyMode, 'signin');
      // The server didn't ask for prf, so it doesn't get it.
      expect(fake.passkeyCredential!['clientExtensionResults'], {
        'credProps': {'rk': true},
      });
      expect(account()!.method, passkeyMethod);
    });

    test('creates an account with a new passkey', () async {
      fake.nativePasskeys = true;
      await sync().signInWithPasskey(server, create: true);
      expect(fake.passkeyMode, 'create');
      final passkey = calls.singleWhere((c) => c.method == 'passkey');
      expect((passkey.arguments as Map)['create'], isTrue);
      expect(account()!.method, passkeyMethod);
    });

    test(
      'a passkey the server refuses signs nothing in, and says why',
      () async {
        fake
          ..nativePasskeys = true
          ..refusePasskey = true;
        await expectLater(
          sync().signInWithPasskey(server),
          throwsA(
            isA<SignInCancelled>().having(
              (e) => e.reason,
              'reason',
              'That passkey is not registered.',
            ),
          ),
        );
        expect(account(), isNull);
      },
    );

    test('uses the browser page without a system passkey API', () async {
      fake.nativePasskeys = true;
      passkeysAvailable = false;
      await sync().signInWithPasskey(server);
      expect(fake.opened.last.path, '/account/app/passkey');
      expect(calls.map((c) => c.method), isNot(contains('passkey')));
    });

    test('a missing passkey API stops the sign-in', () async {
      fake.nativePasskeys = true;
      passkeysAvailable = null;
      await expectLater(
        sync().signInWithPasskey(server),
        throwsA(isA<PasskeyUnavailable>()),
      );
    });

    test('signs in through the system sheet, back to the app scheme', () async {
      await sync().signIn(server, dex);
      expect(
        fake.opened.single.queryParameters['redirect_uri'],
        'net.memuki.memuki://callback',
      );
      expect(fake.requests, contains('POST /v1/auth/oidc'));

      await sync().signIn(server, apple);
      expect(fake.opened.last.path, '/account/app/apple');
      expect(account()!.method, 'Apple');
    });

    test('a closed sheet or a wrong state signs nothing in', () async {
      fake.silent = true;
      await expectLater(
        sync().signIn(server, apple),
        throwsA(isA<SignInCancelled>()),
      );
      fake
        ..silent = false
        ..appSheetState = 'other';
      await expectLater(
        sync().signIn(server, apple),
        throwsA(isA<SignInCancelled>()),
      );
      expect(account(), isNull);
    });

    test('signs in to Google with Credential Manager, once the server has '
        'an Android client', () async {
      final google = AuthProvider(
        id: 'google',
        name: 'Google',
        issuer: idp,
        clientId: 'desktop',
        native: true,
      );
      // Google's desktop client takes no app scheme: the server page.
      await sync().signIn(server, google);
      expect(fake.opened.single.path, '/account/app/google');

      await sync().signIn(server, google..androidClientId = 'web');
      expect(calls.last.method, 'google');
      expect(calls.last.arguments, {'nonce': 'nonce', 'clientId': 'web'});
      expect(fake.requests.last, 'POST /v1/auth/oidc');
      expect(account()!.method, 'Google');
    });

    test('a cancelled system sign-in signs nothing in', () async {
      fake.silent = true;
      await expectLater(
        sync().signIn(
          server,
          AuthProvider(id: 'google', name: 'Google', androidClientId: 'web'),
        ),
        throwsA(isA<SignInCancelled>()),
      );
      expect(account(), isNull);
    });
  });

  group('on iOS', () {
    final calls = mobile(TargetPlatform.iOS);

    test('uses the system passkey sheet only for servers in its '
        'entitlements', () async {
      fake.nativePasskeys = true;
      await sync().signInWithPasskey(server);
      expect(calls.map((c) => c.method), contains('passkey'));

      calls.clear();
      fake.rpId = 'self-hosted.example';
      await sync().signInWithPasskey(server);
      expect(calls.map((c) => c.method), isNot(contains('passkey')));
      expect(fake.opened.last.path, '/account/app/passkey');
    });

    test('signs in with Apple natively', () async {
      await sync().signIn(server, apple.deepCopy()..iosNative = true);
      expect(calls.single.method, 'apple');
      expect(fake.requests.last, 'POST /v1/auth/oidc');
      expect(account()!.method, 'Apple');
    });

    test("signs in to Google with its iOS client and that client's "
        'redirect', () async {
      const client = '123-abc.apps.googleusercontent.com';
      await sync().signIn(
        server,
        AuthProvider(
          id: 'google',
          name: 'Google',
          issuer: idp,
          clientId: 'desktop',
          native: true,
          iosClientId: client,
        ),
      );
      final page = fake.opened.single.queryParameters;
      expect(page['client_id'], client);
      expect(
        page['redirect_uri'],
        'com.googleusercontent.apps.123-abc:/oauthredirect',
      );
      expect(
        (calls.single.arguments as Map)['scheme'],
        'com.googleusercontent.apps.123-abc',
      );
      expect(account()!.method, 'Google');
    });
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

  test('states its protocol version, and says which side is too old', () async {
    Future<Object?> mismatch(List<int> body) async {
      String? sent;
      final api = SyncApi(
        server,
        client: MockClient((req) async {
          sent = req.headers['Memuki-Protocol'];
          return http.Response.bytes(body, 426);
        }),
      );
      try {
        await api.methods();
      } on SyncProtocolMismatch catch (e) {
        expect(sent, '${SyncApi.protocolVersion}');
        expect(e.status, 426);
        return e.serverOlder;
      }
      return null;
    }

    final older = ServerInfo(protocolVersions: [SyncApi.protocolVersion - 1]);
    final newer = ServerInfo(protocolVersions: [SyncApi.protocolVersion + 1]);
    expect(await mismatch(older.writeToBuffer()), isTrue);
    expect(await mismatch(newer.writeToBuffer()), isFalse);
    expect(await mismatch(utf8.encode('upgrade')), isFalse);
  });

  test('the server defaults to memuki.app', () {
    expect(sync().server, defaultSyncServer);
    expect(account(), isNull);
  });

  group('encryption keys', () {
    /// Another device: the same server and account, an empty keychain.
    void newDevice() {
      FlutterSecureStorage.setMockInitialValues({});
      prefs = MemoryDevicePreferences();
      container = newContainer();
      addTearDown(container.dispose);
    }

    Future<String?> stored(String key) =>
        container.read(secureStorageProvider).read(key: key);

    test('the first device sets the account up and names itself', () async {
      await sync().signIn(server, dex);
      expect(await sync().keyState(), SyncKeyState.unlocked);

      expect(fake.slots.slots.single.kind, 'recovery');
      expect(await sync().recoveryWords(), hasLength(24));
      final device = Device(id: 'device', name: fake.deviceName);
      expect(await sync().deviceName(device), Platform.localHostname);
      // Another device's key can't read it.
      expect(
        await sync().deviceName(Device(id: 'other', name: [1, 2])),
        isNull,
      );
      expect(await sync().deviceName(Device(id: 'none')), isNull);
    });

    test('another device unlocks with the recovery key', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      final words = (await sync().recoveryWords())!;
      final collectionKey = await sync().collectionKey('c');
      expect(await sync().collectionKey('c'), collectionKey); // cached

      newDevice();
      await sync().signIn(server, dex);
      expect(await sync().keyState(), SyncKeyState.locked);
      await expectLater(sync().collectionKey('c'), throwsA(isA<StateError>()));
      await expectLater(
        sync().unlock('not the words'),
        throwsA(isA<WrongRecoveryKey>()),
      );
      await expectLater(
        sync().unlock(newRecoveryWords().join(' ')),
        throwsA(isA<WrongRecoveryKey>()),
      );
      await sync().unlock(words.join(' '));
      expect(await sync().keyState(), SyncKeyState.unlocked);
      expect(await sync().recoveryWords(), words);
      expect(await sync().collectionKey('c'), collectionKey);
    });

    test('a device that loses the race to set up unlocks instead', () async {
      fake.setUpElsewhere = true;
      await sync().signIn(server, dex);
      expect(await sync().keyState(), SyncKeyState.locked);
      expect(await stored('sync.dataKey'), isNull);
    });

    test('a replaced recovery key unlocks, the old one no longer', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      final old = (await sync().recoveryWords())!;
      final words = await sync().replaceRecoveryKey();
      expect(words, isNot(old));
      expect(await sync().recoveryWords(), words);

      newDevice();
      await sync().signIn(server, dex);
      await sync().keyState();
      await expectLater(
        sync().unlock(old.join(' ')),
        throwsA(isA<WrongRecoveryKey>()),
      );
      await sync().unlock(words.join(' '));
    });

    test('a passkey slot unlocks a new device on passkey sign-in', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      fake.prfOutput = List.generate(32, (i) => i);
      final slots = await sync().addPasskeySlot();
      expect(slots.slots.map((k) => k.kind), ['recovery', 'passkey']);
      expect(fake.opened.last.queryParameters['prf_key'], isNotNull);

      newDevice();
      await sync().signInWithPasskey(server);
      expect(await sync().keyState(), SyncKeyState.unlocked);
      // Unlocked without the words, which stay on the first device.
      expect(await sync().recoveryWords(), isNull);
      expect(fake.slots.slots, hasLength(2));
    });

    test('a locked device unlocks with a passkey that has a slot', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      fake.prfOutput = List.generate(32, (i) => i);
      await sync().addPasskeySlot();

      newDevice();
      await sync().signIn(server, dex);
      expect(await sync().keyState(), SyncKeyState.locked);
      fake.prfOutput = List.generate(32, (i) => 99); // another passkey's
      await expectLater(
        sync().unlockWithPasskey(),
        throwsA(isA<PasskeyCantUnlock>()),
      );
      fake.prfOutput = null; // a browser without PRF
      await expectLater(
        sync().unlockWithPasskey(),
        throwsA(isA<PasskeyCantUnlock>()),
      );
      fake.prfOutput = List.generate(32, (i) => i);
      await sync().unlockWithPasskey();
      expect(await sync().keyState(), SyncKeyState.unlocked);
    });

    test('signing up with a passkey makes it a recovery method', () async {
      fake.prfOutput = List.generate(32, (i) => i);
      await sync().signInWithPasskey(server);
      expect(await sync().keyState(), SyncKeyState.unlocked);
      expect(fake.slots.slots.map((k) => k.kind), ['recovery', 'passkey']);
    });

    test('adding a passkey with PRF makes it a recovery method', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      fake.prfOutput = List.generate(32, (i) => i);
      await sync().addPasskey();
      expect(fake.slots.slots.map((k) => k.kind), ['recovery', 'passkey']);
    });

    test('a passkey without PRF gets no slot', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      await expectLater(
        sync().addPasskeySlot(),
        throwsA(isA<PasskeyCantUnlock>()),
      );
      await sync().addPasskey();
      expect(fake.slots.slots.single.kind, 'recovery');
    });

    test('signing out forgets the keys', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      expect(await stored('sync.dataKey'), isNotNull);
      await sync().signOut();
      expect(await stored('sync.dataKey'), isNull);
      expect(await stored('sync.recoveryWords'), isNull);
    });

    test('waiting for the browser can be cancelled', () async {
      fake.silent = true;
      final signIn = sync().signIn(server, apple);
      // Once the loopback server is listening.
      await pumpEventQueue();
      while (fake.opened.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      cancelBrowserSignIn();
      await expectLater(signIn, throwsA(isA<SignInCancelled>()));
      expect(account(), isNull);
    });

    test('an unlocked device enrolls another with a code', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      final collectionKey = await sync().collectionKey('c');
      final code = await sync().startEnrollment();
      expect(await sync().enrollmentWaiting(), isTrue);

      newDevice();
      await sync().signIn(server, dex);
      expect(await sync().keyState(), SyncKeyState.locked);
      await expectLater(
        sync().unlockWithCode('nonsense'),
        throwsA(isA<WrongEnrollmentCode>()),
      );
      await expectLater(
        sync().unlockWithCode(newEnrollmentCode()),
        throwsA(isA<WrongEnrollmentCode>()),
      );
      await sync().unlockWithCode(code.toLowerCase());
      expect(await sync().keyState(), SyncKeyState.unlocked);
      expect(await sync().collectionKey('c'), collectionKey);
      // Used up: the first device sees it gone.
      expect(fake.enrollment, isNull);
      expect(await sync().enrollmentWaiting(), isFalse);
      await expectLater(
        sync().unlockWithCode(code),
        throwsA(isA<NoEnrollment>()),
      );
    });

    test('a closed enrollment unlocks nothing', () async {
      await sync().signIn(server, dex);
      await sync().keyState();
      final code = await sync().startEnrollment();
      await sync().endEnrollment();
      newDevice();
      await sync().signIn(server, dex);
      await expectLater(
        sync().unlockWithCode(code),
        throwsA(isA<NoEnrollment>()),
      );
    });
  });
}
