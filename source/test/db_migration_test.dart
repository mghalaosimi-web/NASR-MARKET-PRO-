import 'dart:io';

import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

List<String> _migrationScripts() {
  final source = File('lib/src/server/db.dart').readAsStringSync();
  final markerPattern = RegExp(
    r"^\s*//\s*v(\d+):\s*([^\r\n]+)",
    multiLine: true,
  );
  final markers = markerPattern.allMatches(source).toList();
  final scripts = <String>[];
  for (final marker in markers) {
    final opening = source.indexOf("'''", marker.end);
    final closing = opening < 0 ? -1 : source.indexOf("'''", opening + 3);
    if (opening < 0 || closing < 0) {
      throw StateError('Migration v${marker.group(1)} has no complete SQL block');
    }
    scripts.add(source.substring(opening + 3, closing));
  }
  expect(scripts.length, AppDb.currentSchemaVersion);
  expect(
    markers.map((marker) => int.parse(marker.group(1)!)).toList(),
    List<int>.generate(markers.length, (index) => index + 1),
  );
  return scripts;
}

/// Builds a disposable historical database by replaying the exact migration
/// scripts up to the requested historical version, rather than downgrading a
/// current schema by dropping selected objects.
void _createHistoricalDatabase(String path, int targetVersion) {
  final scripts = _migrationScripts();
  if (targetVersion < 1 || targetVersion > scripts.length) {
    throw ArgumentError.value(targetVersion, 'targetVersion');
  }
  final raw = sqlite3.sqlite3.open(path);
  try {
    raw.execute('PRAGMA foreign_keys = ON');
    for (var index = 0; index < targetVersion; index++) {
      raw.execute('BEGIN IMMEDIATE');
      try {
        raw.execute(scripts[index]);
        raw.userVersion = index + 1;
        raw.execute('COMMIT');
      } catch (_) {
        raw.execute('ROLLBACK');
        rethrow;
      }
    }
  } finally {
    raw.close();
  }
}

