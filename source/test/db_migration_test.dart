import 'dart:io';

import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:flutter_test/flutter_test.dart';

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


}
