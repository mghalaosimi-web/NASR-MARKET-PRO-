import 'dart:io';

import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inventory and accounting schema v27 creates inventory workflows, refund and idempotency tables, and control accounts', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_inventory_schema');
    final db = AppDb.open('${dir.path}/inventory.db');
    try {
      expect(db.raw.userVersion, 27);
      expect(db.selectOne("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'inventory_count_batch_items'")!['name'], 'inventory_count_batch_items');
      expect(db.selectOne("SELECT code FROM accounts WHERE code = '1300'")!['code'], '1300');
      expect(db.selectOne("SELECT allow_posting FROM accounts WHERE code = '1000'")!['allow_posting'], 0);
      expect(db.selectOne('SELECT COUNT(*) AS n FROM warehouses')!['n'], 1);
      expect(db.selectOne("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'sale_returns'")!['name'], 'sale_returns');
      expect(db.selectOne("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'sale_return_items'")!['name'], 'sale_return_items');
      expect(
        db.selectOne("SELECT code FROM warehouses WHERE is_default = 1")!['code'],
        'MAIN',
      );

      final productId = 'schema-product';
      final now = DateTime.utc(2026, 1, 1).toIso8601String();
      db.execute(
        'INSERT INTO products(id, name, cost_cents, price_cents, qty, qty_milli, created_at, updated_at) '
        'VALUES(?, ?, 100, 200, 5, 5000, ?, ?)',
        [productId, 'اختبار وحدات', now, now],
      );
      db.execute(
        'INSERT INTO product_units(id, product_id, name, dimension, factor_milli, barcode, is_base, created_at, updated_at) '
        'VALUES(?, ?, ?, ?, ?, ?, 1, ?, ?)',
        ['unit-base', productId, 'حبة', 'count', 1000, 'BASE-UNIT-001', now, now],
      );
      db.execute(
        'INSERT INTO product_units(id, product_id, name, dimension, factor_milli, barcode, created_at, updated_at) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
        ['unit-box', productId, 'كرتون', 'count', 24000, 'BOX-UNIT-001', now, now],
      );
      expect(
        db.selectOne('SELECT factor_milli FROM product_units WHERE id = ?', ['unit-box'])!['factor_milli'],
        24000,
      );

      db.execute(
        'INSERT INTO product_batches(id, product_id, warehouse_id, batch_number, expiry_date, received_qty_milli, qty_milli, cost_cents, created_at, updated_at) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        ['batch-1', productId, 'default-warehouse', 'LOT-001', '2027-01-01', 5000, 5000, 100, now, now],
      );
      expect(
        db.selectOne('SELECT qty_milli FROM product_batches WHERE id = ?', ['batch-1'])!['qty_milli'],
        5000,
      );
      db.execute(
        'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?)',
        ['default-warehouse', productId, 0, now],
      );
      expect(
        db.selectOne('SELECT qty_milli FROM warehouse_stock WHERE product_id = ?', [productId])!['qty_milli'],
        0,
      );
    } finally {
      db.close();
      await dir.delete(recursive: true);
    }
  });


  test('schema v19 upgrades to v27 without losing existing sales', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_schema_upgrade');
    final path = '${dir.path}/upgrade.db';
    var db = AppDb.open(path);
    final now = DateTime.utc(2026, 1, 1).toIso8601String();
    db.execute(
      'INSERT INTO sales(id, number, subtotal_cents, discount_cents, total_cents, paid_cents, returned_cents, created_at) '
      'VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
      ['legacy-sale-v19', 1, 1000, 0, 1000, 1000, 0, now],
    );
    db.execute("DELETE FROM accounts WHERE id IN ('acc-3400', 'acc-1110', 'acc-2300', 'acc-4400')");
    db.execute('DROP TABLE idempotency_requests');
    db.execute('DROP TABLE supplier_refunds');
    db.execute('DROP TABLE sale_return_items');
    db.execute('DROP TABLE sale_returns');
    db.execute('DROP TABLE inventory_count_batch_items');
    db.execute('ALTER TABLE inventory_count_items DROP COLUMN batch_tracked');
    db.execute('PRAGMA user_version = 19');
    db.close();

    db = AppDb.open(path);
    try {
      expect(db.raw.userVersion, 27);
      expect(db.selectOne('SELECT id FROM sales WHERE id = ?', ['legacy-sale-v19'])!['id'], 'legacy-sale-v19');
      expect(db.selectOne("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'sale_returns'")!['name'], 'sale_returns');
      expect(db.selectOne("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'sale_return_items'")!['name'], 'sale_return_items');
    } finally {
      db.close();
      await dir.delete(recursive: true);
    }
  });

  test('unit factors must be positive and dimensions are explicit', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_inventory_constraints');
    final db = AppDb.open('${dir.path}/inventory.db');
    try {
      final now = DateTime.utc(2026, 1, 1).toIso8601String();
      db.execute(
        'INSERT INTO products(id, name, created_at, updated_at) VALUES(?, ?, ?, ?)',
        ['p', 'منتج', now, now],
      );
      expect(
        () => db.execute(
          'INSERT INTO product_units(id, product_id, name, dimension, factor_milli, created_at, updated_at) '
          'VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['bad-factor', 'p', 'صفر', 'count', 0, now, now],
        ),
        throwsA(anything),
      );
      expect(
        () => db.execute(
          'INSERT INTO product_units(id, product_id, name, dimension, factor_milli, created_at, updated_at) '
          'VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['bad-dimension', 'p', 'كثافة غير معروفة', 'mass-to-volume', 1000, now, now],
        ),
        throwsA(anything),
      );
    } finally {
      db.close();
      await dir.delete(recursive: true);
    }
  });
}
