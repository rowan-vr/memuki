import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/presentation/settings/sync_screen.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/accounts.pb.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/keys.pb.dart';
import 'package:memuki/sync/sync_account.dart';
import 'package:memuki/sync/sync_api.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../helpers/pump_app.dart';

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

  @override
  Future<void> signIn(Uri server, AuthProvider provider) =>
      _do('signIn ${provider.id}', () => state = _account(provider.name));

  @override
  Future<void> signInWithPasskey(Uri server) =>
      _do('passkey signin', () => state = _account(passkeyMethod));

  @override
  Future<AccountInfo> account() => _do('account', () => info);

  var keys = SyncKeyState.unlocked;

  @override
  Future<SyncKeyState> keyState() async => keys;

  @override
  Future<String?> deviceName(Device device) async => null;

  @override
  Future<KeySlotList> keySlots() async => KeySlotList();

  @override
  Future<List<String>?> recoveryWords() async => null;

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
}) async {
  final fake = FakeSync(signedIn: signedIn);
  if (verified) fake.info.verifiedUntil = _at(const Duration(minutes: 5));
  await tester.pumpApp(
    size: const Size(1280, 1800),
    overrides: [syncAccountProvider.overrideWith(() => fake)],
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

  syncTest('signs in with a passkey', (tester) async {
    final fake = await _openSync(tester);
    await _tap(tester, find.text('Continue with a passkey'));
    expect(fake.calls, contains('passkey signin'));
    expect(find.textContaining('Signed in with Passkey'), findsOneWidget);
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
}
