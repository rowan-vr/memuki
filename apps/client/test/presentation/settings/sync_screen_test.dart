import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:memuki/presentation/components/buttons.dart';
import 'package:memuki/presentation/components/indicators.dart';
import 'package:memuki/presentation/settings/sync_screen.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/device_preferences.dart';
import 'package:memuki/storage/repositories/repositories.dart';
import 'package:memuki/sync/oauth.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/accounts.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/batches.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/info.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/keys.pb.dart';
import 'package:memuki/sync/sync_account.dart';
import 'package:memuki/sync/sync_api.dart';
import 'package:memuki/sync/sync_engine.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_database.dart' show SeedCollection;

final dex = AuthProvider(id: 'dex', name: 'Dex', native: true);
final apple = AuthProvider(id: 'apple', name: 'Apple');

Timestamp _at(Duration fromNow) =>
    Timestamp.fromDateTime(DateTime.now().add(fromNow));

/// The account as the server would keep it, without the browser.
class FakeSync extends SyncAccountNotifier {
  FakeSync({this.signedIn = false});

  final bool signedIn;
  final calls = <String>[];
  var methodsOffered = AuthMethods(providers: [dex, apple], passkeys: true);

  /// Thrown by the next action instead of doing it.
  Exception? fail;

  var info = AccountInfo(
    methods: [
      SignInMethod(
        id: 'identity:dex',
        name: 'Dex',
        createdAt: _at(Duration.zero),
      ),
    ],
    storageUsed: null,
    verifiedUntil: _at(const Duration(minutes: -1)),
  );

  SyncAccount _account(String method) => SyncAccount(
    server: defaultSyncServer,
    accountId: 'account',
    deviceId: 'device',
    method: method,
    signedInAt: DateTime(2026, 12, 8),
  );

  @override
  SyncAccount? build() => signedIn ? _account('Dex') : null;

  /// Answers sync's own requests; null when the server can't be reached.
  MockClientHandler? handler;

  @override
  Future<T> authed<T>(Future<T> Function(SyncApi api, String access) call) {
    if (handler case final handler?) {
      calls.add('authed');
      return call(
        SyncApi(defaultSyncServer, client: MockClient(handler)),
        'access',
      );
    }
    return _do('authed', () => throw const SyncApiException(null, 'offline'));
  }

  Future<T> _do<T>(String call, T Function() result) async {
    calls.add(call);
    if (fail case final e?) {
      fail = null;
      throw e;
    }
    return result();
  }

  AccountInfo _verified() =>
      info = (info.deepCopy()..verifiedUntil = _at(const Duration(minutes: 5)));

  @override
  Future<AuthMethods> methods(Uri server) =>
      _do('methods $server', () => methodsOffered);

  /// When set, sign-ins wait for it, as for the browser.
  Completer<void>? waitForBrowser;

  @override
  Future<void> signIn(Uri server, AuthProvider provider) async {
    await waitForBrowser?.future;
    await _do('signIn ${provider.id}', () => state = _account(provider.name));
  }

  @override
  Future<void> signInWithPasskey(Uri server, {bool create = false}) => _do(
    create ? 'passkey create' : 'passkey signin',
    () => state = _account(passkeyMethod),
  );

  @override
  Future<AccountInfo> account() => _do('account', () => info);

  var keys = SyncKeyState.unlocked;

  @override
  Future<SyncKeyState> keyState() async => keys;

  @override
  Future<String?> deviceName(Device device) async => null;

  var slots = KeySlotList(slots: [KeySlot(kind: 'recovery')]);
  final otherDevices = <Device>[];
  var enrollmentIsWaiting = true;

  @override
  Future<String> startEnrollment() =>
      _do('startEnrollment', () => 'ABCD-EFGH-JKMN');

  @override
  Future<bool> enrollmentWaiting() async => enrollmentIsWaiting;

  @override
  Future<void> endEnrollment() => _do('endEnrollment', () {});

