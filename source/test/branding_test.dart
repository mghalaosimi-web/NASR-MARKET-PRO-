import 'package:abdulmalik_erp/src/core/branding.dart';
import 'package:abdulmalik_erp/src/core/theme.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:io';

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
