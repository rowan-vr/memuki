import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart';

import 'recovery_words_en.dart';

/// The end-to-end encryption of synced data (docs/ARCHITECTURE.md, "Accounts
/// and encryption"). The account's data key wraps each collection's key and
/// the device names; each key slot wraps the data key for one way to unlock
/// it. Everything sealed here is
/// `version (1) | nonce (24) | ciphertext | MAC (16)`, XChaCha20-Poly1305,
/// with a context string as associated data so that a sealed value can't
/// be moved to another use.

const _version = 1;
final _aead = Xchacha20.poly1305Aead();
final _random = Random.secure();

/// The recovery key's words go through Argon2id (OWASP's minimum settings).
/// Its 256 random bits need no stretching; the cost only slows guessing a
/// mistyped or partly known key.
final _argon2 = Argon2id(
  parallelism: 1,
  memory: 19456,
  iterations: 2,
  hashLength: 32,
);

/// Context strings for [seal] and [open].
const recoverySlotContext = 'memuki recovery slot';
String collectionKeyContext(String collection) =>
    'memuki collection key $collection';
String deviceNameContext(String device) => 'memuki device name $device';

/// A sealed value that can't be opened: the wrong key, another context, or
/// damaged data.
class SealException implements Exception {
  const SealException();

  @override
  String toString() => 'SealException';
}

Uint8List randomBytes(int length) =>
    Uint8List.fromList(List.generate(length, (_) => _random.nextInt(256)));

/// A new random 256-bit key, such as the data key or a collection key.
Uint8List newKey() => randomBytes(32);

/// Encrypts [plain] with [key] for [context].
Future<Uint8List> seal(List<int> key, List<int> plain, String context) async {
  final box = await _aead.encrypt(
    plain,
    secretKey: SecretKey(key),
    nonce: randomBytes(_aead.nonceLength),
    aad: utf8.encode(context),
  );
  return Uint8List.fromList([_version, ...box.concatenation()]);
}

/// Decrypts what [seal] made with [key] for [context].
Future<Uint8List> open(List<int> key, List<int> sealed, String context) async {
  if (sealed.length < 1 + _aead.nonceLength + 16 || sealed[0] != _version) {
    throw const SealException();
  }
  try {
    final box = SecretBox.fromConcatenation(
      sealed.sublist(1),
      nonceLength: _aead.nonceLength,
      macLength: 16,
    );
    return Uint8List.fromList(
      await _aead.decrypt(
        box,
        secretKey: SecretKey(key),
        aad: utf8.encode(context),
      ),
    );
  } on SecretBoxAuthenticationError {
    throw const SealException();
  }
}

/// A new recovery key: 24 words for 256 random bits and an 8-bit checksum,
/// as in BIP-39.
List<String> newRecoveryWords() => recoveryWordsOf(randomBytes(32));

/// The 24 words that spell [entropy].
List<String> recoveryWordsOf(Uint8List entropy) {
  final bits = StringBuffer();
  for (final b in [...entropy, sha256.convert(entropy).bytes[0]]) {
    bits.write(b.toRadixString(2).padLeft(8, '0'));
  }
  final s = bits.toString();
  return [
    for (var i = 0; i < s.length; i += 11)
      recoveryWordList[int.parse(s.substring(i, i + 11), radix: 2)],
  ];
}

final _wordIndex = {for (final (i, w) in recoveryWordList.indexed) w: i};

/// The 256 bits a recovery key spells, or null when [text] is not 24 known
/// words with a matching checksum. Case, spacing, and numbering between the
/// words are ignored.
Uint8List? recoveryEntropy(String text) {
  final words = text
      .toLowerCase()
      .split(RegExp('[^a-z]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.length != 24) return null;
  final bits = StringBuffer();
  for (final w in words) {
    final i = _wordIndex[w];
    if (i == null) return null;
    bits.write(i.toRadixString(2).padLeft(11, '0'));
  }
  final s = bits.toString();
  final entropy = Uint8List.fromList([
    for (var i = 0; i < 256; i += 8) int.parse(s.substring(i, i + 8), radix: 2),
  ]);
  final checksum = int.parse(s.substring(256), radix: 2);
  return sha256.convert(entropy).bytes[0] == checksum ? entropy : null;
}

/// The data key wrapped by a recovery key, for the server's recovery slot:
/// `version (1) | Argon2id salt (16) | sealed data key`.
Future<Uint8List> wrapForRecovery(List<int> dataKey, List<String> words) async {
  final salt = randomBytes(16);
  final wrapping = await _recoveryKey(recoveryEntropy(words.join(' '))!, salt);
  return Uint8List.fromList([
    _version,
    ...salt,
    ...await seal(wrapping, dataKey, recoverySlotContext),
  ]);
}

/// The data key in a recovery slot. Throws [SealException] when the words
/// are not this slot's recovery key.
Future<Uint8List> unwrapWithRecovery(List<int> slot, Uint8List entropy) async {
  if (slot.length < 17 || slot[0] != _version) throw const SealException();
  final wrapping = await _recoveryKey(entropy, slot.sublist(1, 17));
  return open(wrapping, slot.sublist(17), recoverySlotContext);
}

Future<List<int>> _recoveryKey(Uint8List entropy, List<int> salt) async =>
    (await _argon2.deriveKey(
      secretKey: SecretKey(entropy),
      nonce: salt,
    )).extractBytes();
