import 'dart:typed_data';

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
}
