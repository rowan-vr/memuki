import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:url_launcher/url_launcher.dart';

import '../storage/providers.dart';
import 'oauth.dart';
import 'proto/memuki/sync/v1/accounts.pb.dart';
import 'sync_api.dart';

final _log = Logger('sync.account');

/// The server apps sync with unless the user picks another.
final defaultSyncServer = Uri.parse('https://sync.memuki.app');

const _serverKey = 'sync.server';
const _accountKey = 'sync.account';
const _deviceKey = 'sync.device';
const _refreshKey = 'sync.refreshToken';
const _methodKey = 'sync.method';
const _signedInKey = 'sync.signedInAt';

/// [SyncAccount.method] after signing in with a passkey.
const passkeyMethod = 'passkey';

/// The account this device is signed in to.
@immutable
class SyncAccount {
  const SyncAccount({
    required this.server,
    required this.accountId,
    required this.deviceId,
    required this.method,
    required this.signedInAt,
  });

  final Uri server;
  final String accountId;
  final String deviceId;

  /// The name of the provider this device signed in with, such as "Google".
  final String method;
  final DateTime? signedInAt;
}

/// Where the refresh token is kept: the OS keychain.
final secureStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

/// Opens a sign-in page in the system browser.
final openBrowserProvider = Provider<Future<void> Function(Uri)>(
  (ref) => (uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('Could not open the browser');
    }
  },
);

/// The HTTP client for the sync server and the app's own provider sign-ins.
final syncHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final syncAccountProvider = NotifierProvider<SyncAccountNotifier, SyncAccount?>(
  SyncAccountNotifier.new,
);

/// Signs this device in to a sync server and out again. The account and
/// device IDs are device preferences; the refresh token is in the keychain.
class SyncAccountNotifier extends Notifier<SyncAccount?> {
  @override
  SyncAccount? build() {
    final prefs = ref.watch(devicePreferencesProvider);
    final account = prefs.getString(_accountKey) ?? '';
    if (account.isEmpty) return null;
    return SyncAccount(
      server: server,
      accountId: account,
      deviceId: prefs.getString(_deviceKey) ?? '',
      method: prefs.getString(_methodKey) ?? '',
      signedInAt: DateTime.tryParse(prefs.getString(_signedInKey) ?? ''),
    );
  }

  http.Client get _client => ref.read(syncHttpClientProvider);

  /// The server chosen on this device.
  Uri get server =>
      switch (ref.read(devicePreferencesProvider).getString(_serverKey)) {
        final s? when s.isNotEmpty => Uri.parse(s),
        _ => defaultSyncServer,
      };

  /// The sign-in methods [server] offers.
  Future<AuthMethods> methods(Uri server) =>
      SyncApi(server, client: _client).methods();

  /// A fresh sign-in with [provider] through the browser, for [api]'s
  /// server to check.
  Future<ProviderProof> _proof(SyncApi api, AuthProvider provider) async {
    final open = ref.read(openBrowserProvider);
    if (provider.native) {
      return ProviderProof(
        provider: provider.id,
        idToken: await providerIdToken(
          provider,
          await api.oidcNonce(),
          open,
          client: _client,
        ),
      );
    }
    final code = await browserCode(
      (redirect, state, challenge) =>
          api.browserSignIn(provider.id, redirect, state, challenge),
      open,
    );
    return ProviderProof(
      provider: provider.id,
      code: code.code,
      codeVerifier: code.verifier,
    );
  }

  /// A passkey ceremony on [api]'s server page in the browser, in [mode].
  Future<ProviderProof> _passkeyProof(
    SyncApi api,
    String mode, {
    String? ticket,
  }) async {
    final code = await browserCode(
      (redirect, state, challenge) =>
          api.passkeyPage(mode, redirect, state, challenge, ticket: ticket),
      ref.read(openBrowserProvider),
    );
    return ProviderProof(code: code.code, codeVerifier: code.verifier);
  }

  /// Signs in to [server] with [provider], through the browser.
  Future<void> signIn(Uri server, AuthProvider provider) async {
    final api = SyncApi(server, client: _client);
    final proof = await _proof(api, provider);
    final session = proof.hasIdToken()
        ? await api.oidcSignIn(provider.id, proof.idToken)
        : await api.codeSignIn(proof.code, proof.codeVerifier);
    await _signedIn(server, session, provider.name);
  }

  /// Signs in to [server] with a passkey, or creates an account with a new
  /// one, in the browser.
  // shortcut: always the browser page; use the system passkey API on
  // Windows, macOS, Android, and iOS when their runners are added (#116).
  Future<void> signInWithPasskey(Uri server, {required bool create}) async {
    final api = SyncApi(server, client: _client);
    final proof = await _passkeyProof(api, create ? 'create' : 'signin');
    await _signedIn(
      server,
      await api.codeSignIn(proof.code, proof.codeVerifier),
      passkeyMethod,
    );
  }

