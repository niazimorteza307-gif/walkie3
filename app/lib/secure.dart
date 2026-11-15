import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'store.dart';

/// End-to-end encryption. The key is derived from the channel name + password
/// (PBKDF2-HMAC-SHA256), every packet is sealed with AES-256-GCM.
/// Anyone without the password (relay phones, the MQTT broker) sees only noise,
/// and tampered packets fail authentication and are dropped.
class Secure {
  static final _aes = AesGcm.with256bits();

  static Future<SecretKey> deriveKey(Channel c) => Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 100000,
        bits: 256,
      ).deriveKeyFromPassword(password: c.password, nonce: utf8.encode('walkie-v1:${c.name}'));

  /// nonce(12) | ciphertext | mac(16)
  static Future<Uint8List> encrypt(SecretKey k, List<int> plain) async {
    final box = await _aes.encrypt(plain, secretKey: k);
    return Uint8List.fromList(box.concatenation());
  }

  /// Returns null when the key is wrong or the data was modified.
  static Future<Uint8List?> decrypt(SecretKey k, List<int> data) async {
    try {
      final box = SecretBox.fromConcatenation(data, nonceLength: 12, macLength: 16);
      return Uint8List.fromList(await _aes.decrypt(box, secretKey: k));
    } catch (_) {
      return null;
    }
  }
}
