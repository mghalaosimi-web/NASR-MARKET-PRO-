import 'dart:io';

import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

void main() {
  test('current database reopens without altering stored phone records', () async {
    final dir = await Directory.systemTemp.createTemp('abdulmalik_db_migration');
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

    db.close();
    await dir.delete(recursive: true);
  });
  test('v19 aggregate sale returns migrate to explicit legacy return documents without inventing tender metadata', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_legacy_returns');
    final path = '${dir.path}/legacy.db';
    var db = AppDb.open(path);
    final now = DateTime.utc(2025, 6, 1).toIso8601String();

    db.execute(
      'INSERT INTO sales(id, number, subtotal_cents, discount_cents, total_cents, paid_cents, returned_cents, created_at) '
      'VALUES(?, ?, ?, 0, ?, ?, ?, ?)',
      ['legacy-sale-1', 1, 1000, 1000, 1000, 500, now],
    );
    db.execute(
      'INSERT INTO sale_items(id, sale_id, product_id, name, qty, unit_price_cents, cost_cents, returned_qty, '
      'qty_milli, base_qty_milli, returned_qty_milli, returned_base_qty_milli, returned_batch_allocations) '
      "VALUES('legacy-item-1', 'legacy-sale-1', NULL, 'صنف قديم', 2, 500, 200, 1, 2000, 2000, 1000, 1000, '[]')",
    );

    // Simulate a real v19 file: v20+ objects do not exist and user_version is 19.
    db.execute("DELETE FROM accounts WHERE id IN ('acc-3400', 'acc-1110', 'acc-2300', 'acc-4400')");
    db.raw.execute('DROP TABLE supplier_refunds');
    db.raw.execute('DROP TABLE idempotency_requests');
    db.raw.execute('DROP TABLE sale_return_items');
    db.raw.execute('DROP TABLE sale_returns');
    db.raw.execute('DROP TABLE inventory_count_batch_items');
    db.raw.execute('ALTER TABLE inventory_count_items DROP COLUMN batch_tracked');
    db.raw.userVersion = 19;
    db.close();

    db = AppDb.open(path);
    final header = db.selectOne("SELECT * FROM sale_returns WHERE sale_id = 'legacy-sale-1'");
    expect(header, isNotNull);
    expect(header!['total_cents'], 500);
    expect(header['cash_back_cents'], 0);
    expect(header['payment_method'], 'legacy_unknown');
    expect(header['note'].toString(), contains('لا تتوفر تفاصيل'));
    final line = db.selectOne("SELECT * FROM sale_return_items WHERE sale_return_id = ?", [header['id']]);
    expect(line, isNotNull);
    expect(line!['quantity_milli'], 1000);
    expect(line['base_quantity_milli'], 1000);

    db.close();
    db = AppDb.open(path);
    expect(db.select("SELECT id FROM sale_returns WHERE sale_id = 'legacy-sale-1'").length, 1);
    db.close();
    await dir.delete(recursive: true);
  });


  test('v25 upgrades historical repair payments and delivery into balanced double-entry journals', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_repair_ledger_backfill');
    final path = '${dir.path}/repair.db';
    var db = AppDb.open(path);
    final now = DateTime.utc(2026, 2, 1).toIso8601String();
    db.execute(
      'INSERT INTO customers(id, name, phone, phone_norm, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?)',
      ['legacy-repair-customer', 'عميل صيانة قديم', '0500000000', '0500000000', now, now],
    );
    db.execute(
      'INSERT INTO tickets(id, number, customer_id, brand, model, status, pickup_pin, public_token, created_at, updated_at, final_cents, delivered_at) '
      "VALUES('legacy-repair-ticket', 1, 'legacy-repair-customer', 'Samsung', 'A55', 'delivered', '1234', 'legacy-repair-token', ?, ?, 10000, '2026-02-01T11:00:00.000Z')",
      [now, now],
    );
    db.execute(
      'INSERT INTO payments(id, ticket_id, amount_cents, method, kind, created_at) VALUES(?, ?, ?, ?, ?, ?)',
      ['legacy-repair-deposit', 'legacy-repair-ticket', 4000, 'cash', 'deposit', '2026-02-01T10:00:00.000Z'],
    );
    db.execute(
      'INSERT INTO payments(id, ticket_id, amount_cents, method, kind, created_at) VALUES(?, ?, ?, ?, ?, ?)',
      ['legacy-repair-late-payment', 'legacy-repair-ticket', 2000, 'instapay', 'payment', '2026-02-01T12:00:00.000Z'],
    );
    db.execute(
      'INSERT INTO payments(id, ticket_id, amount_cents, method, kind, created_at) VALUES(?, ?, ?, ?, ?, ?)',
      ['legacy-repair-refund', 'legacy-repair-ticket', -500, 'cash', 'refund', '2026-02-01T13:00:00.000Z'],
    );

    db.execute("DELETE FROM accounts WHERE id IN ('acc-2300', 'acc-4400')");
    db.raw.execute('DROP TABLE inventory_count_batch_items');
    db.raw.execute('ALTER TABLE inventory_count_items DROP COLUMN batch_tracked');
    db.raw.userVersion = 25;
    db.close();

    db = AppDb.open(path);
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