  Future<void> _signedIn(Uri server, Session session, String method) async {
    _access = (session.accessToken, session.accessExpiresAt.toDateTime());
    await ref
        .read(secureStorageProvider)
        .write(key: _refreshKey, value: session.refreshToken);
    final prefs = ref.read(devicePreferencesProvider);
    await prefs.setString(_serverKey, '$server');
    final now = DateTime.now();
    await prefs.setString(_deviceKey, session.deviceId);
    await prefs.setString(_methodKey, method);
    await prefs.setString(_signedInKey, now.toIso8601String());
    await prefs.setString(_accountKey, session.accountId);
    state = SyncAccount(
      server: server,
      accountId: session.accountId,
      deviceId: session.deviceId,
      method: method,
      signedInAt: now,
    );
  }

  (String, DateTime)? _access;
  Future<String>? _refreshing;

  /// A valid access token, refreshing it when it is about to expire. One
  /// refresh runs at a time: a refresh token works once, and using it twice
  /// signs the device out.
  Future<String> _accessToken() async {
    if (_access case (final token, final expires)
        when expires.isAfter(DateTime.now().add(const Duration(seconds: 30)))) {
      return token;
    }
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<String> _refresh() async {
    final account = state!;
    final storage = ref.read(secureStorageProvider);
    final refresh = await storage.read(key: _refreshKey);
    if (refresh == null) {
      await _forget();
      throw const SyncApiException(401, 'no refresh token');
    }
    try {
      final session = await SyncApi(
        account.server,
        client: _client,
      ).refresh(refresh);
      await storage.write(key: _refreshKey, value: session.refreshToken);
      _access = (session.accessToken, session.accessExpiresAt.toDateTime());
      return session.accessToken;
    } on SyncApiException catch (e) {
      if (e.signedOut) await _forget();
      rethrow;
    }
  }

  /// Runs [call] with an access token. When the server no longer knows the
  /// device (signed out elsewhere, or the account deleted), this device
  /// forgets the account.
  Future<T> _authed<T>(
    Future<T> Function(SyncApi api, String access) call,
  ) async {
    final api = SyncApi(state!.server, client: _client);
    try {
      return await call(api, await _accessToken());
    } on SyncApiException catch (e) {
      if (e.signedOut && state != null) await _forget();
      rethrow;
    }
  }

  Future<AccountInfo> account() =>
      _authed((api, access) => api.account(access));

  Future<DeviceList> devices() => _authed((api, access) => api.devices(access));

  Future<void> removeDevice(String device) =>
      _authed((api, access) => api.removeDevice(access, device));

  /// Confirms this device is the account's owner by signing in again with
  /// [provider]. Answers 403 when that sign-in is not one of the account's.
  Future<AccountInfo> confirm(AuthProvider provider) => _authed(
    (api, access) async => api.confirm(access, await _proof(api, provider)),
  );

  /// Confirms this device is the account's owner with one of its passkeys.
  Future<AccountInfo> confirmWithPasskey() => _authed((api, access) async {
    final ticket = await api.passkeyTicket(access, 'confirm');
    return api.confirm(
      access,
      await _passkeyProof(api, 'confirm', ticket: ticket),
    );
  });

  /// Adds a new passkey to the account. Needs a recent confirmation.
  Future<AccountInfo> addPasskey() => _authed((api, access) async {
    final ticket = await api.passkeyTicket(access, 'add');
    await _passkeyProof(api, 'add', ticket: ticket);
    return api.account(access);
  });

  Future<AccountInfo> link(AuthProvider provider) => _authed(
    (api, access) async => api.link(access, await _proof(api, provider)),
  );

  Future<AccountInfo> unlink(String method) =>
      _authed((api, access) => api.unlink(access, method));

  /// Deletes the account on the server. The data on this device stays.
  Future<void> deleteAccount() async {
    await _authed((api, access) => api.deleteAccount(access));
    await _forget();
  }

  Future<void> _forget() async {
    _access = null;
    await ref.read(secureStorageProvider).delete(key: _refreshKey);
    final prefs = ref.read(devicePreferencesProvider);
    await prefs.setString(_accountKey, '');
    await prefs.setString(_deviceKey, '');
    state = null;
  }

  /// Signs this device out. The server is told when it can be reached; the
  /// device forgets its tokens either way.
  Future<void> signOut() async {
    if (state == null) return;
    try {
      await _authed((api, access) => api.signOut(access));
    } on SyncApiException catch (e) {
      // Already signed out on the server, or offline: the device can still
      // be removed on another device or the account page.
      _log.info('sign-out not sent to the server: $e');
    }
    await _forget();
  }
}
