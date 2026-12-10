import 'dart:convert';
import 'dart:io';

import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('migration register is contiguous and emits a SHA-256 fingerprint for every script', () {
    final source = File('lib/src/server/db.dart').readAsStringSync();
    final markerPattern = RegExp(
      r"^\s*//\s*v(\d+):\s*([^\r\n]+)",
      multiLine: true,
    );
    final markers = markerPattern.allMatches(source).toList();
    final migrations = <({int version, String description, String sql})>[];
    for (final marker in markers) {
      final opening = source.indexOf("'''", marker.end);
      final closing = opening < 0 ? -1 : source.indexOf("'''", opening + 3);
      if (opening < 0 || closing < 0) {
        throw StateError('Migration v${marker.group(1)} has no complete SQL block');
      }
      migrations.add((
        version: int.parse(marker.group(1)!),
        description: marker.group(2)!.trim(),
        sql: source.substring(opening + 3, closing),
      ));
    }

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
