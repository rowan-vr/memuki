import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/sync/sync_keys.dart';

void main() {
  test('recovery words follow BIP-39', () {
    // BIP-39's test vector for 32 zero bytes.
    final words = '${List.filled(23, 'abandon').join(' ')} art';
    expect(recoveryEntropy(words), Uint8List(32));
    expect(recoveryEntropy('1. ABANDON  2. abandon\n$words'), isNull);
    expect(recoveryEntropy(List.filled(24, 'abandon').join(' ')), isNull);
    expect(recoveryEntropy(words.replaceFirst('art', 'zzz')), isNull);
  });

  test('new words spell their entropy, ignoring numbering and case', () {
    final words = newRecoveryWords();
    expect(words, hasLength(24));
    final numbered = [
      for (final (i, w) in words.indexed) '${i + 1}. ${w.toUpperCase()}',
    ].join('\n');
    expect(recoveryEntropy(numbered), recoveryEntropy(words.join(' ')));
    expect(recoveryEntropy(numbered), isNotNull);
  });

  test('seal opens only with its key and context', () async {
    final key = newKey();
    final sealed = await seal(key, [1, 2, 3], 'a');
    expect(await open(key, sealed, 'a'), [1, 2, 3]);
    await expectLater(open(key, sealed, 'b'), throwsA(isA<SealException>()));
    await expectLater(
      open(newKey(), sealed, 'a'),
      throwsA(isA<SealException>()),
    );
    await expectLater(open(key, [1, 2], 'a'), throwsA(isA<SealException>()));
  });

  test('a recovery slot opens with its words only', () async {
    final dataKey = newKey();
    final words = newRecoveryWords();
    final slot = await wrapForRecovery(dataKey, words);
    expect(
      await unwrapWithRecovery(slot, recoveryEntropy(words.join(' '))!),
      dataKey,
    );
    final other = recoveryEntropy(newRecoveryWords().join(' '))!;
    await expectLater(
      unwrapWithRecovery(slot, other),
      throwsA(isA<SealException>()),
    );
  });

  test('opens a PRF handoff sealed by the passkey page', () async {
    // Made with WebCrypto by the same steps as handOffPrf in the sync
    // server's passkey.js.
    Uint8List b64(String s) =>
        base64Url.decode(s.padRight((s.length + 3) ~/ 4 * 4, '='));
    final key = SimpleKeyPairData(
      b64('aJUUWXELi4yM8SmzV79mcK4RsYoIMh_Hfju-4wTtFns'),
      publicKey: SimplePublicKey(
        b64('opa5pPyBdXdpKd3yK4AsfMZJeufu6EsfZW8h-CYRHAw'),
        type: KeyPairType.x25519,
      ),
      type: KeyPairType.x25519,
    );
    final query = {
      'prf': 'CHaMP-jK8PxQ6SGquSmhRE67sQIWBxqqEE60b6w3uq5QnuiqU6rfklBVJDPtoP80BIgAOUyn9mo5qILt',
      'prf_pub': 'zJ8qGEXKJCqmY0bCyVWbJzCvdfk1pNHmPdGZB5s8zHQ',
      'prf_cred': 'Y3JlZC1pZA',
    };
    final opened = await openPrfHandoff(key, query);
    expect(utf8.decode(opened!.passkey), 'cred-id');
    expect(opened.output, List.generate(32, (i) => i + 1));
    expect(
      await prfHandoffPublic(key),
      'opa5pPyBdXdpKd3yK4AsfMZJeufu6EsfZW8h-CYRHAw',
    );
    // Moved to another passkey, or without PRF: nothing.
    expect(
      await openPrfHandoff(key, {...query, 'prf_cred': 'b3RoZXI'}),
      isNull,
    );
    expect(await openPrfHandoff(key, {'code': 'c'}), isNull);
  });

  test('a passkey slot opens with its PRF output only', () async {
    final dataKey = newKey();
    final output = randomBytes(32);
    final slot = await wrapForPasskey(dataKey, output);
    expect(await unwrapWithPasskey(slot, output), dataKey);
    await expectLater(
      unwrapWithPasskey(slot, randomBytes(32)),
      throwsA(isA<SealException>()),
    );
  });

  test('enrollment codes read back however they are typed', () {
    final code = newEnrollmentCode();
    expect(code, matches(RegExp(r'^[0-9A-Z]{4}-[0-9A-Z]{4}-[0-9A-Z]{4}$')));
    expect(enrollmentCode(code), code.replaceAll('-', ''));
    expect(enrollmentCode(' ${code.toLowerCase()} '), code.replaceAll('-', ''));
    expect(enrollmentCode('OIL0-1111-2222'), '011011112222');
    expect(enrollmentCode('ABCD-EFGH'), isNull);
    expect(enrollmentCode('UUUU-UUUU-UUUU'), isNull);
  });

  test('a typed enrollment code is shown in capitals with dashes', () {
    expect(formatEnrollmentCode(''), '');
    expect(formatEnrollmentCode('e2ms'), 'E2MS');
    expect(formatEnrollmentCode('e2mse'), 'E2MS-E');
    // Backspace over a dash removes it rather than putting it back.
    expect(formatEnrollmentCode('E2MS-'), 'E2MS');
    expect(formatEnrollmentCode('oil u!'), '011');
    expect(formatEnrollmentCode('e2msewgcd3pyXX'), 'E2MS-EWGC-D3PY');
  });

  test('an enrollment opens with its code and account only', () async {
    final dataKey = newKey();
    final code = newEnrollmentCode();
    final sealed = await wrapForEnrollment(dataKey, code, 'account');
    final typed = enrollmentCode(code)!;
    expect(await unwrapEnrollment(sealed, typed, 'account'), dataKey);
    await expectLater(
      unwrapEnrollment(sealed, typed, 'other'),
      throwsA(isA<SealException>()),
    );
    await expectLater(
      unwrapEnrollment(sealed, enrollmentCode(newEnrollmentCode())!, 'account'),
      throwsA(isA<SealException>()),
    );
    await expectLater(
      unwrapEnrollment([9], typed, 'account'),
      throwsA(isA<SealException>()),
    );
  });
}