  @override
  Future<void> unlockWithCode(String text) => _do('unlock code $text', () {
    if (text == 'NNNN-NNNN-NNNN') throw const NoEnrollment();
    if (text != 'ABCD-EFGH-JKMN') throw const WrongEnrollmentCode();
    keys = SyncKeyState.unlocked;
  });
  List<String>? words;

  @override
  Future<KeySlotList> keySlots() async => slots;

  @override
  Future<List<String>?> recoveryWords() async => words;

  @override
  Future<void> unlock(String text) => _do('unlock $text', () {
    if (text != 'right words') throw const WrongRecoveryKey();
    keys = SyncKeyState.unlocked;
  });

  @override
  Future<void> unlockWithPasskey() => _do('unlock passkey', () {
    keys = SyncKeyState.unlocked;
  });

  @override
  Future<KeySlotList> addPasskeySlot() => _do('addPasskeySlot', () {
    slots.slots.add(KeySlot(kind: 'passkey', createdAt: _at(Duration.zero)));
    return slots;
  });

  @override
  Future<List<String>> replaceRecoveryKey() =>
      _do('replaceRecoveryKey', () => words = List.filled(24, 'new'));

  @override
  Future<DeviceList> devices() => _do(
    'devices',
    () => DeviceList(
      devices: [
        Device(id: 'device', current: true, lastSeenAt: _at(Duration.zero)),
        Device(
          id: 'web',
          kind: DeviceKind.DEVICE_KIND_WEB,
          lastSeenAt: _at(Duration.zero),
        ),
        ...otherDevices,
      ],
    ),
  );

  @override
  Future<void> removeDevice(String device) =>
      _do('removeDevice $device', () {});

  @override
  Future<AccountInfo> confirm(AuthProvider provider) =>
      _do('confirm ${provider.id}', _verified);

  @override
  Future<AccountInfo> confirmWithPasskey() => _do('confirm passkey', _verified);

  @override
  Future<AccountInfo> addPasskey() => _do('addPasskey', () => info);

  @override
  Future<AccountInfo> link(AuthProvider provider) =>
      _do('link ${provider.id}', () => info);

  @override
  Future<AccountInfo> unlink(String method) =>
      _do('unlink $method', () => info);

  @override
  Future<void> deleteAccount() => _do('deleteAccount', () => state = null);

  @override
  Future<void> signOut() => _do('signOut', () => state = null);
}

Future<FakeSync> _openSync(
  WidgetTester tester, {
  bool signedIn = false,
  bool verified = false,
  void Function(FakeSync)? setUp,
  MemukiDatabase? database,
  DevicePreferences? preferences,
  List<Override> overrides = const [],
}) async {
  final fake = FakeSync(signedIn: signedIn);
  setUp?.call(fake);
  if (verified) fake.info.verifiedUntil = _at(const Duration(minutes: 5));
  await tester.pumpApp(
    size: const Size(1280, 1800),
    overrides: [syncAccountProvider.overrideWith(() => fake), ...overrides],
    database: database,
    preferences: preferences,
  );
  await tester.tap(find.text('Settings').first);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Sync account'));
  await tester.tap(find.text('Sync account'));
  await tester.pumpAndSettle();
  return fake;
}

