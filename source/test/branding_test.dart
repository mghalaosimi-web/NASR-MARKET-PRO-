import 'package:abdulmalik_erp/src/core/branding.dart';
import 'package:abdulmalik_erp/src/core/theme.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('branding defaults are versioned and safe for legacy shop responses', () {
    final brand = CustomerBrand.fromJson(const {});
    expect(brand.schemaVersion, 1);
    expect(brand.displayName, isEmpty);
    expect(brand.primaryColor, '#1B4FD8');
  });

  test('legacy branding without a schema version remains compatible', () {
    final brand = CustomerBrand.fromJson(const {
      'displayName': 'متجر قديم',
    });
    expect(brand.schemaVersion, 1);
    expect(brand.displayName, 'متجر قديم');
  });

  test('unsupported explicit branding schema falls back safely', () {
    final brand = CustomerBrand.fromJson(const {
      'schemaVersion': 2,
      'displayName': 'Future Store',
      'primaryColor': '#123456',
    });
    expect(brand.schemaVersion, 1);
    expect(brand.displayName, isEmpty);
    expect(brand.primaryColor, '#1B4FD8');
  });

  test('effective customer name falls back to legacy shop name', () {
    expect(const CustomerBrand().effectiveDisplayName('Legacy Shop'), 'Legacy Shop');
    expect(
      const CustomerBrand(displayName: '  New Brand  ')
          .effectiveDisplayName('Legacy Shop'),
      '  New Brand  ',
    );
  });

  test('branding round trips without changing product or license identity', () {
    const productBefore = ProductIdentity.name;
    const license = LicenseIdentity(licenseId: 'license-123', boundDevice: 'DEVICE-1');
    final brand = CustomerBrand.fromJson(const CustomerBrand(
      displayName: 'متجر تجريبي',
      tagline: 'جودة يومية',
      receiptFooter: 'شكراً لثقتكم',
      primaryColor: '#123456',
      accentColor: '#ABCDEF',
    ).toJson());
    expect(brand.displayName, 'متجر تجريبي');
    expect(ProductIdentity.name, productBefore);
    expect(license.licenseId, 'license-123');
    expect(license.boundDevice, 'DEVICE-1');
  });

  test('branding persists through existing settings without schema or sales changes', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_branding');
    final db = AppDb.open('${dir.path}/shop.db');
    final versionBefore = db.raw.userVersion;
    final salesBefore = db.selectOne('SELECT COUNT(*) AS c FROM sales')!['c'];
    db.setSetting('customer_branding_v1', jsonEncode(const CustomerBrand(displayName: 'Demo Store').toJson()));
    final stored = CustomerBrand.fromJson(jsonDecode(db.setting('customer_branding_v1')!) as Map<String, dynamic>);
    expect(stored.displayName, 'Demo Store');
    expect(db.raw.userVersion, versionBefore);
    expect(db.selectOne('SELECT COUNT(*) AS c FROM sales')!['c'], salesBefore);
    db.close();
    await dir.delete(recursive: true);
  });


  test('saving customer branding preserves complete synthetic business database snapshots', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_brand_full_snapshot');
    final db = AppDb.open('${dir.path}/shop.db');
    const now = '2026-12-07T00:00:00.000Z';

    try {
      db.transaction(() {
        db.execute(
          'INSERT INTO shop(id, name, created_at) VALUES(?, ?, ?)',
          ['shop-synthetic', 'متجر اختبار', now],
        );
        db.execute(
          'INSERT INTO branches(id, name, created_at) VALUES(?, ?, ?)',
          ['branch-synthetic', 'الفرع التجريبي', now],
        );
        db.execute(
          'INSERT INTO users(id, branch_id, name, username, password_hash, role, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
          ['user-synthetic', 'branch-synthetic', 'مستخدم تجريبي', 'synthetic-owner', 'not-a-real-password-hash', 'owner', now, now],
        );
        db.execute(
          'INSERT INTO sessions(token_hash, user_id, created_at, last_seen_at) VALUES(?, ?, ?, ?)',
          ['synthetic-session-hash', 'user-synthetic', now, now],
        );
        db.execute(
          'INSERT INTO customers(id, name, phone, phone_norm, whatsapp, notes, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
          ['customer-synthetic', 'عميل تجريبي', '0500000000', '0500000000', null, 'synthetic-only', now, now],
        );
        db.execute(
          'INSERT INTO tickets(id, number, customer_id, brand, model, status, pickup_pin, public_token, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          ['ticket-synthetic', 900001, 'customer-synthetic', 'Synthetic', 'Legacy Phone Fixture', 'received', '0000', 'synthetic-public-token', now, now],
        );
        db.execute(
          'INSERT INTO payments(id, ticket_id, amount_cents, method, kind, created_at) VALUES(?, ?, ?, ?, ?, ?)',
          ['ticket-payment-synthetic', 'ticket-synthetic', 125, 'cash', 'deposit', now],
        );
        db.execute(
          'INSERT INTO messages(id, ticket_id, customer_id, phone, channel, event, body, status, created_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
          ['message-synthetic', 'ticket-synthetic', 'customer-synthetic', '0500000000', 'sms', 'test', 'synthetic message', 'queued', now],
        );
        db.execute(
          'INSERT INTO products(id, name, barcode, category, cost_cents, price_cents, qty, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
          ['product-synthetic', 'منتج تجريبي', 'DEMO-BRAND-SNAPSHOT-01', 'مواد غذائية', 100, 150, 7, now, now],
        );
        db.execute(
          'INSERT INTO suppliers(id, name, phone, created_at, updated_at) VALUES(?, ?, ?, ?, ?)',
          ['supplier-synthetic', 'مورد تجريبي', '0500000001', now, now],
        );
        db.execute(
          'INSERT INTO register_sessions(id, opened_at, opening_cash_cents) VALUES(?, ?, ?)',
          ['register-synthetic', now, 1000],
        );
        db.execute(
          'INSERT INTO sales(id, number, customer_id, session_id, subtotal_cents, discount_cents, total_cents, paid_cents, created_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
          ['sale-synthetic', 900001, 'customer-synthetic', 'register-synthetic', 300, 0, 300, 300, now],
        );
        db.execute(
          'INSERT INTO sale_items(id, sale_id, product_id, name, qty, unit_price_cents, cost_cents) VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['sale-item-synthetic', 'sale-synthetic', 'product-synthetic', 'منتج تجريبي', 2, 150, 100],
        );
        db.execute(
          'INSERT INTO stock_moves(product_id, qty_change, qty_after, reason, ref_type, ref_id, created_at) VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['product-synthetic', -2, 5, 'sale', 'sale', 'sale-synthetic', now],
        );
        db.execute(
          'INSERT INTO cash_moves(id, session_id, type, amount_cents, method, ref_type, ref_id, created_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
          ['cash-move-synthetic', 'register-synthetic', 'sale', 300, 'cash', 'sale', 'sale-synthetic', now],
        );
        db.execute(
          'INSERT INTO customer_payments(id, customer_id, amount_cents, method, created_at) VALUES(?, ?, ?, ?, ?)',
          ['customer-payment-synthetic', 'customer-synthetic', 50, 'cash', now],
        );
        db.execute(
          'INSERT INTO purchases(id, number, supplier_id, total_cents, paid_cents, created_at) VALUES(?, ?, ?, ?, ?, ?)',
          ['purchase-synthetic', 900001, 'supplier-synthetic', 200, 100, now],
        );
        db.execute(
          'INSERT INTO purchase_items(id, purchase_id, product_id, name, qty, unit_cost_cents) VALUES(?, ?, ?, ?, ?, ?)',
          ['purchase-item-synthetic', 'purchase-synthetic', 'product-synthetic', 'منتج تجريبي', 2, 100],
        );
        db.execute(
          'INSERT INTO supplier_payments(id, supplier_id, amount_cents, method, created_at) VALUES(?, ?, ?, ?, ?)',
          ['supplier-payment-synthetic', 'supplier-synthetic', 100, 'cash', now],
        );
        db.execute(
          'INSERT INTO sale_returns(id, return_no, sale_id, total_cents, cash_back_cents, payment_method, created_at) VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['sale-return-synthetic', 900001, 'sale-synthetic', 150, 150, 'cash', now],
        );
        db.execute(
          'INSERT INTO sale_return_items(id, sale_return_id, sale_item_id, product_id, quantity_milli, base_quantity_milli, unit_price_cents, cost_cents) VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
          ['sale-return-item-synthetic', 'sale-return-synthetic', 'sale-item-synthetic', 'product-synthetic', 1000, 1000, 150, 100],
        );
        db.execute(
          'INSERT INTO purchase_returns(id, return_no, purchase_id, supplier_id, total_cents, created_at) VALUES(?, ?, ?, ?, ?, ?)',
          ['purchase-return-synthetic', 900001, 'purchase-synthetic', 'supplier-synthetic', 100, now],
        );
        db.execute(
          'INSERT INTO purchase_return_items(id, purchase_return_id, purchase_item_id, product_id, quantity_milli, base_quantity_milli, unit_cost_cents, base_unit_cost_cents) VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
          ['purchase-return-item-synthetic', 'purchase-return-synthetic', 'purchase-item-synthetic', 'product-synthetic', 1000, 1000, 100, 100],
        );
        db.execute(
          'INSERT INTO journal_entries(id, entry_no, entry_date, description, source_type, source_id, created_at) VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['journal-synthetic', 900001, now, 'Synthetic balanced entry', 'synthetic_test', 'synthetic-source', now],
        );
        db.execute(
          'INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents) VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['journal-line-debit-synthetic', 'journal-synthetic', 1, 'acc-1100', 'Synthetic cash debit', 300, 0],
        );
        db.execute(
          'INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents) VALUES(?, ?, ?, ?, ?, ?, ?)',
          ['journal-line-credit-synthetic', 'journal-synthetic', 2, 'acc-4100', 'Synthetic sales credit', 0, 300],
        );
        db.execute(
          'INSERT INTO audit_log(user_id, action, entity, entity_id, details, created_at) VALUES(?, ?, ?, ?, ?, ?)',
          ['user-synthetic', 'synthetic_test', 'sale', 'sale-synthetic', 'fixture only', now],
        );
        db.setSetting('existing_synthetic_setting', 'must-remain-unchanged');
      });

      Object? stableValue(Object? value) {
        if (value is Uint8List) return 'blob:${base64.encode(value)}';
        return value;
      }

      Map<String, List<String>> businessSnapshot() {
        final tables = db.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name != 'settings' ORDER BY name",
        );
        final snapshot = <String, List<String>>{};
        for (final tableRow in tables) {
          final table = tableRow['name'] as String;
          final escaped = table.replaceAll('"', '""');
          final rows = db.select('SELECT * FROM "$escaped"');
          final serialized = rows.map((row) {
            final keys = row.keys.toList()..sort();
            return jsonEncode({for (final key in keys) key: stableValue(row[key])});
          }).toList()..sort();
          snapshot[table] = serialized;
        }
        return snapshot;
      }

      final beforeVersion = db.raw.userVersion;
      final beforeSchema = db.select(
        "SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name",
      );
      final beforeBusiness = businessSnapshot();
      final beforeSettings = db.select(
        "SELECT key, value FROM settings WHERE key != ? ORDER BY key",
        ['customer_branding_v1'],
      );
      final beforeIntegrity = db.integrity();

      db.setSetting(
        'customer_branding_v1',
        jsonEncode(const CustomerBrand(
          displayName: 'متجر العلامة التجريبي',
          tagline: 'بيانات اختبار فقط',
          receiptFooter: 'اختبار عدم تغيير السجلات',
        ).toJson()),
      );

      final afterBrand = CustomerBrand.fromJson(
        jsonDecode(db.setting('customer_branding_v1')!) as Map<String, dynamic>,
      );
      expect(afterBrand.displayName, 'متجر العلامة التجريبي');
      expect(db.raw.userVersion, beforeVersion);
      expect(db.select(
        "SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name",
      ), beforeSchema);
      expect(businessSnapshot(), beforeBusiness);
      expect(db.select(
        "SELECT key, value FROM settings WHERE key != ? ORDER BY key",
        ['customer_branding_v1'],
      ), beforeSettings);
      expect(db.integrity(), beforeIntegrity);
      expect(db.integrity(), 'ok');
    } finally {
      db.close();
      await dir.delete(recursive: true);
    }
  });

  test('invalid theme tokens fall back without accepting arbitrary values', () {
    final brand = CustomerBrand.fromJson(const {'primaryColor': 'red', 'accentColor': '#12'});
    expect(brand.primaryColor, '#1B4FD8');
    expect(brand.accentColor, '#FF7A1A');
  });
  test('customer theme tokens alter app theme while legacy defaults stay stable', () {
    final defaults = buildTheme(Brightness.light);
    final legacyBrand = CustomerBrand.fromJson(const {});
    final legacyTheme = buildTheme(Brightness.light, branding: legacyBrand);
    final customizedTheme = buildTheme(
      Brightness.light,
      branding: const CustomerBrand(
        primaryColor: '#123456',
        accentColor: '#ABCDEF',
      ),
    );

    expect(legacyTheme.colorScheme.primary, defaults.colorScheme.primary);
    expect(
      customizedTheme.colorScheme.primary,
      isNot(defaults.colorScheme.primary),
    );
    expect(
      buildTheme(Brightness.dark, branding: const CustomerBrand()).brightness,
      Brightness.dark,
    );
  });


  test('customer branding is isolated between independent shop databases', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_brand_isolation');
    final first = AppDb.open('${dir.path}/shop-a.db');
    final second = AppDb.open('${dir.path}/shop-b.db');
    try {
      const license = LicenseIdentity(
        licenseId: 'existing-license-A',
        boundDevice: 'DEVICE-A',
      );
      final productNameBefore = ProductIdentity.name;
      final firstVersion = first.raw.userVersion;
      final secondVersion = second.raw.userVersion;
      final firstSales = first.selectOne('SELECT COUNT(*) AS c FROM sales')!['c'];
      final secondSales = second.selectOne('SELECT COUNT(*) AS c FROM sales')!['c'];
      final firstProducts = first.selectOne('SELECT COUNT(*) AS c FROM products')!['c'];
      final secondProducts = second.selectOne('SELECT COUNT(*) AS c FROM products')!['c'];
      final firstStockMoves = first.selectOne('SELECT COUNT(*) AS c FROM stock_moves')!['c'];
      final secondStockMoves = second.selectOne('SELECT COUNT(*) AS c FROM stock_moves')!['c'];

      first.setSetting(
        'customer_branding_v1',
        jsonEncode(const CustomerBrand(displayName: 'متجر ألف').toJson()),
      );
      second.setSetting(
        'customer_branding_v1',
        jsonEncode(const CustomerBrand(displayName: 'متجر باء').toJson()),
      );

      final firstBrand = CustomerBrand.fromJson(
        jsonDecode(first.setting('customer_branding_v1')!) as Map<String, dynamic>,
      );
      final secondBrand = CustomerBrand.fromJson(
        jsonDecode(second.setting('customer_branding_v1')!) as Map<String, dynamic>,
      );

      expect(firstBrand.displayName, 'متجر ألف');
      expect(secondBrand.displayName, 'متجر باء');
      expect(firstBrand.displayName, isNot(secondBrand.displayName));
      expect(first.raw.userVersion, firstVersion);
      expect(second.raw.userVersion, secondVersion);
      expect(first.selectOne('SELECT COUNT(*) AS c FROM sales')!['c'], firstSales);
      expect(second.selectOne('SELECT COUNT(*) AS c FROM sales')!['c'], secondSales);
      expect(first.selectOne('SELECT COUNT(*) AS c FROM products')!['c'], firstProducts);
      expect(second.selectOne('SELECT COUNT(*) AS c FROM products')!['c'], secondProducts);
      expect(first.selectOne('SELECT COUNT(*) AS c FROM stock_moves')!['c'], firstStockMoves);
      expect(second.selectOne('SELECT COUNT(*) AS c FROM stock_moves')!['c'], secondStockMoves);
      expect(ProductIdentity.name, productNameBefore);
      expect(license.licenseId, 'existing-license-A');
      expect(license.boundDevice, 'DEVICE-A');
    } finally {
      first.close();
      second.close();
      await dir.delete(recursive: true);
    }
  });

}
