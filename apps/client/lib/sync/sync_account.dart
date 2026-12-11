import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/channel.dart';
import '../storage/providers.dart';
import '../storage/sync/sync_store.dart';
import 'oauth.dart';
import 'proto/memuki/sync/v1/accounts.pb.dart';
import 'proto/memuki/sync/v1/keys.pb.dart';
import 'sync_api.dart';
import 'sync_engine.dart';
import 'sync_keys.dart';

final _log = Logger('sync.account');

/// The server apps sync with unless the user picks another.
final defaultSyncServer = Uri.parse('https://sync.memuki.app');

/// The privacy policy and terms of Memuki's online services, and support.
final privacyPolicy = Uri.parse('https://memuki.net/privacy');
final termsOfService = Uri.parse('https://memuki.net/terms');
final supportEmail = Uri.parse('mailto:support@memuki.net');

const _serverKey = 'sync.server';
const _accountKey = 'sync.account';
const _deviceKey = 'sync.device';

/// The server and account this device's sync progress belongs to.
const _syncedWithKey = 'sync.syncedWith';
const _refreshKey = '${channelPrefix}sync.refreshToken';
const _methodKey = 'sync.method';
const _signedInKey = 'sync.signedInAt';
const _dataKeyKey = '${channelPrefix}sync.dataKey';
const _recoveryKey = '${channelPrefix}sync.recoveryWords';

/// Where this device stands with the account's encryption.
enum SyncKeyState {
  /// This device has the data key.
  unlocked,

  /// The account's encryption is set up, but this device has no data key
  /// yet: it unlocks with the recovery key.
  locked,
}

/// Recovery words that don't open the account's recovery slot.
class WrongRecoveryKey implements Exception {
  const WrongRecoveryKey();
}

/// The passkey can't unlock sync: the browser or the passkey has no PRF, or
/// (when unlocking) the passkey has no slot.
class PasskeyCantUnlock implements Exception {
  const PasskeyCantUnlock();
}

/// A code that isn't the one the other device shows.
class WrongEnrollmentCode implements Exception {
  const WrongEnrollmentCode();
}

/// No other device is showing a code: it was closed, or five minutes
/// passed.
class NoEnrollment implements Exception {
  const NoEnrollment();
}

