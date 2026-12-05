import 'dart:convert';

import 'package:abdulmalik_erp/src/server/secret_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // These tests freeze the existing on-disk format's compatibility contract.
  // They do not certify the legacy construction as production-grade AEAD.
  const key = <int>[
    0, 1, 2, 3, 4, 5, 6, 7,
    8, 9, 10, 11, 12, 13, 14, 15,
    16, 17, 18, 19, 20, 21, 22, 23,
    24, 25, 26, 27, 28, 29, 30, 31,
  ];

  group('legacy SecretBox compatibility', () {
    test('round-trips UTF-8 secrets, including an empty value', () {
      final box = SecretBox(key);

      for (final value in ['', '1234', 'رمز فتح الشاشة 🔐']) {
        expect(box.open(box.seal(value)), value);
      }
    });

    test('rejects ciphertext modified after sealing', () {
      final box = SecretBox(key);
      final encoded = box.seal('legacy-secret');
      final bytes = base64.decode(encoded);
      bytes[16] ^= 0x01;

      expect(box.open(base64.encode(bytes)), isNull);
    });

    test('rejects ciphertext opened with a different key', () {
      final sealed = SecretBox(key).seal('legacy-secret');
      final wrongKey = List<int>.generate(32, (index) => index + 1);

      expect(SecretBox(wrongKey).open(sealed), isNull);
    });

    test('uses a fresh nonce for separate seals of the same value', () {
      final box = SecretBox(key);

      expect(box.seal('same-value'), isNot(box.seal('same-value')));
    });

    test('rejects malformed and undersized payloads', () {
      final box = SecretBox(key);

      expect(box.open('not-base64!'), isNull);
      expect(box.open(base64.encode(List<int>.filled(31, 0))), isNull);
    });
  });
}