void main() {
  test('current database reopens without altering stored phone records', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_db_migration');
    final path = '${dir.path}/shop.db';

    var db = AppDb.open(path);
    final now = DateTime.utc(2026, 1, 1).toIso8601String();
    for (final entry in const {
      'saudi_international': '966501234567',
      'saudi_local_without_zero': '501234567',
      'saudi_international_00': '00966501234567',
      'saudi_local': '0501234567',
      'egypt_legacy': '01001234567',
    }.entries) {
      db.execute(
        'INSERT INTO customers(id, name, phone, phone_norm, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?)',
        [entry.key, entry.key, entry.value, entry.value, now, now],
      );
    }
    db.close();

    db = AppDb.open(path);
    final rows = db.select('SELECT id, phone_norm FROM customers ORDER BY id');
    final normalized = {for (final row in rows) row['id']: row['phone_norm']};
    expect(normalized, {
      'egypt_legacy': '01001234567',
      'saudi_international': '966501234567',
      'saudi_international_00': '00966501234567',
      'saudi_local': '0501234567',
      'saudi_local_without_zero': '501234567',
    });
    expect(db.integrity(full: true), 'ok');
    db.close();
    await dir.delete(recursive: true);
  });

  test('authentic v19 migration chain upgrades sale returns and preserves legacy tender ambiguity', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_historical_v19');
    final path = '${dir.path}/legacy-v19.db';
    _createHistoricalDatabase(path, 19);

    final legacy = sqlite3.sqlite3.open(path);
    try {
      final now = DateTime.utc(2025, 6, 1).toIso8601String();
      legacy.execute(
        'INSERT INTO sales(id, number, subtotal_cents, discount_cents, total_cents, paid_cents, returned_cents, created_at) '
        'VALUES(?, ?, ?, 0, ?, ?, ?, ?)',
        ['legacy-sale-1', 1, 1000, 1000, 1000, 500, now],
      );
      legacy.execute(
        'INSERT INTO sale_items(id, sale_id, product_id, name, qty, unit_price_cents, cost_cents, returned_qty, '
        'qty_milli, base_qty_milli, returned_qty_milli, returned_base_qty_milli, returned_batch_allocations) '
        "VALUES('legacy-item-1', 'legacy-sale-1', NULL, 'صنف قديم', 2, 500, 200, 1, 2000, 2000, 1000, 1000, '[]')",
      );
    } finally {
      legacy.close();
    }

    var db = AppDb.open(path);
    expect(db.raw.userVersion, AppDb.currentSchemaVersion);
    final header = db.selectOne("SELECT * FROM sale_returns WHERE sale_id = 'legacy-sale-1'");
    expect(header, isNotNull);
    expect(header!['total_cents'], 500);
    expect(header['cash_back_cents'], 0);
    expect(header['payment_method'], 'legacy_unknown');
    expect(header['note'].toString(), contains('لا تتوفر تفاصيل'));
    final line = db.selectOne(
      'SELECT * FROM sale_return_items WHERE sale_return_id = ?',
      [header['id']],
    );
    expect(line, isNotNull);
    expect(line!['quantity_milli'], 1000);
    expect(line['base_quantity_milli'], 1000);
    expect(db.integrity(full: true), 'ok');
    db.close();

    db = AppDb.open(path);
    expect(db.select("SELECT id FROM sale_returns WHERE sale_id = 'legacy-sale-1'").length, 1);
    db.close();
    await dir.delete(recursive: true);
  });

  test('authentic v25 migration chain backfills balanced legacy repair journals exactly once', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_historical_v25');
    final path = '${dir.path}/legacy-v25.db';
    _createHistoricalDatabase(path, 25);

    final legacy = sqlite3.sqlite3.open(path);
    try {
      final now = DateTime.utc(2026, 2, 1).toIso8601String();
      legacy.execute(
        'INSERT INTO customers(id, name, phone, phone_norm, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?)',
        ['legacy-repair-customer', 'عميل صيانة قديم', '0500000000', '0500000000', now, now],
      );
      legacy.execute(
        'INSERT INTO tickets(id, number, customer_id, brand, model, status, pickup_pin, public_token, created_at, updated_at, final_cents, delivered_at) '
        "VALUES('legacy-repair-ticket', 1, 'legacy-repair-customer', 'Samsung', 'A55', 'delivered', '1234', 'legacy-repair-token', ?, ?, 10000, '2026-02-01T11:00:00.000Z')",
        [now, now],
      );
      legacy.execute(
        'INSERT INTO payments(id, ticket_id, amount_cents, method, kind, created_at) VALUES(?, ?, ?, ?, ?, ?)',
        ['legacy-repair-deposit', 'legacy-repair-ticket', 4000, 'cash', 'deposit', '2026-02-01T10:00:00.000Z'],
      );
      legacy.execute(
        'INSERT INTO payments(id, ticket_id, amount_cents, method, kind, created_at) VALUES(?, ?, ?, ?, ?, ?)',
        ['legacy-repair-late-payment', 'legacy-repair-ticket', 2000, 'instapay', 'payment', '2026-02-01T12:00:00.000Z'],
      );
      legacy.execute(
        'INSERT INTO payments(id, ticket_id, amount_cents, method, kind, created_at) VALUES(?, ?, ?, ?, ?, ?)',
        ['legacy-repair-refund', 'legacy-repair-ticket', -500, 'cash', 'refund', '2026-02-01T13:00:00.000Z'],
      );
    } finally {
      legacy.close();
    }

    var db = AppDb.open(path);
    expect(db.raw.userVersion, AppDb.currentSchemaVersion);
    final entries = db.select('SELECT source_type, source_id FROM journal_entries ORDER BY entry_no');
    expect(entries.where((e) => e['source_type'] == 'repair_payment').length, 2);
    expect(entries.where((e) => e['source_type'] == 'repair_refund').length, 1);
    expect(entries.where((e) => e['source_type'] == 'repair_delivery').length, 1);
    final delivery = db.selectOne(
      "SELECT e.id FROM journal_entries e WHERE e.source_type = 'repair_delivery' AND e.source_id = 'legacy-repair-ticket'",
    )!;
    final deliveryLines = db.select(
      'SELECT a.code, l.debit_cents, l.credit_cents FROM journal_lines l JOIN accounts a ON a.id = l.account_id WHERE l.entry_id = ?',
      [delivery['id']],
    );
    expect(deliveryLines.where((l) => l['code'] == '2300').single['debit_cents'], 4000);
    expect(deliveryLines.where((l) => l['code'] == '1400').fold<int>(0, (s, l) => s + (l['debit_cents'] as int)), 6000);
    expect(deliveryLines.where((l) => l['code'] == '4400').single['credit_cents'], 10000);
    final totals = db.selectOne('SELECT SUM(debit_cents) AS debit, SUM(credit_cents) AS credit FROM journal_lines')!;
    expect(totals['debit'], totals['credit']);
    expect(db.integrity(full: true), 'ok');
    db.close();

    db = AppDb.open(path);
    expect(db.select("SELECT id FROM journal_entries WHERE source_type = 'repair_delivery'").length, 1);
    db.close();
    await dir.delete(recursive: true);
  });

  test('refuses a database from a newer application schema without changing it', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_future_schema');
    final path = '${dir.path}/future.db';
    final db = AppDb.open(path);
    db.execute('CREATE TABLE compatibility_sentinel (value TEXT NOT NULL)');
    db.execute("INSERT INTO compatibility_sentinel(value) VALUES ('preserve')");
    final futureVersion = AppDb.currentSchemaVersion + 1;
    db.raw.userVersion = futureVersion;
    db.close();

    expect(() => AppDb.open(path), throwsA(isA<StateError>()));

    final verify = sqlite3.sqlite3.open(path);
    try {
      expect(verify.userVersion, futureVersion);
      expect(
        verify.select('SELECT value FROM compatibility_sentinel').single['value'],
        'preserve',
      );
    } finally {
      verify.close();
      await dir.delete(recursive: true);
    }
  });

  test('full integrity check includes foreign-key violations', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_foreign_key_integrity');
    final db = AppDb.open('${dir.path}/shop.db');
    try {
      expect(db.integrity(full: true), 'ok');
      db.raw.execute('PRAGMA foreign_keys = OFF');
      final now = DateTime.utc(2026, 12, 10).toIso8601String();
      db.execute(
        'INSERT INTO users(id, branch_id, name, username, password_hash, role, created_at, updated_at) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
        ['orphan-user', 'missing-branch', 'Orphan', 'orphan-user', 'test-hash', 'owner', now, now],
      );
      expect(db.integrity(full: true), contains('foreign_key_check:'));
    } finally {
      db.close();
      await dir.delete(recursive: true);
    }
  });
}