/// A test of the app that unmounts it at the end, pass or fail.
void syncTest(String description, WidgetTesterCallback body) =>
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    });

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  syncTest('links to the privacy policy, terms and support', (tester) async {
    final opened = <Uri>[];
    await tester.pumpApp(
      size: const Size(1280, 1800),
      overrides: [
        syncAccountProvider.overrideWith(() => FakeSync(signedIn: false)),
        openBrowserProvider.overrideWithValue((uri) async => opened.add(uri)),
      ],
    );
    await _tap(tester, find.text('Settings').first);
    for (final label in [
      'Privacy policy',
      'Terms of service',
      'Contact support',
    ]) {
      await _tap(tester, find.text(label));
    }
    expect(opened, [privacyPolicy, termsOfService, supportEmail]);

    opened.clear();
    await _tap(tester, find.text('Sync account'));
    final screen = find.byType(SyncScreen);
    expect(
      find.descendant(
        of: screen,
        matching: find.textContaining('By signing in, you agree'),
      ),
      findsOneWidget,
    );
    for (final label in ['Terms of service', 'Privacy policy']) {
      await _tap(
        tester,
        find.descendant(of: screen, matching: find.text(label)),
      );
    }
    expect(opened, [termsOfService, privacyPolicy]);
  });

  syncTest('signs in with a provider and shows the account', (tester) async {
    final fake = await _openSync(tester);
    expect(find.text('Sign in to your memuki.app account'), findsOneWidget);
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(find.text('Continue with a passkey'), findsOneWidget);

    await _tap(tester, find.text('Continue with Dex'));
    expect(fake.calls, contains('signIn dex'));
    expect(find.text('Syncing with your memuki.app account'), findsOneWidget);
    expect(find.text('Signed in with Dex on Dec 8, 2026'), findsOneWidget);
    expect(find.text('This device'), findsOneWidget);
    expect(find.text('Browser'), findsOneWidget);
    expect(find.text('Sign-in methods'), findsOneWidget);

    await _tap(tester, find.text('Sign out').first);
    expect(fake.calls, contains('signOut'));
    expect(find.text('Sign in to your memuki.app account'), findsOneWidget);
  });

  syncTest('shows how sync went, and syncs on request', (tester) async {
    final fake = await _openSync(tester, signedIn: true);
    expect(find.text('Not synced yet'), findsOneWidget);

    // The server can't be reached here.
    await _tap(tester, find.widgetWithText(Button, 'Sync now'));
    expect(fake.calls, contains('authed'));
    expect(
      find.text("Can't reach the sync server. Memuki tries again shortly."),
      findsOneWidget,
    );
  });

  syncTest('says why sync failed: no connection, or a locked device', (
    tester,
  ) async {
    final fake = await _openSync(
      tester,
      signedIn: true,
      setUp: (fake) =>
          fake.handler = (_) async => throw http.ClientException('offline'),
    );
    await _tap(tester, find.widgetWithText(Button, 'Sync now'));
    expect(
      find.text("Can't reach the sync server. Memuki tries again shortly."),
      findsOneWidget,
    );

    fake.keys = SyncKeyState.locked;
    await _tap(tester, find.widgetWithText(Button, 'Sync now'));
    expect(find.text('Unlock this device below to sync.'), findsOneWidget);
  });

  for (final (version, serverOlder, title, detail) in [
    (
      SyncApi.protocolVersion + 1,
      false,
      'Update Memuki to keep syncing',
      'Update Memuki',
    ),
    (
      SyncApi.protocolVersion - 1,
      true,
      'The sync server needs an update',
      'Server needs an update',
    ),
  ]) {
    syncTest('warns when app and server protocol versions differ: $title', (
      tester,
    ) async {
      final upgrade = ServerInfo(protocolVersions: [version]);
      final fake = await _openSync(
        tester,
        signedIn: true,
        setUp: (fake) => fake
          ..fail = SyncProtocolMismatch(serverOlder: serverOlder)
          ..handler = (_) async =>
              http.Response.bytes(upgrade.writeToBuffer(), 426),
      );
      // The account didn't load, so the page waits for sync to say why.
      expect(find.text('This device'), findsNothing);
      await ProviderScope.containerOf(tester.element(find.byType(SyncScreen)))
          .read(syncEngineProvider.notifier)
          .syncNow();
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.text('Sync unavailable'), findsOneWidget);
      expect(find.text(detail), findsOneWidget);

      // Once the server accepts the app again (here: can't be reached).
      fake.handler = null;
      await _tap(tester, find.widgetWithText(Button, 'Refresh'));
      expect(find.text(title), findsNothing);
      expect(find.text('Sync unavailable'), findsNothing);
      expect(find.text('This device'), findsOneWidget);
    });
  }

  syncTest("a locked device loads its account, not \"Couldn't sync\"", (
    tester,
  ) async {
    // The placeholder pulses, which would keep the app from settling.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final fake = _LoadingSync();
    await tester.pumpApp(
      size: const Size(1280, 1800),
      overrides: [
        syncAccountProvider.overrideWith(() => fake),
        syncEngineProvider.overrideWith(_LockedEngine.new),
      ],
    );
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Sync account'));
    expect(find.text('Something went wrong'), findsNothing);
    expect(find.byType(Skeleton), findsWidgets);
    fake.loading.complete(SyncKeyState.locked);
    await tester.pumpAndSettle();
  });

  syncTest('warns while the device clock is corrected', (tester) async {
    await _openSync(
      tester,
      signedIn: true,
      overrides: [syncEngineProvider.overrideWith(_ClockOffEngine.new)],
    );
    expect(
      find.text("Your device's clock is off by about 2 hours"),
      findsOneWidget,
    );
    expect(find.textContaining('Check the time zone'), findsOneWidget);
    expect(find.text('Sync unreliable'), findsOneWidget);
    expect(find.text('Clock is off by about 2 hours'), findsOneWidget);
  });

  syncTest('signs in with a passkey', (tester) async {
    final fake = await _openSync(tester);
    await _tap(tester, find.text('Continue with a passkey'));
    expect(fake.calls, contains('passkey signin'));
    expect(find.textContaining('Signed in with Passkey'), findsOneWidget);
  });

  syncTest('offers a new passkey account where the system passkey sheet '
      'signs in', (tester) async {
    const channel = MethodChannel('memuki/auth');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'passkeyAvailable',
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final fake = await _openSync(
      tester,
      setUp: (f) => f.methodsOffered = AuthMethods(
        passkeys: true,
        nativePasskeys: true,
        passkeyRpId: 'memuki.app',
      ),
    );
    await _tap(tester, find.text('Create an account with a passkey'));
    expect(fake.calls, contains('passkey create'));
  });

  syncTest('says when signing in or reaching the server fails', (tester) async {
    final fake = await _openSync(tester);
    fake.fail = const SyncApiException(401, 'sign-in failed');
    await _tap(tester, find.text('Continue with a passkey'));
    expect(find.text("Signing in didn't work. Please try again."), findsOne);

    await _tap(tester, find.text('Change server'));
    fake.methodsOffered = AuthMethods();
    await tester.enterText(find.byType(TextField), 'self.example.org');
    await _tap(tester, find.text('Connect'));
    expect(fake.calls.last, 'methods https://self.example.org');
    expect(
      find.text('This server has no sign-in methods the app can use.'),
      findsOne,
    );
    expect(find.text('Sign in to your self.example.org account'), findsOne);

    await tester.enterText(find.byType(TextField), '');
    await _tap(tester, find.text('Connect'));
    expect(find.textContaining("Couldn't reach the server"), findsOne);
  });

  syncTest('adds a sign-in method after confirming', (tester) async {
    final fake = await _openSync(tester, signedIn: true);
    fake.info.methods.add(
      SignInMethod(
        id: 'passkey:p',
        name: 'Passkey',
        passkey: true,
        createdAt: _at(Duration.zero),
      ),
    );

    await _tap(tester, find.text('Add sign-in method'));
    expect(find.text("Confirm it's you"), findsOne);
    expect(find.text('Use a passkey'), findsOne);
    await _tap(tester, find.text('Continue with Dex'));
    expect(fake.calls, contains('confirm dex'));

    expect(find.text('Already added'), findsOne);
    await _tap(tester, find.text('Apple'));
    expect(fake.calls, contains('link apple'));
    expect(find.text('Apple added'), findsOne);

    // Confirmed now: no second confirmation.
    await _tap(tester, find.text('Add sign-in method'));
    await _tap(tester, find.text('Passkey').last);
    expect(fake.calls.last, 'addPasskey');
  });

  syncTest('confirming with someone else stops there', (tester) async {
    final fake = await _openSync(tester, signedIn: true);
    fake.info.methods.add(
      SignInMethod(id: 'passkey:p', name: 'Passkey', passkey: true),
    );
    await _tap(tester, find.text('Delete account'));
    await _tap(tester, find.text('Delete account').last);
    fake.fail = const SyncApiException(403, 'not one of these');
    await _tap(tester, find.text('Use a passkey'));
    expect(fake.calls.last, 'confirm passkey');
    expect(
      find.text("That sign-in isn't one of this account's sign-in methods."),
      findsOne,
    );
    expect(fake.calls, isNot(contains('deleteAccount')));
  });

  syncTest('removes methods and devices, and deletes the account', (
    tester,
  ) async {
    final fake = await _openSync(tester, signedIn: true, verified: true);

    await _tap(tester, find.bySemanticsLabel('Remove Dex?'));
    fake.fail = const SyncApiException(409, 'the only sign-in method');
    await _tap(tester, find.text('Remove'));
    expect(fake.calls.last, 'unlink identity:dex');
    expect(find.textContaining('This is your only sign-in method'), findsOne);

    await _tap(tester, find.bySemanticsLabel('Sign out this device?'));
    await _tap(tester, find.text('Sign out').last);
    expect(fake.calls, contains('removeDevice web'));

    await _tap(tester, find.text('Delete account'));
    await _tap(tester, find.text('Delete account').last);
    expect(fake.calls, contains('deleteAccount'));
    expect(find.text('Sign in to your memuki.app account'), findsOneWidget);
  });

  test('server names drop the sync prefix', () {
    expect(serverName(Uri.parse('https://sync.memuki.app')), 'memuki.app');
    expect(serverName(Uri.parse('http://localhost:8080')), 'localhost');
  });

  syncTest('without a passkey, there is nothing to set up', (tester) async {
    await _openSync(tester, signedIn: true);
    expect(find.text('Recovery methods'), findsOne);
    expect(find.text('Manage'), findsOne);
    expect(find.text('Not set up'), findsOne);
    expect(find.text('Add a passkey under Sign-in methods first.'), findsOne);
  });

  syncTest('lists the recovery methods and sets a passkey up', (tester) async {
    final fake = await _openSync(
      tester,
      signedIn: true,
      setUp: (f) {
        f.info.methods.add(
          SignInMethod(id: 'passkey:p', name: 'Passkey', passkey: true),
        );
        f.words = List.filled(24, 'w');
      },
    );
    await _tap(tester, find.text('Set up'));
    expect(fake.calls.last, 'addPasskeySlot');
    expect(find.text('This passkey now unlocks sync on new devices'), findsOne);
    expect(find.text('Available'), findsOne);
    expect(find.text('Add another passkey'), findsOne);
    expect(find.textContaining('if you lose your passkeys'), findsOne);

    fake.fail = const PasskeyCantUnlock();
    await _tap(tester, find.text('Add another passkey'));
    expect(find.textContaining("can't unlock sync"), findsOne);
  });

  syncTest('shows, saves, and replaces the recovery key', (tester) async {
    final fake = await _openSync(
      tester,
      signedIn: true,
      verified: true,
      setUp: (f) => f.words = List.generate(24, (i) => 'w$i'),
    );

    await _tap(tester, find.text('Manage'));
    expect(find.text('Your recovery key'), findsOne);
    expect(find.text('24. w23 '), findsOne);
    expect(find.text('Save to file'), findsOne);

    await _tap(tester, find.text('Replace recovery key'));
    await _tap(tester, find.text('Replace'));
    expect(fake.calls.last, 'replaceRecoveryKey');
    expect(find.text('24. new '), findsOne);
    // New words: nothing to replace them with here.
    expect(find.text('Replace recovery key'), findsNothing);
    await _tap(tester, find.text('Close'));
  });

  syncTest('a device without the words replaces the key', (tester) async {
    final fake = await _openSync(tester, signedIn: true, verified: true);
    expect(find.textContaining('Its words are on the device'), findsOne);
    await _tap(tester, find.text('Manage'));
    await _tap(tester, find.text('Replace'));
    expect(fake.calls.last, 'replaceRecoveryKey');
    await _tap(tester, find.text('Close'));
  });

  syncTest('a locked device unlocks with a passkey or the words', (
    tester,
  ) async {
    final fake = await _openSync(
      tester,
      signedIn: true,
      setUp: (f) => f
        ..keys = SyncKeyState.locked
        ..slots.slots.add(KeySlot(kind: 'passkey')),
    );

    expect(find.text('Unlock sync on this device'), findsOne);
    expect(find.text('Recovery methods'), findsNothing);
    await _tap(tester, find.text('Enter recovery key'));
    await tester.enterText(find.byType(TextField), 'wrong');
    await _tap(tester, find.text('Unlock'));
    expect(
      find.textContaining("That isn't this account's recovery key"),
      findsOne,
    );
    await _tap(tester, find.text('Back'));

    fake.fail = const PasskeyCantUnlock();
    await _tap(tester, find.text('Use your passkey'));
    expect(find.textContaining("can't unlock sync"), findsOne);
    await _tap(tester, find.text('Use your passkey'));
    expect(fake.calls, contains('unlock passkey'));
    expect(find.text('Recovery methods'), findsOne);
  });

  syncTest('only the recovery key: the field shows at once', (tester) async {
    final fake = await _openSync(
      tester,
      signedIn: true,
      setUp: (f) => f.keys = SyncKeyState.locked,
    );
    expect(find.text('Back'), findsNothing);
    await tester.enterText(find.byType(TextField), 'right words');
    await _tap(tester, find.text('Unlock'));
    expect(fake.calls, contains('unlock right words'));
    expect(find.text('Recovery methods'), findsOne);
  });

  syncTest('waiting for the browser can be cancelled', (tester) async {
    final fake = await _openSync(tester);
    final browser = Completer<void>();
    fake.waitForBrowser = browser;
    await tester.ensureVisible(find.text('Continue with Dex'));
    await tester.tap(find.text('Continue with Dex'));
    await tester.pump();
    expect(find.text('Finish signing in in your browser.'), findsOne);
    expect(find.text('Cancel'), findsOne);
    browser.completeError(const SignInCancelled('cancelled'));
    await tester.pumpAndSettle();
    expect(find.text('Finish signing in in your browser.'), findsNothing);
    expect(find.textContaining("didn't work"), findsNothing);
  });

  syncTest('shows a code for another device until it is used', (tester) async {
    final fake = await _openSync(tester, signedIn: true);
    await _tap(tester, find.text('Enroll'));
    expect(fake.calls.last, 'startEnrollment');
    expect(find.text('Enroll other device'), findsOne);
    expect(find.text('ABCD-EFGH-JKMN'), findsOne);
    expect(find.textContaining('Expires in'), findsOne);

    fake.enrollmentIsWaiting = false;
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('The other device is unlocked'), findsOne);
    await _tap(tester, find.text('Close'));
    // Used: nothing left to end.
    expect(fake.calls, isNot(contains('endEnrollment')));
  });

  syncTest('closing the code ends the enrollment', (tester) async {
    final fake = await _openSync(tester, signedIn: true);
    await _tap(tester, find.text('Enroll'));
    await tester.pump(const Duration(seconds: 3));
    await _tap(tester, find.text('Close'));
    expect(fake.calls.last, 'endEnrollment');
  });

  syncTest('a locked device unlocks with a code from another', (tester) async {
    final fake = await _openSync(
      tester,
      signedIn: true,
      setUp: (f) => f
        ..keys = SyncKeyState.locked
        ..otherDevices.add(
          Device(
            id: 'laptop',
            kind: DeviceKind.DEVICE_KIND_APP,
            lastSeenAt: _at(Duration.zero),
          ),
        ),
    );
    // No passkey slot: another device is the main way.
    expect(find.text('Use your passkey'), findsNothing);
    await _tap(tester, find.text('Use another device'));
    expect(find.text('Code from your other device'), findsOne);

    await tester.enterText(find.byType(TextField), 'wrong');
    await _tap(tester, find.text('Unlock'));
    expect(find.textContaining("isn't the code"), findsOne);
    await tester.enterText(find.byType(TextField), 'nnnnnnnnnnnn');
    await _tap(tester, find.text('Unlock'));
    expect(find.textContaining('No device is showing a code'), findsOne);

    await tester.enterText(find.byType(TextField), 'abcdefghjkmn');
    await _tap(tester, find.text('Unlock'));
    expect(fake.calls, contains('unlock code ABCD-EFGH-JKMN'));
    expect(find.text('Recovery methods'), findsOne);
  });

  syncTest('lists collections on the server with their size, deletes one '
      'there, and syncs a collection that stopped again', (tester) async {
    final db = MemukiDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    final repos = Repositories(db);
    final japanese = await repos.seedCollection(name: 'Japanese');
    final old = await repos.seedCollection(name: 'Old notes');
    final requests = <String>[];
    final fake = await _openSync(
      tester,
      signedIn: true,
      database: db,
      preferences: MemoryDevicePreferences({'sync.unsynced': '${old.id}'}),
      setUp: (fake) => fake.handler = (request) async {
        requests.add('${request.method} ${request.url.path}');
        return switch (request.method) {
          'DELETE' => http.Response('', 204),
          _ => http.Response.bytes(
            CollectionList(
              collections: [
                Collection(
                  id: '${japanese.id}',
                  bytes: Int64(1 << 20),
                  mediaBytes: Int64(2 << 20),
                ),
              ],
            ).writeToBuffer(),
            200,
          ),
        };
      },
    );
    expect(find.text('Japanese'), findsOneWidget);
    expect(find.text('3.0 MB'), findsOneWidget);
    expect(find.text('Collections not synced'), findsOneWidget);
    expect(find.text('Old notes'), findsOneWidget);
    expect(
      find.text('Only on this device. Not synced to the server.'),
      findsOneWidget,
    );

    await _tap(tester, find.bySemanticsLabel('Delete from server'));
    expect(find.text('Delete Japanese from the server?'), findsOneWidget);
    await _tap(tester, find.widgetWithText(Button, 'Delete from server'));
    expect(requests, contains('DELETE /v1/collections/${japanese.id}'));
    expect(fake.calls, contains('authed'));
    // It stops syncing here, so it moves to the collections not synced.
    expect(
      find.text('Only on this device. Not synced to the server.'),
      findsNWidgets(2),
    );

    await _tap(tester, find.widgetWithText(Button, 'Sync').first);
    expect(
      find.text('Only on this device. Not synced to the server.'),
      findsOneWidget,
    );
  });
}

/// Sync as it stands on a device whose clock is two hours fast.
/// Sync stopped at a device not unlocked yet, as right after signing in.
class _LockedEngine extends SyncEngine {
  @override
  SyncStatus build() => const SyncStatus(error: SyncLocked());

  @override
  Future<void> syncNow() async {}
}

/// An account whose encryption is still being looked into.
class _LoadingSync extends FakeSync {
  _LoadingSync() : super(signedIn: true);

  final loading = Completer<SyncKeyState>();

  @override
  Future<SyncKeyState> keyState() => loading.future;
}

class _ClockOffEngine extends SyncEngine {
  @override
  SyncStatus build() => const SyncStatus(clockOffset: Duration(hours: -2));

  @override
  Future<void> syncNow() async {}
}
