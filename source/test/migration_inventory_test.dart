import 'dart:convert';
import 'dart:io';

import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('migration register is contiguous and emits a SHA-256 fingerprint for every script', () {
    final source = File('lib/src/server/db.dart').readAsStringSync();
    final pattern = RegExp(
      r"//\\s*v(\\d+):\\s*([^\\r\\n]+)\\s*\\r?\\n\\s*'''([\\s\\S]*?)'''",
      multiLine: true,
    );
    final migrations = pattern.allMatches(source).map((match) {
      return (
        version: int.parse(match.group(1)!),
        description: match.group(2)!.trim(),
        sql: match.group(3)!,
      );
    }).toList();

    expect(migrations, isNotEmpty);
    expect(migrations.length, AppDb.currentSchemaVersion);
    expect(
      migrations.map((migration) => migration.version).toList(),
      List<int>.generate(migrations.length, (index) => index + 1),
    );

    for (final migration in migrations) {
      expect(migration.sql.trim(), isNotEmpty);
      final fingerprint = sha256.convert(utf8.encode(migration.sql)).toString();
      // CI logs are the auditable per-version SQL fingerprint register.
      // ignore: avoid_print
      print('MIGRATION_FINGERPRINT v${migration.version} $fingerprint ${migration.description}');
    }
  });
}
