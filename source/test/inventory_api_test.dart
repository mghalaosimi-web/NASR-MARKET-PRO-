import 'dart:io';

import 'package:abdulmalik_erp/src/core/api_client.dart';
import 'package:abdulmalik_erp/src/server/api_server.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> expectApiError(Future<dynamic> action, int status) async {
  try {
    await action;
    fail('Expected API status $status');
  } on ApiException catch (error) {
    expect(error.status, status);
  }
}

void main() {
  late Directory dir;
  late AbdulmalikErpServer server;
  late ApiClient owner;
  late ApiClient cashier;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nasr_inventory_api');
    server = AbdulmalikErpServer(dataDir: dir.path, requestedPort: 0, cloudSync: false);
    await server.start();
    final base = 'http://127.0.0.1:${server.port}';
    owner = ApiClient(base);
    owner.token = (await owner.post('/api/setup', {
      'shopName': 'سوبر ماركت',
      'ownerName': 'المالك',
      'username': 'owner',
      'password': 'owner123',
    }))['token'] as String;
    cashier = ApiClient(base);
    cashier.token = (await cashier.post('/api/auth/login', {
      'username': 'owner',
      'password': 'owner123',
    }))['token'] as String;
  });

  tearDown(() async {
    owner.close();
    cashier.close();
    await server.stop();
    await dir.delete(recursive: true);
  });

  Future<Map<String, dynamic>> createProduct(String name) async =>
      (await owner.post('/api/products', {
        'name': name,
        'category': 'مواد غذائية',
        'costCents': 1000,
        'priceCents': 1500,
        'qty': 0,
      }))['product'] as Map<String, dynamic>;

  test('product supports base and package units with product-specific conversion', () async {
    final product = await createProduct('بسكويت');
    final id = product['id'] as String;

    final base = (await owner.post('/api/products/$id/units', {
      'name': 'حبة',
      'dimension': 'count',
      'isBase': true,
      'barcode': 'BASE-COOKIE-001',
    }))['unit'] as Map<String, dynamic>;
    expect(base['isBase'], true);
    expect(base['factorMilli'], 1000);

    final carton = (await owner.post('/api/products/$id/units', {
      'name': 'كرتون',
      'dimension': 'count',
      'factorMilli': 288000,
      'barcode': 'CARTON-COOKIE-001',
      'priceCents': 24000,
    }))['unit'] as Map<String, dynamic>;
    expect(carton['factorMilli'], 288000);
    expect(carton['priceCents'], 24000);

    final units = await owner.get('/api/products/$id/units');
    expect((units['units'] as List).length, 2);
  });

  test('product creation rolls back when audit insert fails', () async {
    server.db.execute('''
      CREATE TRIGGER reject_product_create_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'product.create'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/products', {
      'name': 'صنف اختبار تراجع إنشاء الصنف',
      'category': 'اختبار',
      'costCents': 100,
      'priceCents': 200,
      'qty': 0,
    }), 500);

    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM products WHERE name = 'صنف اختبار تراجع إنشاء الصنف'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'product.create'")!['c'], 0);
  });

  test('stock adjustment rolls back inventory and outbox when audit insert fails', () async {
    final product = await createProduct('صنف اختبار تراجع التسوية');
    final productId = product['id'] as String;
    server.db.execute('''
      CREATE TRIGGER reject_product_adjust_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'product.adjust'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/products/$productId/adjust', {
      'qtyChangeMilli': 1500,
      'reason': 'purchase',
    }), 500);

    expect(server.db.selectOne('SELECT qty_milli FROM products WHERE id = ?', [productId])!['qty_milli'], 0);
    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM stock_moves WHERE product_id = ?', [productId])!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'inventory.adjusted'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'product.adjust'")!['c'], 0);
  });

  test('warehouse creation rolls back when audit insert fails', () async {
    server.db.execute('''
      CREATE TRIGGER reject_warehouse_create_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'warehouse.create'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/warehouses', {
      'name': 'مستودع اختبار التدقيق',
      'code': 'AUDIT-01',
    }), 500);

    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM warehouses WHERE code = 'AUDIT-01'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'warehouse.create'")!['c'], 0);
  });

  test('account creation rolls back when audit insert fails', () async {
    server.db.execute('''
      CREATE TRIGGER reject_account_create_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'account.create'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/accounting/accounts', {
      'code': '987654',
      'name': 'حساب اختبار التدقيق',
      'accountType': 'asset',
      'normalBalance': 'debit',
    }), 500);

    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM accounts WHERE code = '987654'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'account.create'")!['c'], 0);
  });

  test('product unit creation rolls back when audit insert fails', () async {
    final product = await createProduct('صنف اختبار وحدة وسجل تدقيق');
    final productId = product['id'] as String;
    server.db.execute('''
      CREATE TRIGGER reject_product_unit_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'product.unit.create'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/products/$productId/units', {
      'name': 'كرتون',
      'dimension': 'count',
      'factorMilli': 12000,
    }), 409);

    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM product_units WHERE product_id = ?', [productId])!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'product.unit.create'")!['c'], 0);
  });

  test('package conversion factor stays immutable after purchase and sale use', () async {
    final product = await createProduct('وحدة مستخدمة في الفواتير');
    final productId = product['id'] as String;
    await owner.post('/api/products/$productId/units', {
      'name': 'حبة',
      'dimension': 'count',
      'isBase': true,
    });
    final carton = (await owner.post('/api/products/$productId/units', {
      'name': 'كرتون 10',
      'dimension': 'count',
      'factorMilli': 10000,
      'priceCents': 2000,
    }))['unit'] as Map<String, dynamic>;

    await owner.post('/api/purchases', {
      'items': [{
        'productId': productId,
        'productUnitId': carton['id'],
        'quantityMilli': 1000,
        'unitCostCents': 1000,
      }],
      'paidCents': 1000,
      'method': 'cash',
    });
    await expectApiError(
      owner.patch('/api/products/$productId/units/${carton['id']}', {'factorMilli': 20000}),
      409,
    );

    await cashier.post('/api/sales', {
      'items': [{'productId': productId, 'productUnitId': carton['id'], 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 2000}],
    });
    await expectApiError(
      owner.patch('/api/products/$productId/units/${carton['id']}', {'factorMilli': 5000}),
      409,
    );
    final units = (await owner.get('/api/products/$productId/units'))['units'] as List;
    expect(units.singleWhere((unit) => unit['id'] == carton['id'])['factorMilli'], 10000);
  });

  test('unit conversion cannot cross dimensions without an explicit relation', () async {
    final product = await createProduct('زيت');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/units', {
      'name': 'ملليلتر',
      'dimension': 'volume',
      'isBase': true,
    });
    try {
      await owner.post('/api/products/$id/units', {
        'name': 'كيلوجرام',
        'dimension': 'mass',
        'factorMilli': 1000,
      });
      fail('Expected incompatible dimension to be rejected');
    } on ApiException catch (e) {
      expect(e.status, 400);
    }
  });

  test('non-stock products cannot create or retain batch inventory', () async {
    await expectApiError(
      owner.post('/api/products', {
        'name': 'خدمة بلا مخزون',
        'category': 'خدمات',
        'costCents': 0,
        'priceCents': 500,
        'qty': 2,
        'trackStock': false,
      }),
      400,
    );

    final service = (await owner.post('/api/products', {
      'name': 'خدمة غير مخزنية',
      'category': 'خدمات',
      'costCents': 0,
      'priceCents': 500,
      'qty': 0,
      'trackStock': false,
    }))['product'] as Map<String, dynamic>;
    await expectApiError(
      owner.post('/api/products/${service['id']}/batches', {
        'batchNumber': 'SERVICE-LOT-01',
        'quantityMilli': 1000,
        'costCents': 0,
      }),
      409,
    );
    await expectApiError(
      owner.post('/api/products/${service['id']}/adjust', {
        'qtyChangeMilli': 1000,
        'reason': 'purchase',
      }),
      409,
    );
    await expectApiError(
      owner.post('/api/purchases', {
        'items': [{'productId': service['id'], 'qty': 1, 'unitCostCents': 100}],
        'paidCents': 100,
        'method': 'cash',
      }),
      409,
    );

    final tracked = await createProduct('صنف له سجل دفعات');
    final trackedId = tracked['id'] as String;
    await owner.post('/api/products/$trackedId/batches', {
      'batchNumber': 'TRACKED-LOT-01',
      'quantityMilli': 1000,
      'costCents': 500,
    });
    await expectApiError(
      owner.patch('/api/products/$trackedId', {'trackStock': false}),
      409,
    );
    final stored = (await owner.get('/api/products', query: {'q': 'صنف له سجل دفعات'}))['products'] as List;
    expect(stored.single['trackStock'], true);
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('batch receipt updates product and warehouse stock and expiry report', () async {
    final product = await createProduct('سكر');
    final id = product['id'] as String;
    final result = await owner.post('/api/products/$id/batches', {
      'batchNumber': 'SUGAR-2026-01',
      'manufactureDate': '2026-10-01',
      'expiryDate': '2027-10-01',
      'quantityMilli': 12500,
      'costCents': 2500,
    });
    expect(result['batch']['qtyMilli'], 12500);

    final stored = await owner.get('/api/products', query: {'q': 'سكر'});
    final row = (stored['products'] as List).single as Map<String, dynamic>;
    expect(row['qty'], 12);
    expect(row['qtyMilli'], 12500);

    final warehouses = await owner.get('/api/warehouses');
    expect((warehouses['warehouses'] as List).length, 1);

    final expiry = await owner.get('/api/inventory/expiry', query: {'days': '365'});
    expect((expiry['batches'] as List).length, 1);
    expect((expiry['batches'] as List).single['batchNumber'], 'SUGAR-2026-01');

    final moves = await owner.get('/api/products/$id/moves');
    expect((moves['moves'] as List).single['changeMilli'], 12500);
  });

  test('batch receipt rolls back stock, journal and outbox when audit insert fails', () async {
    final product = await createProduct('صنف اختبار تراجع تدقيق الدفعة');
    final id = product['id'] as String;
    server.db.execute('''
      CREATE TRIGGER reject_batch_receipt_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'product.batch.receive'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/products/$id/batches', {
      'batchNumber': 'AUDIT-ROLLBACK-01',
      'quantityMilli': 2500,
      'costCents': 700,
    }), 409);

    expect(server.db.selectOne('SELECT qty_milli FROM products WHERE id = ?', [id])!['qty_milli'], 0);
    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM product_batches WHERE product_id = ?', [id])!['c'], 0);
    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM stock_moves WHERE product_id = ?', [id])!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'batch_receipt'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'inventory.batch.received'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'product.batch.receive'")!['c'], 0);
  });

  test('duplicate batch and invalid dates are rejected without stock changes', () async {
    final product = await createProduct('لبن');
    final id = product['id'] as String;
    final payload = {
      'batchNumber': 'MILK-01',
      'expiryDate': '2027-05-01',
      'quantityMilli': 1000,
      'costCents': 500,
    };
    await owner.post('/api/products/$id/batches', payload);
    try {
      await owner.post('/api/products/$id/batches', payload);
      fail('Expected duplicate batch conflict');
    } on ApiException catch (e) {
      expect(e.status, 409);
    }
    try {
      await owner.post('/api/products/$id/batches', {
        ...payload,
        'batchNumber': 'MILK-02',
        'expiryDate': 'not-a-date',
      });
      fail('Expected invalid date rejection');
    } on ApiException catch (e) {
      expect(e.status, 400);
    }
    final batches = await owner.get('/api/products/$id/batches');
    expect((batches['batches'] as List).length, 1);
  });
  test('sales consume earliest-expiry batches and returns restore the source batch', () async {
    final product = await createProduct('بسكويت دفعات');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'COOKIE-EARLY',
      'expiryDate': '2027-01-01',
      'quantityMilli': 2000,
      'costCents': 1000,
    });
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'COOKIE-LATE',
      'expiryDate': '2027-06-01',
      'quantityMilli': 2000,
      'costCents': 1100,
    });

    final sale = await cashier.post('/api/sales', {
      'items': [{'productId': id, 'qty': 3}],
      'payments': [{'method': 'cash', 'amountCents': 4500}],
    });
    final saleId = sale['sale']['id'] as String;
    final saleItemId = (sale['items'] as List).single['id'] as String;

    var batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    final early = batches.singleWhere((b) => b['batchNumber'] == 'COOKIE-EARLY');
    final late = batches.singleWhere((b) => b['batchNumber'] == 'COOKIE-LATE');
    expect(early['qtyMilli'], 0);
    expect(late['qtyMilli'], 1000);

    await cashier.post('/api/sales/$saleId/return', {
      'items': [{'saleItemId': saleItemId, 'qty': 1}],
      'method': 'cash',
    });
    batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.singleWhere((b) => b['batchNumber'] == 'COOKIE-EARLY')['qtyMilli'], 1000);
    expect(batches.singleWhere((b) => b['batchNumber'] == 'COOKIE-LATE')['qtyMilli'], 1000);
  });

  test('expired batches are excluded from FEFO allocation', () async {
    final product = await createProduct('منتج بدفعة منتهية');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'EXPIRED-LOT', 'expiryDate': '2026-01-01',
      'quantityMilli': 3000, 'costCents': 700,
    });
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'VALID-LOT', 'expiryDate': '2027-01-01',
      'quantityMilli': 3000, 'costCents': 800,
    });
    await cashier.post('/api/sales', {
      'items': [{'productId': id, 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 1500}],
    });
    final batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.singleWhere((b) => b['batchNumber'] == 'EXPIRED-LOT')['qtyMilli'], 3000);
    expect(batches.singleWhere((b) => b['batchNumber'] == 'VALID-LOT')['qtyMilli'], 2000);
  });

  test('POS FEFO consumes only the main warehouse until stock is transferred there', () async {
    final product = await createProduct('بيع من المستودع الرئيسي فقط');
    final id = product['id'] as String;
    final remote = (await owner.post('/api/warehouses', {
      'name': 'مستودع مخزون احتياطي',
      'code': 'RESERVE-01',
    }))['warehouse'] as Map<String, dynamic>;
    await owner.post('/api/products/$id/batches', {
      'warehouseId': remote['id'],
      'batchNumber': 'REMOTE-ONLY-LOT',
      'expiryDate': '2027-12-01',
      'quantityMilli': 3000,
      'costCents': 1000,
    });
    await expectApiError(cashier.post('/api/sales', {
      'items': [{'productId': id, 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 1500}],
    }), 409);
    var batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.single['qtyMilli'], 3000);

    await owner.post('/api/inventory/transfers', {
      'fromWarehouseId': remote['id'],
      'toWarehouseId': 'default-warehouse',
      'items': [{'productId': id, 'quantityMilli': 1000}],
    });
    await cashier.post('/api/sales', {
      'items': [{'productId': id, 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 1500}],
    });
    batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.singleWhere((b) => b['warehouseId'] == remote['id'])['qtyMilli'], 2000);
    expect(batches.singleWhere((b) => b['warehouseId'] == 'default-warehouse')['qtyMilli'], 0);
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('concurrent sales cannot oversell a batch-tracked product', () async {
    final product = await createProduct('مخزون بيع متزامن');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'CONCURRENT-SALE-LOT', 'expiryDate': '2027-12-01',
      'quantityMilli': 5000, 'costCents': 1000,
    });
    Future<bool> attemptSale() async {
      try {
        await cashier.post('/api/sales', {
          'items': [{'productId': id, 'qty': 4}],
          'payments': [{'method': 'cash', 'amountCents': 6000}],
        });
        return true;
      } on ApiException catch (error) {
        if (error.status != 409) rethrow;
        return false;
      }
    }
    final outcomes = await Future.wait([attemptSale(), attemptSale()]);
    expect(outcomes.where((success) => success).length, 1);
    final stored = (await owner.get('/api/products', query: {'q': 'مخزون بيع متزامن'}))['products'] as List;
    expect(stored.single['qtyMilli'], 1000);
    final batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.single['qtyMilli'], 1000);
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('concurrent warehouse transfers cannot overdraw source batch stock', () async {
    final product = await createProduct('تحويل متزامن');
    final id = product['id'] as String;
    final destination = (await owner.post('/api/warehouses', {
      'name': 'مستودع تحويل متزامن', 'code': 'RACE-01',
    }))['warehouse'] as Map<String, dynamic>;
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'CONCURRENT-TRANSFER-LOT', 'expiryDate': '2027-12-01',
      'quantityMilli': 5000, 'costCents': 1000,
    });
    Future<bool> attemptTransfer() async {
      try {
        await owner.post('/api/inventory/transfers', {
          'fromWarehouseId': 'default-warehouse',
          'toWarehouseId': destination['id'],
          'items': [{'productId': id, 'quantityMilli': 4000}],
        });
        return true;
      } on ApiException catch (error) {
        if (error.status != 409) rethrow;
        return false;
      }
    }
    final outcomes = await Future.wait([attemptTransfer(), attemptTransfer()]);
    expect(outcomes.where((success) => success).length, 1);
    final source = await owner.get('/api/warehouses/default-warehouse/stock');
    final target = await owner.get('/api/warehouses/${destination['id']}/stock');
    expect((source['items'] as List).single['quantityMilli'], 1000);
    expect((target['items'] as List).single['quantityMilli'], 4000);
    final batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.fold<int>(0, (sum, row) => sum + (row['qtyMilli'] as int)), 5000);
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('fractional package sales convert to base mass and fractional returns restore exact stock', () async {
    final product = await createProduct('دقيق');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/units', {
      'name': 'كيلوجرام',
      'dimension': 'mass',
      'isBase': true,
      'barcode': 'FLOUR-KG-BASE',
    });
    final sack = (await owner.post('/api/products/$id/units', {
      'name': 'شوال 50 كجم',
      'dimension': 'mass',
      'factorMilli': 50000,
      'barcode': 'FLOUR-SACK-50',
      'priceCents': 30000,
    }))['unit'] as Map<String, dynamic>;

    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'FLOUR-LOT-01',
      'expiryDate': '2027-12-01',
      'quantityMilli': 100000,
      'costCents': 500,
    });

    final sale = await cashier.post('/api/sales', {
      'items': [{'productId': id, 'productUnitId': sack['id'], 'quantityMilli': 1500}],
      'payments': [{'method': 'cash', 'amountCents': 45000}],
    });
    expect(sale['sale']['totalCents'], 45000);
    final saleId = sale['sale']['id'] as String;
    final saleItemId = (sale['items'] as List).single['id'] as String;
    expect((sale['items'] as List).single['qtyMilli'], 1500);
    expect((sale['items'] as List).single['baseQtyMilli'], 75000);

    var stored = await owner.get('/api/products', query: {'q': 'دقيق'});
    expect((stored['products'] as List).single['qtyMilli'], 25000);

    await cashier.post('/api/sales/$saleId/return', {
      'items': [{'saleItemId': saleItemId, 'quantityMilli': 500}],
      'method': 'cash',
    });
    stored = await owner.get('/api/products', query: {'q': 'دقيق'});
    expect((stored['products'] as List).single['qtyMilli'], 50000);
    final batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.single['qtyMilli'], 50000);

    final trial = await owner.get('/api/accounting/trial-balance');
    expect(trial['balanced'], true);
    expect(trial['totalDebitCents'], trial['totalCreditCents']);
  });

  test('quarantined batches cannot be sold and disposal posts balanced write-off', () async {
    final product = await createProduct('منتج تالف');
    final id = product['id'] as String;
    final receiptPayload = {
      'batchNumber': 'DAMAGED-LOT-01',
      'expiryDate': '2027-12-01',
      'quantityMilli': 5000,
      'costCents': 800,
      'idempotencyKey': 'batch-receive-key-001',
    };
    final received = await owner.post('/api/products/$id/batches', receiptPayload);
    final receiptReplay = await owner.post('/api/products/$id/batches', receiptPayload);
    expect(receiptReplay['batch']['id'], received['batch']['id']);
    await expectApiError(
      owner.post('/api/products/$id/batches', {...receiptPayload, 'quantityMilli': 4000}),
      409,
    );
    final batchId = received['batch']['id'] as String;

    await expectApiError(
      owner.post('/api/products/$id/batches/$batchId/status', {'status': 'closed'}),
      409,
    );
    final afterRejectedClose = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    final stillActive = afterRejectedClose.cast<Map<String, dynamic>>()
        .singleWhere((batch) => batch['id'] == batchId);
    expect(stillActive['status'], 'active');
    expect(stillActive['qtyMilli'], 5000);

    await owner.post('/api/products/$id/batches/$batchId/status', {'status': 'quarantined'});
    try {
      await cashier.post('/api/sales', {
        'items': [{'productId': id, 'qty': 1}],
        'payments': [{'method': 'cash', 'amountCents': 1500}],
      });
      fail('Quarantined inventory must not be sold');
    } on ApiException catch (e) {
      expect(e.status, 409);
    }

    await owner.post('/api/products/$id/batches/$batchId/status', {'status': 'active'});
    final disposalPayload = {
      'quantityMilli': 2000,
      'reason': 'damage',
      'note': 'عبوات تالفة',
      'idempotencyKey': 'batch-dispose-key-001',
    };
    final disposed = await owner.post('/api/products/$id/batches/$batchId/dispose', disposalPayload);
    final disposalReplay = await owner.post('/api/products/$id/batches/$batchId/dispose', disposalPayload);
    expect(disposalReplay['disposedCostCents'], disposed['disposedCostCents']);
    await expectApiError(
      owner.post('/api/products/$id/batches/$batchId/dispose', {...disposalPayload, 'quantityMilli': 1000}),
      409,
    );
    expect(disposed['disposedCostCents'], 1600);
    final stored = await owner.get('/api/products', query: {'q': 'منتج تالف'});
    expect((stored['products'] as List).single['qtyMilli'], 3000);

    final journal = await owner.get('/api/accounting/journal');
    final disposalEntry = (journal['entries'] as List).singleWhere((e) => e['sourceType'] == 'inventory_disposal');
    expect(disposalEntry['debitCents'], 1600);
    expect(disposalEntry['creditCents'], 1600);
  });

  test('purchase receipt recalculates weighted-average base unit cost', () async {
    final product = (await owner.post('/api/products', {
      'name': 'متوسط تكلفة',
      'category': 'مواد غذائية',
      'costCents': 1000,
      'priceCents': 2000,
      'qty': 10,
    }))['product'] as Map<String, dynamic>;
    await owner.post('/api/purchases', {
      'items': [{'productId': product['id'], 'qty': 10, 'unitCostCents': 2000}],
      'paidCents': 20000,
      'method': 'cash',
    });
    final stored = await owner.get('/api/products', query: {'q': 'متوسط تكلفة'});
    expect((stored['products'] as List).single['costCents'], 1500);
    expect((stored['products'] as List).single['qtyMilli'], 20000);
  });

  test('purchase by package converts fractional quantity and unit cost to base units', () async {
    final product = await createProduct('أرز');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/units', {
      'name': 'كيلوجرام',
      'dimension': 'mass',
      'isBase': true,
    });
    final sack = (await owner.post('/api/products/$id/units', {
      'name': 'شوال 25 كجم',
      'dimension': 'mass',
      'factorMilli': 25000,
    }))['unit'] as Map<String, dynamic>;

    final purchase = await owner.post('/api/purchases', {
      'items': [{
        'productId': id,
        'productUnitId': sack['id'],
        'quantityMilli': 1500,
        'unitCostCents': 12500,
      }],
      'paidCents': 18750,
      'method': 'cash',
    });
    expect(purchase['purchase']['totalCents'], 18750);
    final stored = await owner.get('/api/products', query: {'q': 'أرز'});
    final row = (stored['products'] as List).single;
    expect(row['qtyMilli'], 37500);
    expect(row['costCents'], 500);
  });

  test('purchase receipt creates traceable batch with expiry and converted package stock', () async {
    final product = await createProduct('مكرونة');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/units', {
      'name': 'حبة',
      'dimension': 'count',
      'isBase': true,
    });
    final carton = (await owner.post('/api/products/$id/units', {
      'name': 'كرتون 10',
      'dimension': 'count',
      'factorMilli': 10000,
      'priceCents': 15000,
    }))['unit'] as Map<String, dynamic>;

    final purchase = await owner.post('/api/purchases', {
      'items': [{
        'productId': id,
        'productUnitId': carton['id'],
        'quantityMilli': 2000,
        'unitCostCents': 10000,
        'batchNumber': 'PASTA-LOT-01',
        'manufactureDate': '2026-11-01',
        'expiryDate': '2027-11-01',
      }],
      'paidCents': 20000,
      'method': 'cash',
    });
    final purchaseDetail = await owner.get('/api/purchases/${purchase['purchase']['id']}');
    expect((purchaseDetail['items'] as List).single['batchId'], isNotNull);
    final batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.single['batchNumber'], 'PASTA-LOT-01');
    expect(batches.single['qtyMilli'], 20000);
    final stored = await owner.get('/api/products', query: {'q': 'مكرونة'});
    expect((stored['products'] as List).single['qtyMilli'], 20000);
  });

  test('batch-tracked products require a batch number on every purchase receipt', () async {
    final product = await createProduct('مخزون يتتبع التشغيلة');
    final productId = product['id'] as String;
    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'TRACKED-PURCHASE-01',
      'quantityMilli': 5000,
      'costCents': 700,
    });

    await expectApiError(
      owner.post('/api/purchases', {
        'items': [{'productId': productId, 'qty': 1, 'unitCostCents': 700}],
        'paidCents': 700,
        'method': 'cash',
      }),
      409,
    );
    final stored = (await owner.get('/api/products', query: {'q': 'مخزون يتتبع التشغيلة'}))['products'] as List;
    expect(stored.single['qtyMilli'], 5000);
    expect((await owner.get('/api/purchases'))['purchases'], isEmpty);
    expect((await owner.get('/api/inventory/reconciliation'))['isConsistent'], true);
  });

  test('purchase invoice cannot mix batch-tracked and aggregate lines for one product', () async {
    final product = await createProduct('فاتورة مختلطة التشغيلات');
    final productId = product['id'] as String;
    await expectApiError(
      owner.post('/api/purchases', {
        'items': [
          {
            'productId': productId,
            'qty': 1,
            'unitCostCents': 500,
            'batchNumber': 'MIXED-LOT-01',
          },
          {
            'productId': productId,
            'qty': 1,
            'unitCostCents': 500,
          },
        ],
        'paidCents': 1000,
        'method': 'cash',
      }),
      409,
    );
    final stored = (await owner.get('/api/products', query: {'q': 'فاتورة مختلطة التشغيلات'}))['products'] as List;
    expect(stored.single['qtyMilli'], 0);
    expect((await owner.get('/api/products/$productId/batches'))['batches'], isEmpty);
    expect((await owner.get('/api/purchases'))['purchases'], isEmpty);
    expect((await owner.get('/api/inventory/reconciliation'))['isConsistent'], true);
  });

  test('repeated purchase receipt merges the same lot without duplicating it', () async {
    final product = await createProduct('استلام نفس التشغيلة');
    final productId = product['id'] as String;
    final first = await owner.post('/api/purchases', {
      'items': [{
        'productId': productId,
        'quantityMilli': 2000,
        'unitCostCents': 500,
        'batchNumber': 'RICE-LOT-01',
        'manufactureDate': '2026-01-01',
        'expiryDate': '2027-12-01',
      }],
      'paidCents': 1000,
      'method': 'cash',
    });
    final second = await owner.post('/api/purchases', {
      'items': [{
        'productId': productId,
        'quantityMilli': 3000,
        'unitCostCents': 500,
        'batchNumber': 'RICE-LOT-01',
        'manufactureDate': '2026-01-01',
        'expiryDate': '2027-12-01',
      }],
      'paidCents': 1500,
      'method': 'cash',
    });

    final firstDetail = await owner.get('/api/purchases/${first['purchase']['id']}');
    final secondDetail = await owner.get('/api/purchases/${second['purchase']['id']}');
    final firstBatchId = (firstDetail['items'] as List).single['batchId'];
    final secondBatchId = (secondDetail['items'] as List).single['batchId'];
    expect(secondBatchId, firstBatchId);

    final batches = (await owner.get('/api/products/$productId/batches'))['batches'] as List;
    expect(batches.length, 1);
    expect(batches.single['qtyMilli'], 5000);
    expect(batches.single['receivedQtyMilli'], 5000);
    final stored = (await owner.get('/api/products', query: {'q': 'استلام نفس التشغيلة'}))['products'] as List;
    expect(stored.single['qtyMilli'], 5000);
    expect((await owner.get('/api/inventory/reconciliation'))['isConsistent'], true);
  });

  test('purchase receipt rejects conflicting metadata for an existing lot atomically', () async {
    final product = await createProduct('تشغيلة بيانات متعارضة');
    final productId = product['id'] as String;
    await owner.post('/api/purchases', {
      'items': [{
        'productId': productId,
        'quantityMilli': 2000,
        'unitCostCents': 500,
        'batchNumber': 'CONFLICT-LOT-01',
        'manufactureDate': '2026-01-01',
        'expiryDate': '2027-12-01',
      }],
      'paidCents': 1000,
      'method': 'cash',
    });

    await expectApiError(
      owner.post('/api/purchases', {
        'items': [{
          'productId': productId,
          'quantityMilli': 1000,
          'unitCostCents': 500,
          'batchNumber': 'CONFLICT-LOT-01',
          'manufactureDate': '2026-02-01',
          'expiryDate': '2027-12-01',
        }],
        'paidCents': 500,
        'method': 'cash',
      }),
      409,
    );
    final batches = (await owner.get('/api/products/$productId/batches'))['batches'] as List;
    expect(batches.length, 1);
    expect(batches.single['qtyMilli'], 2000);
    final purchases = (await owner.get('/api/purchases'))['purchases'] as List;
    expect(purchases.length, 1);
    final stored = (await owner.get('/api/products', query: {'q': 'تشغيلة بيانات متعارضة'}))['products'] as List;
    expect(stored.single['qtyMilli'], 2000);
    expect((await owner.get('/api/inventory/reconciliation'))['isConsistent'], true);
  });

  test('fractional stock adjustment updates ledger and balanced write-off journal', () async {
    final product = (await owner.post('/api/products', {
      'name': 'جرد دقيق',
      'category': 'مواد غذائية',
      'costCents': 500,
      'priceCents': 1000,
      'qty': 10,
    }))['product'] as Map<String, dynamic>;
    await owner.post('/api/products/${product['id']}/adjust', {
      'qtyChangeMilli': -1500,
      'reason': 'damaged',
      'note': 'تالف أثناء الجرد',
    });
    final stored = await owner.get('/api/products', query: {'q': 'جرد دقيق'});
    expect((stored['products'] as List).single['qtyMilli'], 8500);
    final moves = await owner.get('/api/products/${product['id']}/moves');
    expect((moves['moves'] as List).first['changeMilli'], -1500);
    final journal = await owner.get('/api/accounting/journal');
    final adjustment = (journal['entries'] as List).singleWhere((e) => e['sourceType'] == 'inventory_adjustment');
    expect(adjustment['debitCents'], 750);
    expect(adjustment['creditCents'], 750);
  });

  test('warehouse transfer moves non-batch stock without changing global quantity', () async {
    final product = (await owner.post('/api/products', {
      'name': 'تحويل مستودع',
      'category': 'مواد غذائية',
      'costCents': 1000,
      'priceCents': 1500,
      'qty': 10,
    }))['product'] as Map<String, dynamic>;
    final warehouse = (await owner.post('/api/warehouses', {
      'name': 'مستودع فرعي',
      'code': 'BRANCH-01',
    }))['warehouse'] as Map<String, dynamic>;

    await owner.post('/api/inventory/transfers', {
      'fromWarehouseId': 'default-warehouse',
      'toWarehouseId': warehouse['id'],
      'items': [{'productId': product['id'], 'quantityMilli': 3000}],
      'note': 'تغذية المستودع الفرعي',
    });

    final stored = await owner.get('/api/products', query: {'q': 'تحويل مستودع'});
    expect((stored['products'] as List).single['qtyMilli'], 10000);
    final source = await owner.get('/api/warehouses/default-warehouse/stock');
    final destination = await owner.get('/api/warehouses/${warehouse['id']}/stock');
    expect((source['items'] as List).single['quantityMilli'], 7000);
    expect((destination['items'] as List).single['quantityMilli'], 3000);
    final transfers = await owner.get('/api/inventory/transfers');
    expect((transfers['transfers'] as List).length, 1);
  });

  test('warehouse transfer preserves batch number expiry and batch quantity', () async {
    final product = await createProduct('تحويل دفعة');
    final id = product['id'] as String;
    final warehouse = (await owner.post('/api/warehouses', {
      'name': 'مستودع تبريد',
      'code': 'COLD-01',
    }))['warehouse'] as Map<String, dynamic>;
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'COLD-LOT-01',
      'expiryDate': '2027-09-01',
      'quantityMilli': 5000,
      'costCents': 750,
    });
    final transfer = await owner.post('/api/inventory/transfers', {
      'fromWarehouseId': 'default-warehouse',
      'toWarehouseId': warehouse['id'],
      'items': [{'productId': id, 'quantityMilli': 2000}],
    });
    final transferId = transfer['transfer']['id'] as String;

    final sourceBatches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(sourceBatches.singleWhere((b) => b['warehouseId'] == 'default-warehouse')['qtyMilli'], 3000);
    expect(sourceBatches.singleWhere((b) => b['warehouseId'] == warehouse['id'])['qtyMilli'], 2000);
    final destinationStock = await owner.get('/api/warehouses/${warehouse['id']}/stock');
    expect((destinationStock['items'] as List).single['quantityMilli'], 2000);

    final ledgerRows = server.db.select(
      "SELECT warehouse_id, batch_id, qty_change_milli FROM stock_moves WHERE ref_type = 'transfer' AND ref_id = ? ORDER BY warehouse_id",
      [transferId],
    );
    expect(ledgerRows.length, 2);
    final sourceBatchId = sourceBatches.singleWhere((b) => b['warehouseId'] == 'default-warehouse')['id'];
    final destinationBatchId = sourceBatches.singleWhere((b) => b['warehouseId'] == warehouse['id'])['id'];
    expect(ledgerRows.singleWhere((row) => row['warehouse_id'] == 'default-warehouse')['batch_id'], sourceBatchId);
    expect(ledgerRows.singleWhere((row) => row['warehouse_id'] == warehouse['id'])['batch_id'], destinationBatchId);
    expect(ledgerRows.map((row) => row['qty_change_milli']).toSet(), {-2000, 2000});

    final movementApi = await owner.get('/api/products/$id/moves');
    final transferMoves = (movementApi['moves'] as List).where((move) => move['refId'] == transferId).toList();
    expect(transferMoves.length, 2);
    expect(transferMoves.every((move) => move['batchId'] != null && move['batchNumber'] == 'COLD-LOT-01'), true);
    expect(transferMoves.every((move) => move['warehouseName'] != null), true);
  });

  test('multi-batch transfer records FEFO lot movements once and remains idempotent', () async {
    final product = await createProduct('تحويل متعدد الدفعات');
    final productId = product['id'] as String;
    final warehouse = (await owner.post('/api/warehouses', {
      'name': 'مستودع متعدد الدفعات',
      'code': 'MULTI-LOT',
    }))['warehouse'] as Map<String, dynamic>;

    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'LOT-A',
      'expiryDate': '2027-01-01',
      'quantityMilli': 4000,
      'costCents': 700,
    });
    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'LOT-B',
      'expiryDate': '2027-09-01',
      'quantityMilli': 5000,
      'costCents': 750,
    });

    final payload = {
      'fromWarehouseId': 'default-warehouse',
      'toWarehouseId': warehouse['id'],
      'items': [{'productId': productId, 'quantityMilli': 6000}],
      'idempotencyKey': 'multi-lot-transfer-001',
    };
    final first = await owner.post('/api/inventory/transfers', payload);
    final replay = await owner.post('/api/inventory/transfers', payload);
    final transferId = first['transfer']['id'] as String;
    expect(replay['transfer']['id'], transferId);

    final sourceBatches = (await owner.get('/api/products/$productId/batches'))['batches'] as List;
    final destinationBatches = sourceBatches.where((batch) => batch['warehouseId'] == warehouse['id']).toList();
    expect(destinationBatches.length, 2);
    expect(destinationBatches.singleWhere((batch) => batch['batchNumber'] == 'LOT-A')['qtyMilli'], 4000);
    expect(destinationBatches.singleWhere((batch) => batch['batchNumber'] == 'LOT-B')['qtyMilli'], 2000);

    final ledger = server.db.select(
      "SELECT warehouse_id, batch_id, qty_change_milli FROM stock_moves WHERE ref_type = 'transfer' AND ref_id = ?",
      [transferId],
    );
    expect(ledger.length, 4);
    int delta(String warehouseId, String batchId) => ledger.singleWhere(
      (row) => row['warehouse_id'] == warehouseId && row['batch_id'] == batchId,
    )['qty_change_milli'] as int;
    final sourceA = sourceBatches.singleWhere((batch) => batch['warehouseId'] == 'default-warehouse' && batch['batchNumber'] == 'LOT-A');
    final sourceB = sourceBatches.singleWhere((batch) => batch['warehouseId'] == 'default-warehouse' && batch['batchNumber'] == 'LOT-B');
    final destinationA = destinationBatches.singleWhere((batch) => batch['batchNumber'] == 'LOT-A');
    final destinationB = destinationBatches.singleWhere((batch) => batch['batchNumber'] == 'LOT-B');
    expect(delta('default-warehouse', sourceA['id'] as String), -4000);
    expect(delta('default-warehouse', sourceB['id'] as String), -2000);
    expect(delta(warehouse['id'] as String, destinationA['id'] as String), 4000);
    expect(delta(warehouse['id'] as String, destinationB['id'] as String), 2000);

    final movementApi = await owner.get('/api/products/$productId/moves');
    final transferMoves = (movementApi['moves'] as List).where((move) => move['refId'] == transferId).toList();
    expect(transferMoves.length, 4);
    expect(transferMoves.map((move) => move['batchNumber']).toSet(), {'LOT-A', 'LOT-B'});
    expect(transferMoves.every((move) => move['warehouseId'] != null && move['warehouseName'] != null), true);
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('batch transfer rejects destination lot with a different manufacture date atomically', () async {
    final product = await createProduct('دفعة بتاريخ إنتاج مختلف');
    final productId = product['id'] as String;
    final warehouse = (await owner.post('/api/warehouses', {
      'name': 'مستودع الوجهة غير المتطابقة',
      'code': 'LOT-MISMATCH',
    }))['warehouse'] as Map<String, dynamic>;

    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'SAME-LOT-NO',
      'warehouseId': 'default-warehouse',
      'manufactureDate': '2026-01-01',
      'expiryDate': '2027-12-01',
      'quantityMilli': 5000,
      'costCents': 800,
    });
    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'SAME-LOT-NO',
      'warehouseId': warehouse['id'],
      'manufactureDate': '2026-02-01',
      'expiryDate': '2027-12-01',
      'quantityMilli': 1000,
      'costCents': 800,
    });

    await expectApiError(
      owner.post('/api/inventory/transfers', {
        'fromWarehouseId': 'default-warehouse',
        'toWarehouseId': warehouse['id'],
        'items': [{'productId': productId, 'quantityMilli': 1000}],
      }),
      409,
    );

    final batches = (await owner.get('/api/products/$productId/batches'))['batches'] as List;
    expect(batches.singleWhere((batch) => batch['warehouseId'] == 'default-warehouse')['qtyMilli'], 5000);
    expect(batches.singleWhere((batch) => batch['warehouseId'] == warehouse['id'])['qtyMilli'], 1000);
    expect(server.db.selectOne('SELECT COUNT(*) AS n FROM inventory_transfers')!['n'], 0);
    expect(server.db.selectOne(
      "SELECT COUNT(*) AS n FROM stock_moves WHERE ref_type = 'transfer'",
    )!['n'], 0);
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('inventory count approval posts exact stock difference and balanced journal', () async {
    final product = (await owner.post('/api/products', {
      'name': 'جرد المستودع',
      'category': 'مواد غذائية',
      'costCents': 400,
      'priceCents': 700,
      'qty': 10,
    }))['product'] as Map<String, dynamic>;
    final created = await owner.post('/api/inventory/counts', {
      'warehouseId': 'default-warehouse',
      'note': 'جرد نهاية اليوم',
    });
    final countId = created['count']['id'] as String;
    await owner.post('/api/inventory/counts/$countId/items', {
      'items': [{'productId': product['id'], 'actualQtyMilli': 8500}],
    });
    final approved = await owner.post('/api/inventory/counts/$countId/approve', {});
    expect(approved['count']['negativeAdjustmentCents'], 600);
    final stored = await owner.get('/api/products', query: {'q': 'جرد المستودع'});
    expect((stored['products'] as List).single['qtyMilli'], 8500);
    final journal = await owner.get('/api/accounting/journal');
    final countEntry = (journal['entries'] as List).singleWhere((e) => e['sourceType'] == 'inventory_count');
    expect(countEntry['debitCents'], 600);
    expect(countEntry['creditCents'], 600);

    await expectApiError(
      owner.post('/api/inventory/counts/$countId/items', {
        'items': [{'productId': product['id'], 'actualQtyMilli': 9000}],
      }),
      409,
    );
    final persistedCount = await owner.get('/api/inventory/counts/$countId');
    final persistedItem = (persistedCount['items'] as List).singleWhere(
      (item) => item['productId'] == product['id'],
    );
    expect(persistedItem['actualQtyMilli'], 8500);
  });

  test('inventory count approval rolls back stock and journal when audit insert fails', () async {
    final product = await createProduct('صنف اختبار تراجع اعتماد الجرد');
    final count = await owner.post('/api/inventory/counts', {
      'warehouseId': 'default-warehouse',
      'note': 'اختبار فشل سجل التدقيق',
    });
    final countId = count['count']['id'] as String;
    await owner.post('/api/inventory/counts/$countId/items', {
      'items': [{'productId': product['id'], 'actualQtyMilli': 3000}],
    });
    server.db.execute('''
      CREATE TRIGGER reject_inventory_count_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'inventory.count.approve'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/inventory/counts/$countId/approve', {}), 500);

    expect(server.db.selectOne('SELECT qty_milli FROM products WHERE id = ?', [product['id']])!['qty_milli'], 0);
    expect(server.db.selectOne("SELECT status FROM inventory_counts WHERE id = ?", [countId])!['status'], 'draft');
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'inventory_count'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'inventory.count.approved'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'inventory.count.approve'")!['c'], 0);
  });

  test('batch-aware inventory count adjusts each lot and aggregate stock atomically', () async {
    final product = await createProduct('جرد متعدد الدفعات');
    final productId = product['id'] as String;
    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'COUNT-LOT-A',
      'expiryDate': '2027-06-01',
      'quantityMilli': 5000,
      'costCents': 1000,
    });
    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'COUNT-LOT-B',
      'expiryDate': '2027-09-01',
      'quantityMilli': 3000,
      'costCents': 2000,
    });
    final batches = (await owner.get('/api/products/$productId/batches'))['batches'] as List;
    final lotA = batches.singleWhere((batch) => batch['batchNumber'] == 'COUNT-LOT-A');
    final lotB = batches.singleWhere((batch) => batch['batchNumber'] == 'COUNT-LOT-B');

    final created = await owner.post('/api/inventory/counts', {'warehouseId': 'default-warehouse'});
    final countId = created['count']['id'] as String;
    final countDetails = await owner.get('/api/inventory/counts/$countId');
    expect(countDetails['count']['warehouseId'], 'default-warehouse');
    final countProduct = (countDetails['items'] as List).singleWhere(
      (item) => item['productId'] == productId,
    );
    expect(countProduct['batchTracked'], true);
    expect((countProduct['batches'] as List).length, 2);
    expect((countProduct['batches'] as List).map((batch) => batch['batchNumber']).toSet(),
        {'COUNT-LOT-A', 'COUNT-LOT-B'});
    await owner.post('/api/inventory/counts/$countId/items', {
      'items': [{
        'productId': productId,
        'actualQtyMilli': 7200,
        'batches': [
          {'batchId': lotA['id'], 'actualQtyMilli': 4500},
          {'batchId': lotB['id'], 'actualQtyMilli': 2700},
        ],
      }],
    });
    final payload = {'idempotencyKey': 'batch-count-approve-001'};
    final approved = await owner.post('/api/inventory/counts/$countId/approve', payload);
    final replay = await owner.post('/api/inventory/counts/$countId/approve', payload);
    expect(replay['count'], approved['count']);
    expect(approved['count']['negativeAdjustmentCents'], 1100);

    final after = (await owner.get('/api/products/$productId/batches'))['batches'] as List;
    expect(after.singleWhere((batch) => batch['batchNumber'] == 'COUNT-LOT-A')['qtyMilli'], 4500);
    expect(after.singleWhere((batch) => batch['batchNumber'] == 'COUNT-LOT-B')['qtyMilli'], 2700);
    final productAfter = (await owner.get('/api/products', query: {'q': 'جرد متعدد الدفعات'}))['products'] as List;
    expect(productAfter.single['qtyMilli'], 7200);
    final warehouse = await owner.get('/api/warehouses/default-warehouse/stock');
    expect((warehouse['items'] as List).singleWhere((item) => item['productId'] == productId)['quantityMilli'], 7200);
    final countMoves = server.db.select(
      "SELECT batch_id, qty_change_milli FROM stock_moves WHERE ref_type = 'inventory_count' AND ref_id = ? ORDER BY batch_id",
      [countId],
    );
    expect(countMoves.length, 2);
    expect(countMoves.map((move) => move['qty_change_milli']).toSet(), {-500, -300});
    final journal = await owner.get('/api/accounting/journal');
    final entry = (journal['entries'] as List).singleWhere((row) => row['sourceType'] == 'inventory_count');
    expect(entry['debitCents'], 1100);
    expect(entry['creditCents'], 1100);
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('batch inventory count rejects stale batch and rolls back earlier lot updates', () async {
    final product = await createProduct('دفعات تغيرت بعد الجرد');
    final productId = product['id'] as String;
    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'STALE-COUNT-A',
      'quantityMilli': 4000,
      'costCents': 800,
    });
    await owner.post('/api/products/$productId/batches', {
      'batchNumber': 'STALE-COUNT-B',
      'quantityMilli': 3000,
      'costCents': 900,
    });
    final created = await owner.post('/api/inventory/counts', {'warehouseId': 'default-warehouse'});
    final countId = created['count']['id'] as String;
    final snapshot = server.db.select(
      'SELECT batch_id, expected_qty_milli FROM inventory_count_batch_items WHERE count_id = ? AND product_id = ? ORDER BY batch_id',
      [countId, productId],
    );
    expect(snapshot.length, 2);
    final firstId = snapshot.first['batch_id'] as String;
    final staleId = snapshot.last['batch_id'] as String;
    await owner.post('/api/products/$productId/batches/$staleId/status', {'status': 'quarantined'});
    final batchCounts = [
      for (final row in snapshot)
        {
          'batchId': row['batch_id'],
          'actualQtyMilli': row['batch_id'] == firstId ? 3000 : row['expected_qty_milli'],
        },
    ];
    await owner.post('/api/inventory/counts/$countId/items', {
      'items': [{
        'productId': productId,
        'batches': batchCounts,
      }],
    });
    await expectApiError(owner.post('/api/inventory/counts/$countId/approve', {}), 409);
    final after = (await owner.get('/api/products/$productId/batches'))['batches'] as List;
    expect(after.singleWhere((batch) => batch['id'] == firstId)['qtyMilli'], snapshot.first['expected_qty_milli']);
    expect(server.db.selectOne('SELECT status FROM inventory_counts WHERE id = ?', [countId])!['status'], 'draft');
    expect(server.db.selectOne(
      'SELECT COUNT(*) AS n FROM stock_moves WHERE ref_type = ? AND ref_id = ?',
      ['inventory_count', countId],
    )!['n'], 0);
  });

  test('inventory count approval rejects stale snapshot after stock movement', () async {
    final product = (await owner.post('/api/products', {
      'name': 'جرد متغير',
      'category': 'مواد غذائية',
      'costCents': 400,
      'priceCents': 700,
      'qty': 5,
    }))['product'] as Map<String, dynamic>;
    final created = await owner.post('/api/inventory/counts', {'warehouseId': 'default-warehouse'});
    final countId = created['count']['id'] as String;
    await owner.post('/api/products/${product['id']}/adjust', {'qtyChange': -1, 'reason': 'other'});
    await owner.post('/api/inventory/counts/$countId/items', {
      'items': [{'productId': product['id'], 'actualQtyMilli': 4000}],
    });
    try {
      await owner.post('/api/inventory/counts/$countId/approve', {});
      fail('A count based on stale stock must not be approved');
    } on ApiException catch (e) {
      expect(e.status, 409);
    }
  });

  test('supplier purchase return reduces stock and payable with balanced variance journal', () async {
    final product = await createProduct('مرتجع مورد');
    final id = product['id'] as String;
    final supplier = (await owner.post('/api/suppliers', {'name': 'مورد المرتجعات'}))['supplier'] as Map<String, dynamic>;
    final purchase = await owner.post('/api/purchases', {
      'supplierId': supplier['id'],
      'items': [{'productId': id, 'qty': 10, 'unitCostCents': 2000}],
      'paidCents': 0,
      'method': 'cash',
    });
    final purchaseId = purchase['purchase']['id'] as String;
    final detail = await owner.get('/api/purchases/$purchaseId');
    final itemId = (detail['items'] as List).single['id'] as String;

    final returnPayload = {
      'items': [{'purchaseItemId': itemId, 'quantityMilli': 5000}],
      'note': 'إرجاع للمورد',
      'idempotencyKey': 'purchase-return-idempotency-001',
    };
    final returned = await owner.post('/api/purchases/$purchaseId/return', returnPayload);
    final returnReplay = await owner.post('/api/purchases/$purchaseId/return', returnPayload);
    expect(returnReplay['return']['id'], returned['return']['id']);
    await expectApiError(
      owner.post('/api/purchases/$purchaseId/return', {
        ...returnPayload,
        'items': [{'purchaseItemId': itemId, 'quantityMilli': 4000}],
      }),
      409,
    );
    expect(returned['return']['totalCents'], 10000);

    final stored = await owner.get('/api/products', query: {'q': 'مرتجع مورد'});
    expect((stored['products'] as List).single['qtyMilli'], 5000);
    final afterPurchase = await owner.get('/api/purchases/$purchaseId');
    expect(afterPurchase['purchase']['dueCents'], 10000);
    expect((afterPurchase['items'] as List).single['returnedQtyMilli'], 5000);

    final journal = await owner.get('/api/accounting/journal');
    final returnEntry = (journal['entries'] as List).singleWhere((e) => e['sourceType'] == 'purchase_return');
    expect(returnEntry['debitCents'], returnEntry['creditCents']);
  });

  test('supplier payment rolls back financial effects when audit insert fails', () async {
    final product = await createProduct('صنف اختبار تراجع دفعة المورد');
    final supplier = (await owner.post('/api/suppliers', {'name': 'مورد اختبار التدقيق'}))['supplier'] as Map<String, dynamic>;
    await owner.post('/api/purchases', {
      'supplierId': supplier['id'],
      'items': [{'productId': product['id'], 'qty': 2, 'unitCostCents': 1000}],
      'paidCents': 0,
      'method': 'cash',
    });
    server.db.execute('''
      CREATE TRIGGER reject_supplier_payment_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'supplier.payment'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/suppliers/${supplier['id']}/payments', {
      'amountCents': 500,
      'method': 'cash',
    }), 500);

    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM supplier_payments WHERE supplier_id = ?', [supplier['id']])!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'supplier_payment'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'supplier.payment'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'supplier.payment'")!['c'], 0);
  });

  test('purchase return rolls back inventory and journal when audit insert fails', () async {
    final product = await createProduct('صنف اختبار تراجع مرتجع الشراء');
    final supplier = (await owner.post('/api/suppliers', {'name': 'مورد اختبار المرتجع'}))['supplier'] as Map<String, dynamic>;
    final purchase = await owner.post('/api/purchases', {
      'supplierId': supplier['id'],
      'items': [{'productId': product['id'], 'qty': 5, 'unitCostCents': 1000}],
      'paidCents': 0,
      'method': 'cash',
    });
    final purchaseId = purchase['purchase']['id'] as String;
    final detail = await owner.get('/api/purchases/$purchaseId');
    final itemId = (detail['items'] as List).single['id'] as String;
    server.db.execute('''
      CREATE TRIGGER reject_purchase_return_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'purchase.return'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/purchases/$purchaseId/return', {
      'items': [{'purchaseItemId': itemId, 'quantityMilli': 2000}],
      'idempotencyKey': 'purchase-return-audit-failure-01',
    }), 500);

    expect(server.db.selectOne('SELECT qty_milli FROM products WHERE id = ?', [product['id']])!['qty_milli'], 5000);
    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM purchase_returns WHERE purchase_id = ?', [purchaseId])!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'purchase_return'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'purchase.returned'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'purchase.return'")!['c'], 0);
  });

  test('product and packaging barcodes are unique across both tables', () async {
    await owner.post('/api/products', {
      'name': 'باركود رئيسي',
      'barcode': 'BARCODE-CROSS-001',
      'priceCents': 1000,
      'costCents': 500,
    });
    final second = await createProduct('صنف بوحدة');
    await owner.post('/api/products/${second['id']}/units', {
      'name': 'حبة',
      'dimension': 'count',
      'isBase': true,
      'barcode': 'BASE-CROSS-SECOND',
    });
    try {
      await owner.post('/api/products/${second['id']}/units', {
        'name': 'باكت',
        'dimension': 'count',
        'factorMilli': 6000,
        'barcode': 'BARCODE-CROSS-001',
      });
      fail('A package unit must not reuse a product barcode');
    } on ApiException catch (e) {
      expect(e.status, 409);
    }

    final package = (await owner.post('/api/products/${second['id']}/units', {
      'name': 'باكت',
      'dimension': 'count',
      'factorMilli': 6000,
      'barcode': 'BARCODE-CROSS-002',
    }))['unit'] as Map<String, dynamic>;
    try {
      await owner.post('/api/products', {
        'name': 'تكرار باركود وحدة',
        'barcode': 'BARCODE-CROSS-002',
        'priceCents': 1000,
        'costCents': 500,
      });
      fail('A product must not reuse a package barcode');
    } on ApiException catch (e) {
      expect(e.status, 409);
    }

    final third = await createProduct('صنف ثالث');
    await expectApiError(
      owner.patch('/api/products/${second['id']}/units/${package['id']}', {
        'barcode': 'BARCODE-CROSS-001',
      }),
      409,
    );
    final unchanged = await owner.get('/api/products/${second['id']}/units');
    final unchangedUnit = (unchanged['units'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((unit) => unit['id'] == package['id']);
    expect(unchangedUnit['barcode'], 'BARCODE-CROSS-002');

    await owner.post('/api/products/${third['id']}/units', {
      'name': 'عبوة',
      'dimension': 'count',
      'factorMilli': 12000,
      'barcode': 'BARCODE-CROSS-003',
    });
    final sameProduct = await createProduct('صنف رابع');
    await owner.post('/api/products/${sameProduct['id']}/units', {
      'name': 'حبة',
      'dimension': 'count',
      'isBase': true,
      'barcode': 'BASE-CROSS-FOURTH',
    });
    final firstPackage = (await owner.post('/api/products/${sameProduct['id']}/units', {
      'name': 'عبوة أولى',
      'dimension': 'count',
      'factorMilli': 2000,
      'barcode': 'BARCODE-CROSS-004',
    }))['unit'] as Map<String, dynamic>;
    await expectApiError(
      owner.patch('/api/products/${sameProduct['id']}/units/${firstPackage['id']}', {
        'barcode': 'BARCODE-CROSS-003',
      }),
      409,
    );
    final packageState = await owner.get('/api/products/${sameProduct['id']}/units');
    final persisted = (packageState['units'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((unit) => unit['id'] == firstPackage['id']);
    expect(persisted['barcode'], 'BARCODE-CROSS-004');
  });

  test('extreme package conversion is rejected before signed integer overflow', () async {
    final product = await createProduct('وحدة تحويل ضخمة');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/units', {
      'name': 'وحدة أساس',
      'dimension': 'count',
      'isBase': true,
    });
    final huge = (await owner.post('/api/products/$id/units', {
      'name': 'حزمة غير واقعية',
      'dimension': 'count',
      'factorMilli': 1000000000000,
    }))['unit'] as Map<String, dynamic>;
    await expectApiError(
      owner.post('/api/purchases', {
        'items': [{
          'productId': id,
          'productUnitId': huge['id'],
          'quantityMilli': 100000000000,
          'unitCostCents': 100,
        }],
      }),
      400,
    );
    await expectApiError(
      owner.post('/api/sales', {
        'items': [{
          'productId': id,
          'productUnitId': huge['id'],
          'quantityMilli': 100000000000,
        }],
        'payments': [],
      }),
      400,
    );
    final stored = await owner.get('/api/products', query: {'q': 'وحدة تحويل ضخمة'});
    expect((stored['products'] as List).single['qtyMilli'], 0);
  });

  test('multi-level biscuit packaging keeps exact base-unit stock arithmetic', () async {
    final product = await createProduct('بسكويت متعدد التعبئة');
    final id = product['id'] as String;
    final base = (await owner.post('/api/products/$id/units', {
      'name': 'حبة',
      'dimension': 'count',
      'isBase': true,
      'priceCents': 15,
    }))['unit'] as Map<String, dynamic>;
    final inner = (await owner.post('/api/products/$id/units', {
      'name': 'كرتون داخلي',
      'dimension': 'count',
      'factorMilli': 288000,
      'priceCents': 3000,
    }))['unit'] as Map<String, dynamic>;
    final box = (await owner.post('/api/products/$id/units', {
      'name': 'علبة',
      'dimension': 'count',
      'factorMilli': 24000,
      'priceCents': 300,
    }))['unit'] as Map<String, dynamic>;
    final large = (await owner.post('/api/products/$id/units', {
      'name': 'كرتون كبير',
      'dimension': 'count',
      'factorMilli': 2880000,
      'priceCents': 30000,
    }))['unit'] as Map<String, dynamic>;

    await owner.post('/api/purchases', {
      'items': [{
        'productId': id,
        'productUnitId': large['id'],
        'quantityMilli': 5000,
        'unitCostCents': 20000,
      }],
    });

    await owner.post('/api/sales', {
      'items': [
        {'productId': id, 'productUnitId': large['id'], 'quantityMilli': 1000},
        {'productId': id, 'productUnitId': inner['id'], 'quantityMilli': 2000},
        {'productId': id, 'productUnitId': box['id'], 'quantityMilli': 5000},
        {'productId': id, 'productUnitId': base['id'], 'quantityMilli': 10000},
      ],
      'payments': [{'method': 'cash', 'amountCents': 37650}],
    });

    final stored = await owner.get('/api/products', query: {'q': 'بسكويت متعدد التعبئة'});
    final row = (stored['products'] as List).single as Map<String, dynamic>;
    // 5 * 10 * 12 * 24 - (1 * 10 * 12 * 24) - (2 * 12 * 24) - (5 * 24) - 10.
    // The prompt's stated 11,462 is arithmetically inconsistent; the correct result is 10,814.
    expect(row['qtyMilli'], 10814000);
    expect(row['qty'], 10814);
  });

  test('mass conversion supports sack purchasing and fractional base-unit stock', () async {
    final product = await createProduct('سكر أكياس');
    final id = product['id'] as String;
    final kg = (await owner.post('/api/products/$id/units', {
      'name': 'كيلوجرام',
      'dimension': 'mass',
      'isBase': true,
      'priceCents': 1500,
    }))['unit'] as Map<String, dynamic>;
    final sack = (await owner.post('/api/products/$id/units', {
      'name': 'كيس 50 كجم',
      'dimension': 'mass',
      'factorMilli': 50000,
      'priceCents': 75000,
    }))['unit'] as Map<String, dynamic>;
    await owner.post('/api/purchases', {
      'items': [{
        'productId': id,
        'productUnitId': sack['id'],
        'quantityMilli': 20000,
        'unitCostCents': 50000,
      }],
    });
    await owner.post('/api/sales', {
      'items': [
        {'productId': id, 'productUnitId': sack['id'], 'quantityMilli': 5000},
        {'productId': id, 'productUnitId': kg['id'], 'quantityMilli': 12000},
      ],
      'payments': [{'method': 'cash', 'amountCents': 393000}],
    });
    final stored = await owner.get('/api/products', query: {'q': 'سكر أكياس'});
    final row = (stored['products'] as List).single as Map<String, dynamic>;
    expect(row['qtyMilli'], 738000);
    expect(row['qty'], 738);
  });


  test('sales return idempotency prevents duplicate stock, cash and journal effects', () async {
    final product = await createProduct('مرتجع آمن');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'RETURN-SAFE-01',
      'expiryDate': '2027-12-01',
      'quantityMilli': 2000,
      'costCents': 1000,
    });
    final sale = await cashier.post('/api/sales', {
      'items': [{'productId': id, 'qty': 2}],
      'payments': [{'method': 'cash', 'amountCents': 3000}],
    });
    final saleId = sale['sale']['id'] as String;
    final saleItemId = (sale['items'] as List).single['id'] as String;
    final payload = {
      'items': [{'saleItemId': saleItemId, 'quantityMilli': 1000}],
      'method': 'cash',
      'idempotencyKey': 'sale-return-safe-0001',
    };

    final first = await cashier.post('/api/sales/$saleId/return', payload);
    final replay = await cashier.post('/api/sales/$saleId/return', payload);
    expect(first['returnId'], replay['returnId']);
    expect(first['returnNumber'], replay['returnNumber']);
    expect(replay['idempotentReplay'], true);

    final stored = await owner.get('/api/products', query: {'q': 'مرتجع آمن'});
    expect((stored['products'] as List).single['qtyMilli'], 1000);
    final batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.single['qtyMilli'], 1000);
    final journal = await owner.get('/api/accounting/journal');
    expect((journal['entries'] as List).where((e) => e['sourceType'] == 'sale_return').length, 1);
  });

  test('concurrent sales returns cannot return more than the sold quantity', () async {
    final product = await createProduct('منع تكرار المرتجع المتزامن');
    final id = product['id'] as String;
    await owner.post('/api/products/$id/batches', {
      'batchNumber': 'RETURN-RACE-01',
      'expiryDate': '2027-12-01',
      'quantityMilli': 2000,
      'costCents': 1000,
    });
    final sale = await cashier.post('/api/sales', {
      'items': [{'productId': id, 'qty': 2}],
      'payments': [{'method': 'cash', 'amountCents': 3000}],
    });
    final saleId = sale['sale']['id'] as String;
    final saleItemId = (sale['items'] as List).single['id'] as String;
    final payload = {
      'items': [{'saleItemId': saleItemId, 'quantityMilli': 2000}],
      'method': 'cash',
    };

    final outcomes = await Future.wait([
      cashier.post('/api/sales/$saleId/return', payload),
      cashier.post('/api/sales/$saleId/return', payload),
    ].map((request) async {
      try {
        await request;
        return true;
      } on ApiException catch (error) {
        expect(error.status, 400);
        return false;
      }
    }));
    expect(outcomes.where((success) => success).length, 1);
    final stored = await owner.get('/api/products', query: {'q': 'منع تكرار المرتجع المتزامن'});
    expect((stored['products'] as List).single['qtyMilli'], 2000);
    final batches = (await owner.get('/api/products/$id/batches'))['batches'] as List;
    expect(batches.single['qtyMilli'], 2000);
  });

  test('supplier return cash settlement is capped, journaled and idempotent', () async {
    final product = await createProduct('تسوية مرتجع مورد');
    final supplier = (await owner.post('/api/suppliers', {'name': 'مورد التسوية النقدية'}))['supplier'] as Map<String, dynamic>;
    final purchase = await owner.post('/api/purchases', {
      'supplierId': supplier['id'],
      'items': [{'productId': product['id'], 'qty': 10, 'unitCostCents': 2000}],
      'paidCents': 20000,
      'method': 'cash',
    });
    final purchaseId = purchase['purchase']['id'] as String;
    final detail = await owner.get('/api/purchases/$purchaseId');
    final itemId = (detail['items'] as List).single['id'] as String;
    final returned = await owner.post('/api/purchases/$purchaseId/return', {
      'items': [{'purchaseItemId': itemId, 'quantityMilli': 5000}],
    });
    final returnId = returned['return']['id'] as String;
    expect((await owner.get('/api/suppliers/${supplier['id']}'))['supplier']['balanceCents'], -10000);

    final payload = {
      'purchaseReturnId': returnId,
      'amountCents': 4000,
      'method': 'cash',
      'idempotencyKey': 'supplier-refund-key-01',
    };
    final first = await owner.post('/api/suppliers/${supplier['id']}/refunds', payload);
    final replay = await owner.post('/api/suppliers/${supplier['id']}/refunds', payload);
    expect(first['refund']['id'], replay['refund']['id']);
    expect(first['supplierBalanceCents'], -6000);
    expect(replay['supplierBalanceCents'], -6000);

    await expectApiError(
      owner.post('/api/suppliers/${supplier['id']}/refunds', {...payload, 'amountCents': 3000}),
      409,
    );
    await expectApiError(
      owner.post('/api/suppliers/${supplier['id']}/refunds', {
        'purchaseReturnId': returnId,
        'amountCents': 7000,
        'method': 'cash',
      }),
      409,
    );

    final finalRefund = await owner.post('/api/suppliers/${supplier['id']}/refunds', {
      'purchaseReturnId': returnId,
      'amountCents': 6000,
      'method': 'cash',
      'idempotencyKey': 'supplier-refund-key-02',
    });
    expect(finalRefund['supplierBalanceCents'], 0);
    final supplierDetail = await owner.get('/api/suppliers/${supplier['id']}');
    expect((supplierDetail['refunds'] as List).length, 2);
    final journal = await owner.get('/api/accounting/journal');
    final entries = (journal['entries'] as List).where((e) => e['sourceType'] == 'supplier_refund').toList();
    expect(entries.length, 2);
    for (final entry in entries) {
      expect(entry['debitCents'], entry['creditCents']);
    }
    final cash = await owner.get('/api/cash/current');
    expect(cash['session']['byType']['supplier_refund'], 10000);
  });


}