/// A passkey and its PRF output, from a ceremony in the browser.
typedef _Prf = ({Uint8List passkey, Uint8List output});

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
    final idToken = _nativeSignIn(provider, open);
    if (idToken != null) {
      return ProviderProof(
        provider: provider.id,
        idToken: await idToken(await api.oidcNonce()),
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

  /// How this device signs in with [provider] itself, for an ID token with
  /// the server's nonce in it; null when only the server's page can.
  Future<String> Function(String nonce)? _nativeSignIn(
    AuthProvider provider,
    Future<void> Function(Uri) open,
  ) {
    final platform = usesAppScheme ? defaultTargetPlatform : null;
    if (platform == TargetPlatform.android &&
        provider.androidClientId.isNotEmpty) {
      return (nonce) =>
          systemIdToken('google', nonce, clientId: provider.androidClientId);
    }
    if (platform == TargetPlatform.iOS && provider.iosNative) {
      return (nonce) => systemIdToken('apple', nonce);
    }
    if (platform == TargetPlatform.iOS && provider.iosClientId.isNotEmpty) {
      return (nonce) => providerIdToken(
        provider,
        nonce,
        open,
        client: _client,
        clientId: provider.iosClientId,
        appRedirect: googleIosRedirect(provider.iosClientId),
      );
    }
    // Google's desktop client takes only loopback redirects.
    if (provider.native && !(usesAppScheme && provider.id == 'google')) {
      return (nonce) => providerIdToken(provider, nonce, open, client: _client);
    }
    return null;
  }

  /// A passkey ceremony on [api]'s server page in the browser, in [mode],
  /// with the passkey's PRF output when [prf] (null when the browser or
  /// passkey gave none).
  Future<(ProviderProof, _Prf?)> _passkeyProof(
    SyncApi api,
    String mode, {
    String? ticket,
    bool prf = false,
  }) async {
    if (usesAppScheme && await systemPasskeysFor(await api.methods())) {
      return _systemPasskeyProof(api, mode, ticket: ticket, prf: prf);
    }
    final handoff = prf ? await newPrfHandoffKey() : null;
    final prfKey = handoff == null ? null : await prfHandoffPublic(handoff);
    final code = await browserCode(
      (redirect, state, challenge) => api.passkeyPage(
        mode,
        redirect,
        state,
        challenge,
        ticket: ticket,
        prfKey: prfKey,
      ),
      ref.read(openBrowserProvider),
    );
    final opened = handoff == null
        ? null
        : await openPrfHandoff(handoff, code.query);
    if (handoff != null && opened == null) {
      _log.info(
        'no passkey PRF output: ${code.query['prf_error'] ?? 'unreadable'} '
        '(sent back: ${code.query.keys.join(', ')})',
      );
    }
    return (
      ProviderProof(code: code.code, codeVerifier: code.verifier),
      opened,
    );
  }

  /// [_passkeyProof] with the system passkey API.
  Future<(ProviderProof, _Prf?)> _systemPasskeyProof(
    SyncApi api,
    String mode, {
    String? ticket,
    bool prf = false,
  }) async {
    final pkce = newPkce();
    final begin = await api.passkeyBegin(mode, pkce.challenge, ticket: ticket);
    final result = await systemPasskey(
      begin.optionsJson,
      create: mode == 'create' || mode == 'add',
      prf: prf,
    );
    final String code;
    try {
      code = await api.passkeyFinish(begin.ceremony, result.credential);
    } on SyncApiException catch (e) {
      if (e.status != 400) rethrow;
      final error = (jsonDecode(e.message) as Map<String, dynamic>)['error'];
      throw SignInCancelled(error as String?);
    }
    if (prf && result.prf == null) _log.info('no passkey PRF output');
    return (
      ProviderProof(code: code, codeVerifier: pkce.verifier),
      result.prf == null ? null : (passkey: result.rawId, output: result.prf!),
    );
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

  /// Signs in to [server] with a passkey, or with [create] makes a new
  /// account with a new one. In the browser, the sign-in page also offers
  /// creating one.
  // shortcut: the browser page on Windows and macOS; use their system passkey
  // APIs when someone needs it there.
  Future<void> signInWithPasskey(Uri server, {bool create = false}) async {
    final api = SyncApi(server, client: _client);
    // The same ceremony can unlock this device, in keyState.
    final (proof, prf) = await _passkeyProof(
      api,
      create ? 'create' : 'signin',
      prf: true,
    );
    _signInPrf = prf;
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
    // Another account or server (or one from before this was recorded): the
    // progress kept from the last one would make its collections look
    // deleted from this one, so every collection starts over and uploads.
    final syncedWith = '$server ${session.accountId}';
    if (prefs.getString(_syncedWithKey) != syncedWith) {
      final store = SyncStore(ref.read(databaseProvider));
      for (final collection in await store.collections()) {
        await store.reset(collection);
      }
      await ref.read(unsyncedCollectionsProvider.notifier).clear();
      await prefs.setString(_syncedWithKey, syncedWith);
    }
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

  /// Runs [call] with an access token, as the other requests do.
  Future<T> authed<T>(Future<T> Function(SyncApi api, String access) call) =>
      _authed(call);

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
    final (proof, _) = await _passkeyProof(api, 'confirm', ticket: ticket);
    return api.confirm(access, proof);
  });

  /// Adds a new passkey to the account. Needs a recent confirmation.
  Future<AccountInfo> addPasskey() => _authed((api, access) async {
    final ticket = await api.passkeyTicket(access, 'add');
    final (_, prf) = await _passkeyProof(api, 'add', ticket: ticket, prf: true);
    // When the new passkey gave its PRF secret, it unlocks sync right away.
    final dataKey = await _storedDataKey();
    if (prf != null && dataKey != null) {
      await api.setPasskeySlot(
        access,
        prf.passkey,
        await wrapForPasskey(dataKey, prf.output),
      );
    }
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

  Uint8List? _dataKey;
  final _collectionKeys = <String, Uint8List>{};

  /// The PRF output of the passkey this device just signed in with.
  _Prf? _signInPrf;

  Future<Uint8List?> _storedDataKey() async {
    if (_dataKey case final key?) return key;
    final stored = await ref.read(secureStorageProvider).read(key: _dataKeyKey);
    return _dataKey = stored == null ? null : base64.decode(stored);
  }

  /// Where this device stands with the account's encryption. An account
  /// without encryption is set up on the spot, with a new data key and
  /// recovery key, so the first device never has to do anything.
  Future<SyncKeyState> keyState() async {
    if (await _storedDataKey() == null) {
      final slots = await keySlots();
      final unlocked = slots.slots.isEmpty
          ? await _setUp()
          : _signInPrf != null && await _unlockWithPrf(slots, _signInPrf!);
      if (!unlocked) return SyncKeyState.locked;
    }
    await _slotSignInPasskey();
    return SyncKeyState.unlocked;
  }

  /// Sets the account's encryption up with a new data key and recovery key;
  /// false when another device was first.
  Future<bool> _setUp() async {
    final dataKey = newKey();
    final words = newRecoveryWords();
    final slot = await wrapForRecovery(dataKey, words);
    try {
      await _authed((api, access) => api.setUpKeys(access, slot));
    } on SyncApiException catch (e) {
      if (e.conflict) return false;
      rethrow;
    }
    await _keep(dataKey, words);
    return true;
  }

  /// Gives the passkey this device signed in with a slot, when it has none,
  /// now that this device has the data key: its PRF output came with the
  /// sign-in, so this needs no prompt.
  Future<void> _slotSignInPasskey() async {
    final prf = _signInPrf;
    final dataKey = await _storedDataKey();
    if (prf == null || dataKey == null) return;
    _signInPrf = null;
    try {
      final slots = await keySlots();
      if (slots.slots.any((k) => listEquals(k.passkeyId, prf.passkey))) return;
      final wrapped = await wrapForPasskey(dataKey, prf.output);
      await _authed(
        (api, access) => api.setPasskeySlot(access, prf.passkey, wrapped),
      );
    } on SyncApiException catch (e) {
      // Only a convenience: the passkey can still be added in Settings.
      _log.info('passkey slot not added: $e');
    }
  }

  /// Unlocks this device with the account's recovery key. Throws
  /// [WrongRecoveryKey] when [text] is not its words.
  Future<void> unlock(String text) async {
    final entropy = recoveryEntropy(text);
    if (entropy == null) throw const WrongRecoveryKey();
    final slots = await _authed((api, access) => api.keySlots(access));
    final slot = slots.slots.where((s) => s.kind == 'recovery').firstOrNull;
    if (slot == null) throw const WrongRecoveryKey();
    final Uint8List dataKey;
    try {
      dataKey = await unwrapWithRecovery(slot.wrapped, entropy);
    } on SealException {
      throw const WrongRecoveryKey();
    }
    await _keep(dataKey, recoveryWordsOf(entropy));
    await _slotSignInPasskey();
  }

  /// The account's key slots.
  Future<KeySlotList> keySlots() =>
      _authed((api, access) => api.keySlots(access));

  /// Unlocks with the passkey slot [prf] opens; false when it opens none.
  Future<bool> _unlockWithPrf(KeySlotList slots, _Prf prf) async {
    for (final slot in slots.slots) {
      if (slot.kind != 'passkey' || !listEquals(slot.passkeyId, prf.passkey)) {
        continue;
      }
      try {
        await _keep(await unwrapWithPasskey(slot.wrapped, prf.output), null);
        return true;
      } on SealException {
        return false;
      }
    }
    return false;
  }

  /// Unlocks this device with one of the account's passkeys that has a slot.
  /// Throws [PasskeyCantUnlock] when the passkey used has none, or gave no
  /// PRF output.
  Future<void> unlockWithPasskey() => _authed((api, access) async {
    final ticket = await api.passkeyTicket(access, 'confirm');
    final (proof, prf) = await _passkeyProof(
      api,
      'confirm',
      ticket: ticket,
      prf: true,
    );
    await api.confirm(access, proof);
    if (prf == null || !await _unlockWithPrf(await api.keySlots(access), prf)) {
      throw const PasskeyCantUnlock();
    }
  });

  /// Lets a passkey of the account unlock sync on new devices, by giving it
  /// a slot. The user picks the passkey in the browser. Throws
  /// [PasskeyCantUnlock] when the browser or passkey has no PRF.
  Future<KeySlotList> addPasskeySlot() => _authed((api, access) async {
    final dataKey = await _storedDataKey();
    if (dataKey == null) throw StateError('sync is locked on this device');
    final ticket = await api.passkeyTicket(access, 'confirm');
    final (proof, prf) = await _passkeyProof(
      api,
      'confirm',
      ticket: ticket,
      prf: true,
    );
    await api.confirm(access, proof);
    if (prf == null) throw const PasskeyCantUnlock();
    return api.setPasskeySlot(
      access,
      prf.passkey,
      await wrapForPasskey(dataKey, prf.output),
    );
  });

  /// Keeps the data key and recovery words (unless unlocked another way) in
  /// the keychain, and names this device now that its name can be
  /// encrypted.
  Future<void> _keep(Uint8List dataKey, List<String>? words) async {
    final storage = ref.read(secureStorageProvider);
    await storage.write(key: _dataKeyKey, value: base64.encode(dataKey));
    if (words != null) {
      await storage.write(key: _recoveryKey, value: words.join(' '));
    }
    _dataKey = dataKey;
    final deviceId = state!.deviceId;
    final name = await seal(
      dataKey,
      utf8.encode(Platform.localHostname),
      deviceNameContext(deviceId),
    );
    try {
      await _authed((api, access) => api.nameDevice(access, name));
    } on SyncApiException catch (e) {
      // The name only helps tell devices apart; it is set again next unlock.
      _log.info('device name not sent: $e');
    }
  }

  /// The recovery key's words, as kept on this device.
  // shortcut: shown without the system unlock, which Linux has no API for;
  // ask for it (local_auth) on platforms that have one when their runners
  // are added (#116).
  Future<List<String>?> recoveryWords() async =>
      (await ref.read(secureStorageProvider).read(key: _recoveryKey))
          ?.split(' ');

  /// Replaces the recovery key with a new one and answers its words. Needs
  /// a recent confirmation (403 otherwise); the old words stop working.
  Future<List<String>> replaceRecoveryKey() async {
    final dataKey = (await _storedDataKey())!;
    final words = newRecoveryWords();
    final slot = await wrapForRecovery(dataKey, words);
    await _authed((api, access) => api.replaceRecovery(access, slot));
    await ref
        .read(secureStorageProvider)
        .write(key: _recoveryKey, value: words.join(' '));
    return words;
  }

  /// Lets another device of the account unlock with the code this answers,
  /// for five minutes. Needs this device unlocked.
  Future<String> startEnrollment() async {
    final dataKey = await _storedDataKey();
    if (dataKey == null) throw StateError('sync is locked on this device');
    final code = newEnrollmentCode();
    final sealed = await wrapForEnrollment(dataKey, code, state!.accountId);
    await _authed((api, access) => api.startEnrollment(access, sealed));
    return code;
  }

  /// Whether the code this device shows still waits to be used.
  Future<bool> enrollmentWaiting() async {
    try {
      await _authed((api, access) => api.enrollment(access));
      return true;
    } on SyncApiException catch (e) {
      if (e.notFound) return false;
      rethrow;
    }
  }

  /// Stops showing a code: it no longer unlocks anything.
  Future<void> endEnrollment() =>
      _authed((api, access) => api.endEnrollment(access));

  /// Unlocks this device with the code another device shows. Throws
  /// [WrongEnrollmentCode] or [NoEnrollment].
  Future<void> unlockWithCode(String text) async {
    final code = enrollmentCode(text);
    if (code == null) throw const WrongEnrollmentCode();
    final List<int> sealed;
    try {
      sealed = await _authed((api, access) => api.enrollment(access));
    } on SyncApiException catch (e) {
      if (e.notFound) throw const NoEnrollment();
      rethrow;
    }
    final Uint8List dataKey;
    try {
      dataKey = await unwrapEnrollment(sealed, code, state!.accountId);
    } on SealException {
      throw const WrongEnrollmentCode();
    }
    await _keep(dataKey, null);
    // Used: the other device sees it gone and says so.
    await _authed((api, access) => api.endEnrollment(access));
  }

  /// [collection]'s key, made and stored on the server (wrapped) by the
  /// first device to ask for it. Needs this device unlocked.
  Future<Uint8List> collectionKey(String collection) async {
    if (_collectionKeys[collection] case final key?) return key;
    final dataKey = await _storedDataKey();
    if (dataKey == null) throw StateError('sync is locked on this device');
    final context = collectionKeyContext(collection);
    final wrapped = await _authed(
      (api, access) async => api.setCollectionKey(
        access,
        collection,
        await seal(dataKey, newKey(), context),
      ),
    );
    return _collectionKeys[collection] = await open(dataKey, wrapped, context);
  }

  /// Forgets [collection]'s key, for a collection the server lost: the next
  /// [collectionKey] takes the server's key or sets a new one.
  void forgetCollectionKey(String collection) =>
      _collectionKeys.remove(collection);

  /// [device]'s name, or null when it has none or this device can't read it.
  Future<String?> deviceName(Device device) async {
    final dataKey = await _storedDataKey();
    if (dataKey == null || device.name.isEmpty) return null;
    try {
      return utf8.decode(
        await open(dataKey, device.name, deviceNameContext(device.id)),
      );
    } on Exception {
      return null;
    }
  }

  Future<void> _forget() async {
    _access = null;
    _dataKey = null;
    _signInPrf = null;
    _collectionKeys.clear();
    final storage = ref.read(secureStorageProvider);
    await storage.delete(key: _refreshKey);
    await storage.delete(key: _dataKeyKey);
    await storage.delete(key: _recoveryKey);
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
