import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'proto/memuki/sync/v1/accounts.pb.dart';

/// How long a browser sign-in may take before the app stops waiting.
const signInTimeout = Duration(minutes: 5);

/// A PKCE verifier and its S256 challenge.
typedef Pkce = ({String verifier, String challenge});

Pkce newPkce() {
  final verifier = _random();
  final digest = sha256.convert(ascii.encode(verifier)).bytes;
  return (verifier: verifier, challenge: _base64Url(digest));
}

String _random() {
  final random = Random.secure();
  return _base64Url([for (var i = 0; i < 32; i++) random.nextInt(256)]);
}

String _base64Url(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// Where the Android and iOS apps receive sign-in results: their own URL
/// scheme (RFC 8252 section 7.1), which the sync server also accepts. With
/// two slashes, as Microsoft Entra requires.
final mobileRedirect = Uri.parse('net.memuki.memuki://callback');

/// Whether sign-in comes back through [mobileRedirect] rather than a
/// loopback address.
bool get usesAppScheme =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Opens [url] in the browser and returns the query it sends back to the
/// app, once its state matches: through the system sign-in sheet on mobile,
/// to a loopback address on desktop, where [open] shows the page.
/// [appRedirect] replaces [mobileRedirect] for a client that has its own.
Future<Map<String, String>> _redirect(
  Uri Function(Uri redirect, String state) url,
  Future<void> Function(Uri) open, {
  Uri? appRedirect,
}) => usesAppScheme
    ? _appScheme(url, appRedirect ?? mobileRedirect)
    : _loopback(url, open);

const _auth = MethodChannel('memuki/auth');

Future<Map<String, String>> _appScheme(
  Uri Function(Uri redirect, String state) url,
  Uri redirect,
) async {
  final state = _random();
  final String? back;
  try {
    back = await _auth.invokeMethod<String>('authenticate', {
      'url': '${url(redirect, state)}',
      'scheme': redirect.scheme,
    });
  } on PlatformException catch (e) {
    throw SignInCancelled(e.message ?? e.code);
  }
  final query = Uri.parse(back ?? '').queryParameters;
  if (query['state'] != state) throw const SignInCancelled('state mismatch');
  return query;
}

Future<Map<String, String>> _loopback(
  Uri Function(Uri redirect, String state) url,
  Future<void> Function(Uri) open,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  _waiting = server;
  try {
    final redirect = Uri.parse('http://127.0.0.1:${server.port}/callback');
    final state = _random();
    await open(url(redirect, state));
    await for (final request in server.timeout(signInTimeout)) {
      final query = request.uri.queryParameters;
      if (request.uri.path != '/callback' || query['state'] != state) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      request.response.headers.contentType = ContentType.html;
      request.response.write(_returnPage(signedIn: query['code'] != null));
      await request.response.close();
      await _raiseWindow();
      return query;
    }
    // Closed by cancelBrowserSignIn.
    throw const SignInCancelled('cancelled');
  } finally {
    if (identical(_waiting, server)) _waiting = null;
    await server.close(force: true);
  }
}

HttpServer? _waiting;

/// Stops waiting for the browser, such as after the user closed its window:
/// the sign-in in progress throws [SignInCancelled].
void cancelBrowserSignIn() => _waiting?.close(force: true);

/// Signs in with [provider] in the browser using the app's own client, and
/// returns the ID token. [nonce] comes from the sync server, which checks it.
/// [clientId] and [appRedirect] replace the desktop client, for a mobile
/// client with its own redirect (Google's iOS client, which has no secret).
Future<String> providerIdToken(
  AuthProvider provider,
  String nonce,
  Future<void> Function(Uri) open, {
  required http.Client client,
  String? clientId,
  Uri? appRedirect,
}) async {
  final id = clientId ?? provider.clientId;
  final secret = clientId == null ? provider.clientSecret : '';
  final config = jsonDecode(
    (await client.get(
      Uri.parse(
        '${provider.issuer.replaceFirst(RegExp(r'/$'), '')}'
        '/.well-known/openid-configuration',
      ),
    )).body,
  ) as Map<String, dynamic>;
  final pkce = newPkce();
  late Uri redirect;
  final query = await _redirect(
    (uri, state) {
      redirect = uri;
      return Uri.parse(config['authorization_endpoint'] as String).replace(
        queryParameters: {
          'client_id': id,
          'response_type': 'code',
          'scope': 'openid',
          'redirect_uri': '$uri',
          'state': state,
          'nonce': nonce,
          'code_challenge': pkce.challenge,
          'code_challenge_method': 'S256',
        },
      );
    },
    open,
    appRedirect: appRedirect,
  );
  final code = query['code'];
  if (code == null) throw SignInCancelled(query['error']);
  final response = await client.post(
    Uri.parse(config['token_endpoint'] as String),
    body: {
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': '$redirect',
      'client_id': id,
      if (secret.isNotEmpty) 'client_secret': secret,
      'code_verifier': pkce.verifier,
    },
  );
  final token = (jsonDecode(response.body) as Map<String, dynamic>)['id_token'];
  if (response.statusCode != 200 || token is! String) {
    throw SignInCancelled('token endpoint: ${response.body}');
  }
  return token;
}

/// Google's redirect for its iOS client [clientId]: the reversed client ID
/// as a scheme.
Uri googleIosRedirect(String clientId) =>
    Uri.parse('${clientId.split('.').reversed.join('.')}:/oauthredirect');

/// Signs in with the system's own sign-in ("google" on Android, "apple" on
/// iOS) and returns the ID token, with [nonce] in it.
Future<String> systemIdToken(
  String method,
  String nonce, {
  String? clientId,
}) async {
  try {
    final token = await _auth.invokeMethod<String>(method, {
      'nonce': nonce,
      'clientId': ?clientId,
    });
    if (token == null) throw const SignInCancelled('no ID token');
    return token;
  } on PlatformException catch (e) {
    throw SignInCancelled(e.message ?? e.code);
  }
}

/// The system passkey API is missing (iOS before 16, Android before 9).
class PasskeyUnavailable implements Exception {
  const PasskeyUnavailable();
}

/// The RP IDs the iOS app may use passkeys of, from its associated domains
/// (ios/Runner/Runner.entitlements). Android needs only the domain's file.
const iosPasskeyDomains = {
  'memuki.app',
  'sync.staging.memuki.app',
  'sync.dev.memuki.app',
};

/// Whether the system passkey API can be used for [methods]' server.
Future<bool> systemPasskeysFor(AuthMethods methods) async =>
    usesAppScheme &&
    methods.nativePasskeys &&
    (defaultTargetPlatform != TargetPlatform.iOS ||
        iosPasskeyDomains.contains(methods.passkeyRpId)) &&
    await systemPasskeysAvailable();

/// Whether this device has a system passkey API the app can use.
Future<bool> systemPasskeysAvailable() async {
  try {
    return await _auth.invokeMethod<bool>('passkeyAvailable') ?? false;
  } on MissingPluginException {
    return false;
  }
}

/// The PRF input for the key slot secret, as the server's page asks for it.
final _prfSalt = sha256.convert(utf8.encode('memuki key slot')).bytes;

/// Runs the ceremony in [optionsJson] (from the server's passkey begin) with
/// the system passkey API: [create] makes a new passkey, otherwise one signs
/// in. Returns the credential in WebAuthn JSON for the server, its raw ID,
/// and the PRF output for the key slot, when [prf] and the passkey gave one.
Future<({String credential, Uint8List rawId, Uint8List? prf})> systemPasskey(
  String optionsJson, {
  required bool create,
  bool prf = false,
}) async {
  final options =
      (jsonDecode(optionsJson) as Map<String, dynamic>)['publicKey']
          as Map<String, dynamic>;
  // As on the server's page: every new passkey asks for PRF, as some
  // providers only make the secret for passkeys created asking for it.
  options['extensions'] = {
    ...?options['extensions'] as Map<String, dynamic>?,
    'prf': prf
        ? {
            'eval': {'first': _base64Url(_prfSalt)},
          }
        : <String, dynamic>{},
  };
  final Map<String, dynamic> result;
  try {
    result =
        await _auth.invokeMapMethod<String, dynamic>('passkey', {
          'create': create,
          'options': jsonEncode(options),
        }) ??
        const {};
  } on PlatformException catch (e) {
    if (e.code == 'unavailable') throw const PasskeyUnavailable();
    throw SignInCancelled(e.message ?? e.code);
  }
  final cred =
      jsonDecode(result['credential'] as String) as Map<String, dynamic>;
  // The server didn't ask for prf (the app did), so it would refuse it.
  final extensions = {
    ...?cred['clientExtensionResults'] as Map<String, dynamic>?,
  };
  final prfResults = extensions.remove('prf') as Map<String, dynamic>?;
  cred['clientExtensionResults'] = extensions;
  final output =
      (prfResults?['results'] as Map<String, dynamic>?)?['first'] as String? ??
      result['prf'] as String?;
  return (
    credential: jsonEncode(cred),
    rawId: _fromBase64Url(cred['rawId'] as String),
    prf: output == null ? null : _fromBase64Url(output),
  );
}

Uint8List _fromBase64Url(String s) =>
    base64Url.decode(s.padRight((s.length + 3) ~/ 4 * 4, '='));

/// Signs in on the sync server's own page in the browser, for providers the
/// app cannot use itself, and returns the code and PKCE verifier to exchange
/// for a session, with the rest of the query the page sent back.
Future<({String code, String verifier, Map<String, String> query})> browserCode(
  Uri Function(Uri redirect, String state, String challenge) page,
  Future<void> Function(Uri) open,
) async {
  final pkce = newPkce();
  final query = await _redirect(
    (redirect, state) => page(redirect, state, pkce.challenge),
    open,
  );
  final code = query['code'];
  if (code == null) throw SignInCancelled(query['error']);
  return (code: code, verifier: pkce.verifier, query: query);
}

/// The provider sent the browser back without signing in.
class SignInCancelled implements Exception {
  const SignInCancelled(this.reason);

  final String? reason;

  @override
  String toString() => 'SignInCancelled($reason)';
}

/// Brings the app's window to the front, where the runner supports it.
Future<void> _raiseWindow() async {
  try {
    await const MethodChannel('memuki/window').invokeMethod<void>('raise');
  } on MissingPluginException {
    // Not on this platform; the user switches back themselves.
  }
}

/// The page the browser shows once it has handed the result to the app,
/// in the account page's colours. "Open Memuki" follows the memuki:// link,
/// which brings the running app to the front.
// shortcut: English only; localize when the app passes its locale here.
String _returnPage({required bool signedIn}) {
  final (title, text) = signedIn
      ? ('Signed in', 'You can close this tab and return to Memuki.')
      : ('Sign-in cancelled', 'Return to Memuki to try again.');
  return '''<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$title · Memuki</title>
<style>
:root { --bg: #f3eee6; --surface: #fbf9f5; --border: #e2dacd; --text: #2a2724;
  --muted: #635d55; --accent: #b84a38; --on-accent: #fff; color-scheme: light dark; }
@media (prefers-color-scheme: dark) { :root { --bg: #1a1b1e; --surface: #232428;
  --border: #35373d; --text: #ece9e4; --muted: #a9a6a0; --accent: #ef8c79; --on-accent: #1c1a17; } }
body { margin: 0; min-height: 100vh; display: grid; place-items: center; padding: 16px;
  box-sizing: border-box; background: var(--bg); color: var(--text);
  font: 16px/1.5 system-ui, sans-serif; }
main { background: var(--surface); border: 1px solid var(--border); border-radius: 12px;
  padding: 2rem; max-width: 24rem; text-align: center; }
.brand { font-size: .75rem; font-weight: 600; color: var(--accent); letter-spacing: .08em;
  text-transform: uppercase; }
h1 { font-size: 1.4rem; margin: .5rem 0; }
p { color: var(--muted); margin: 0 0 1.5rem; }
a { display: inline-block; background: var(--accent); color: var(--on-accent); font-weight: 600;
  text-decoration: none; border-radius: 8px; padding: .6rem 1.2rem; }
a:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
</style>
<main><div class="brand">Memuki</div><h1>$title</h1><p>$text</p>
<a href="memuki://signed-in">Open Memuki</a></main></html>''';
}
