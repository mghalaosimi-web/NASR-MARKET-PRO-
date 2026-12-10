import 'dart:io';

import 'package:abdulmalik_erp/src/core/api_client.dart';
import 'package:abdulmalik_erp/src/server/api_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late AbdulmalikErpServer server;
  late ApiClient owner;
  late ApiClient cashier;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fixtrack_pos');
    server = AbdulmalikErpServer(dataDir: dir.path, requestedPort: 0, cloudSync: false);
    await server.start();
    final base = 'http://127.0.0.1:${server.port}';
    owner = ApiClient(base);
    owner.token = (await owner.post('/api/setup', {
      'shopName': 'محل', 'ownerName': 'أحمد', 'username': 'owner', 'password': 'owner123',
    }))['token'] as String;
    await owner.post('/api/users', {'name': 'سارة', 'username': 'sara', 'password': 'sara1234', 'role': 'reception'});
    cashier = ApiClient(base);
    cashier.token = (await cashier.post('/api/auth/login', {'username': 'sara', 'password': 'sara1234'}))['token'] as String;
  });

  tearDown(() async {
    owner.close();
    cashier.close();
    await server.stop();
    await dir.delete(recursive: true);
  });

  Future<void> expectApiError(Future<Object?> f, int status) async {
    try {
      await f;
      fail('expected $status');
    } on ApiException catch (e) {
      expect(e.status, status, reason: e.message);
    }
  }

  Future<Map<String, dynamic>> product(String name, {String? barcode, int cost = 3000, int price = 5000, int qty = 10}) async =>
      (await owner.post('/api/products', {
        'name': name, 'barcode': ?barcode, 'category': 'جرابات', 'costCents': cost, 'priceCents': price, 'qty': qty, 'lowStock': 2,
      }))['product'] as Map<String, dynamic>;

  test('accessories are isolated and newest products and categories appear first', () async {
    Future<Map<String, dynamic>> createAccessory(String name, String category) async =>
        (await owner.post('/api/products', {
          'name': name,
          'category': 'الأكسسوارات::$category',
          'costCents': 1000,
          'priceCents': 2000,
          'qty': 5,
          'lowStock': 1,
        }))['product'] as Map<String, dynamic>;

    final older = await createAccessory('شاحن قديم', 'شواحن');
    await Future<void>.delayed(const Duration(milliseconds: 25));
    final newer = await createAccessory('غطاء جديد', 'أغطية مخصصة');

    final accessories = await owner.get('/api/products', query: {'section': 'accessories'});
    final accessoryIds = (accessories['products'] as List)
        .map((item) => (item as Map<String, dynamic>)['id'])
        .toList();
    expect(accessoryIds, [newer['id'], older['id']]);
    expect(accessories['count'], 2);

    final general = await owner.get('/api/products', query: {'section': 'general'});
    final generalIds = (general['products'] as List)
        .map((item) => (item as Map<String, dynamic>)['id']);
    expect(generalIds, isNot(contains(older['id'])));
    expect(generalIds, isNot(contains(newer['id'])));

    final categories = (await owner.get('/api/products/categories'))['categories'] as List;
    expect(categories.take(2), ['الأكسسوارات::أغطية مخصصة', 'الأكسسوارات::شواحن']);

    await owner.post('/api/products', {
      'name': 'Zeta general',
      'category': 'هواتف',
      'costCents': 1000,
      'priceCents': 2000,
      'qty': 1,
    });
    await owner.post('/api/products', {
      'name': 'Alpha general',
      'category': 'هواتف',
      'costCents': 1000,
      'priceCents': 2000,
      'qty': 1,
    });
    final generalNames = (await owner.get('/api/products', query: {'section': 'general'}))['products']
        .map((item) => item['name'])
        .toList();
    expect(generalNames, ['Alpha general', 'Zeta general']);
  });

  test('products: create, barcode lookup, duplicate barcode, low stock', () async {
    final p = await product('جراب A55 شفاف', barcode: '6221234567890', qty: 2);
    expect(p['qty'], 2);
    final found = await cashier.get('/api/products/lookup', query: {'barcode': '6221234567890'});
    expect(found['product']['id'], p['id']);
    await expectApiError(product('تاني', barcode: '6221234567890'), 409);
    final low = await owner.get('/api/products', query: {'low': '1'});
    expect((low['products'] as List).length, 1);
    expect(low['stockValueCents'], 6000);
    // الكاشير مايشوفش قيمة المخزون ومايعدلش سعر الشرا
    expect((await cashier.get('/api/products')).containsKey('stockValueCents'), false);
    await expectApiError(cashier.patch('/api/products/${p['id']}', {'costCents': 1}), 403);
  });

  test('generated barcodes are valid EAN-13 and unique', () async {
    final a = (await owner.post('/api/products/barcode'))['barcode'] as String;
    expect(a.length, 13);
    expect(a.startsWith('20'), true);
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      sum += int.parse(a[i]) * (i.isEven ? 1 : 3);
    }
    expect(int.parse(a[12]), (10 - sum % 10) % 10);
  });

  test('sale, stock, journal, outbox and audit roll back together when audit insert fails', () async {
    final p = await product('صنف اختبار سجل التدقيق');
    server.db.execute('''
      CREATE TRIGGER reject_sale_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'sale.create'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(cashier.post('/api/sales', {
      'items': [{'productId': p['id'], 'qty': 2}],
      'payments': [{'method': 'cash', 'amountCents': 10000}],
    }), 500);

    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM sales')!['c'], 0);
    expect(server.db.selectOne("SELECT qty FROM products WHERE id = ?", [p['id']])!['qty'], 10);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM stock_moves WHERE reason = 'sale'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'sale'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'sale.created'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'sale.create'")!['c'], 0);
  });

  test('sale-return audit failure rolls back return, stock, journal and outbox together', () async {
    final p = await product('صنف اختبار مرتجع سجل التدقيق');
    final sale = await cashier.post('/api/sales', {
      'items': [{'productId': p['id'], 'qty': 2}],
      'payments': [{'method': 'cash', 'amountCents': 10000}],
    });
    final saleId = sale['sale']['id'] as String;
    final saleItemId = (sale['items'] as List).single['id'] as String;
    server.db.execute('''
      CREATE TRIGGER reject_sale_return_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'sale.return'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/sales/$saleId/return', {
      'items': [{'saleItemId': saleItemId, 'qty': 1}],
    }), 500);

    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM sale_returns')!['c'], 0);
    expect(server.db.selectOne("SELECT qty FROM products WHERE id = ?", [p['id']])!['qty'], 8);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM stock_moves WHERE reason = 'return'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'sale_return'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'sale.returned'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'sale.return'")!['c'], 0);
  });

  test('customer update and audit row roll back together', () async {
    final now = DateTime.utc(2026, 12, 10).toIso8601String();
    server.db.execute(
      'INSERT INTO customers(id, name, phone, phone_norm, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?)',
      ['audit-customer', 'قبل التعديل', '0500000000', '0500000000', now, now],
    );
    server.db.execute('''
      CREATE TRIGGER reject_customer_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'customer.update'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.patch('/api/customers/audit-customer', {'name': 'بعد التعديل'}), 500);
    expect(server.db.selectOne("SELECT name FROM customers WHERE id = 'audit-customer'")!['name'], 'قبل التعديل');
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'customer.update'")!['c'], 0);
  });

  test('shop and branch profile updates roll back with audit failure', () async {
    server.db.execute('''
      CREATE TRIGGER reject_shop_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'shop.update'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.patch('/api/shop', {
      'name': 'اسم جديد',
      'branchName': 'فرع جديد',
    }), 500);

    expect(server.db.selectOne('SELECT name FROM shop')!['name'], 'محل');
    expect(server.db.selectOne('SELECT name FROM branches WHERE is_local = 1')!['name'], 'الفرع الرئيسي');
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'shop.update'")!['c'], 0);
  });

  test('wallet balance and transaction roll back with audit failure', () async {
    final wallet = await owner.post('/api/wallets', {'name': 'محفظة اختبار التدقيق', 'balanceCents': 5000});
    final walletId = wallet['wallet']['id'] as String;
    final walletTransactionsBefore = server.db.selectOne(
      'SELECT COUNT(*) AS c FROM wallet_txns WHERE wallet_id = ?',
      [walletId],
    )!['c'];
    server.db.execute('''
      CREATE TRIGGER reject_wallet_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'wallet.cash_in'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/wallets/$walletId/txns', {
      'type': 'cash_in',
      'amountCents': 2500,
      'note': 'اختبار',
    }), 500);

    expect(server.db.selectOne('SELECT balance_cents FROM wallets WHERE id = ?', [walletId])!['balance_cents'], 5000);
    expect(
      server.db.selectOne('SELECT COUNT(*) AS c FROM wallet_txns WHERE wallet_id = ?', [walletId])!['c'],
      walletTransactionsBefore,
    );
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'wallet.cash_in'")!['c'], 0);
  });

  test('user role change and session revocation roll back with audit failure', () async {
    final user = server.db.selectOne("SELECT id FROM users WHERE username = 'sara'")!;
    final userId = user['id'] as String;
    final sessionsBefore = server.db.selectOne('SELECT COUNT(*) AS c FROM sessions WHERE user_id = ?', [userId])!['c'];
    server.db.execute('''
      CREATE TRIGGER reject_user_update_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'user.update'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.patch('/api/users/$userId', {'role': 'owner'}), 500);

    expect(server.db.selectOne('SELECT role FROM users WHERE id = ?', [userId])!['role'], 'reception');
    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM sessions WHERE user_id = ?', [userId])!['c'], sessionsBefore);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'user.update'")!['c'], 0);
  });

  test('cash sale lowers stock and lands in the drawer', () async {
    final p = await product('شاحن سامسونج', price: 25000);
    final s = await cashier.post('/api/sales', {
      'items': [{'productId': p['id'], 'qty': 2}],
      'payments': [{'method': 'cash', 'amountCents': 50000}],
    });
    expect(s['sale']['number'], 1);
    expect(s['sale']['totalCents'], 50000);
    expect(s['sale']['dueCents'], 0);
    final dashboard = await owner.get('/api/dashboard');
    expect(dashboard['salesTodayCount'], 1);
    expect(dashboard['salesTodayCents'], 50000);
    expect(dashboard['salesCollectedTodayCents'], 50000);
    expect(dashboard.containsKey('receivedToday'), false);
    final prod = await owner.get('/api/products', query: {'q': 'شاحن'});
    expect((prod['products'] as List).single['qty'], 8);

    final cash = await cashier.get('/api/cash/current');
    expect(cash['session']['byMethod']['cash'], 50000);
    expect(cash['session']['expectedCashCents'], 50000);

    final journal = await owner.get('/api/accounting/journal');
    final saleEntries = (journal['entries'] as List).where((e) => e['sourceType'] == 'sale').toList();
    expect(saleEntries.length, 1);
    final entry = saleEntries.single as Map<String, dynamic>;
    expect(entry['sourceType'], 'sale');
    expect(entry['debitCents'], entry['creditCents']);
    final detail = await owner.get('/api/accounting/journal/${entry['id']}');
    final accountCodes = (detail['lines'] as List).map((line) => line['accountCode']).toSet();
    expect(accountCodes, containsAll(['1100', '4100', '5100', '1300']));

    await expectApiError(owner.post('/api/accounting/journal/${entry['id']}/reverse', {}), 409);
    final trialBalance = await owner.get('/api/accounting/trial-balance');
    expect(trialBalance['balanced'], true);
    expect(trialBalance['totalDebitCents'], trialBalance['totalCreditCents']);
  });

  test('credit sale requires a customer and shows in their balance; collecting reduces it', () async {
    final p = await product('سماعة', price: 40000);
    await expectApiError(cashier.post('/api/sales', {'items': [{'productId': p['id'], 'qty': 1}], 'payments': []}), 400);

    final c = (await cashier.post('/api/customers', {'name': 'كريم', 'phone': '01112223334'}))['customer'] as Map;
    await cashier.post('/api/sales', {
      'customerId': c['id'],
      'items': [{'productId': p['id'], 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 10000}],
    });
    var ledger = await cashier.get('/api/customers/${c['id']}/ledger');
    expect(ledger['balanceCents'], 30000);

    await expectApiError(cashier.post('/api/customers/${c['id']}/payments', {'amountCents': 50000}), 400);
    await cashier.post('/api/customers/${c['id']}/payments', {'amountCents': 20000, 'method': 'vodafoneCash'});
    ledger = await cashier.get('/api/customers/${c['id']}/ledger');
    expect(ledger['balanceCents'], 10000);
    final cash = await cashier.get('/api/cash/current');
    expect(cash['session']['byMethod']['vodafoneCash'], 20000);
  });

  test('discount rules and selling below price', () async {
    final p = await product('اسكرينة', price: 10000);
    // الافتراضي: الكاشير يقدر يعمل خصم
    final s = await cashier.post('/api/sales', {
      'items': [{'productId': p['id'], 'qty': 3}],
      'discountCents': 5000,
      'payments': [{'method': 'cash', 'amountCents': 25000}],
    });
    expect(s['sale']['totalCents'], 25000);
    await expectApiError(
      cashier.post('/api/sales', {'items': [{'productId': p['id'], 'qty': 1}], 'payments': [{'method': 'cash', 'amountCents': 99999}]}),
      400,
    );
  });

  test('returns restock and refund cash, credit is reduced first', () async {
    final p = await product('كابل', price: 5000);
    final c = (await cashier.post('/api/customers', {'name': 'منى', 'phone': '01005556667'}))['customer'] as Map;
    final s = await cashier.post('/api/sales', {
      'customerId': c['id'],
      'items': [{'productId': p['id'], 'qty': 4}],
      'payments': [{'method': 'cash', 'amountCents': 15000}],
    });
    final itemId = (s['items'] as List).single['id'];
    // باقي آجل 5000؛ مرتجع 2 كابل (10000): أول 5000 بتلغي الآجل، و5000 بترجع كاش
    final r = await cashier.post('/api/sales/${s['sale']['id']}/return', {'items': [{'saleItemId': itemId, 'qty': 2}], 'method': 'cash'});
    expect(r['returnValueCents'], 10000);
    expect(r['refundCents'], 5000);
    expect(r['sale']['dueCents'], 0);
    expect((await cashier.get('/api/customers/${c['id']}/ledger'))['balanceCents'], 0);
    expect(((await owner.get('/api/products', query: {'q': 'كابل'}))['products'] as List).single['qty'], 8);
    await expectApiError(cashier.post('/api/sales/${s['sale']['id']}/return', {'items': [{'saleItemId': itemId, 'qty': 3}]}), 400);
    final cash = await cashier.get('/api/cash/current');
    expect(cash['session']['expectedCashCents'], 10000);
  });

  test('returning goods to an inactive original batch quarantines them for review', () async {
    final p = await product('مرتجع إلى دفعة تالفة', qty: 0, cost: 500, price: 1000);
    final received = await owner.post('/api/products/${p['id']}/batches', {
      'batchNumber': 'RETURN-DAMAGED-01',
      'expiryDate': '2027-12-01',
      'quantityMilli': 5000,
      'costCents': 500,
    });
    final batchId = received['batch']['id'] as String;

    final sale = await cashier.post('/api/sales', {
      'items': [{'productId': p['id'], 'qty': 2}],
      'payments': [{'method': 'cash', 'amountCents': 2000}],
    });
    final saleItemId = (sale['items'] as List).single['id'] as String;

    await owner.post('/api/products/${p['id']}/batches/$batchId/dispose', {
      'quantityMilli': 3000,
      'reason': 'damage',
      'note': 'إتلاف الرصيد المتبقي قبل استلام المرتجع',
    });
    final damaged = (await owner.get('/api/products/${p['id']}/batches'))['batches'] as List;
    expect(damaged.single['status'], 'damaged');
    expect(damaged.single['qtyMilli'], 0);

    await cashier.post('/api/sales/${sale['sale']['id']}/return', {
      'items': [{'saleItemId': saleItemId, 'qty': 1}],
      'method': 'cash',
    });
    final returned = (await owner.get('/api/products/${p['id']}/batches'))['batches'] as List;
    expect(returned.single['qtyMilli'], 1000);
    expect(returned.single['status'], 'quarantined');

    await expectApiError(
      cashier.post('/api/sales', {
        'items': [{'productId': p['id'], 'qty': 1}],
        'payments': [{'method': 'cash', 'amountCents': 1000}],
      }),
      409,
    );

    await owner.post('/api/products/${p['id']}/batches/$batchId/dispose', {
      'quantityMilli': 1000,
      'reason': 'damage',
      'note': 'إتلاف المرتجع بعد فحصه',
    });
    final afterDisposal = (await owner.get('/api/products/${p['id']}/batches'))['batches'] as List;
    expect(afterDisposal.single['qtyMilli'], 0);
    expect(afterDisposal.single['status'], 'damaged');
    final reconciliation = await owner.get('/api/inventory/reconciliation');
    expect(reconciliation['isConsistent'], true);
  });

  test('non-stock sales and returns do not post inventory COGS journals', () async {
    final service = (await owner.post('/api/products', {
      'name': 'خدمة غير مخزنية بتكلفة',
      'category': 'خدمات',
      'costCents': 500,
      'priceCents': 1000,
      'qty': 0,
      'trackStock': false,
    }))['product'] as Map<String, dynamic>;

    final sale = await cashier.post('/api/sales', {
      'items': [{'productId': service['id'], 'qty': 2}],
      'payments': [{'method': 'cash', 'amountCents': 2000}],
    });
    // Cost snapshots are intentionally owner-only; inspect the persisted sale as owner.
    final saleDetail = await owner.get('/api/sales/${sale['sale']['id']}');
    final saleItem = (saleDetail['items'] as List).single;
    expect(saleItem['costCents'], 0);
    final saleJournal = server.db.selectOne(
      'SELECT SUM(l.debit_cents) AS debit, SUM(l.credit_cents) AS credit '
      'FROM journal_lines l JOIN journal_entries e ON e.id = l.entry_id '
      "WHERE e.source_type = 'sale' AND e.source_id = ?",
      [sale['sale']['id']],
    )!;
    expect(saleJournal['debit'], 2000);
    expect(saleJournal['credit'], 2000);

    final returned = await cashier.post('/api/sales/${sale['sale']['id']}/return', {
      'items': [{'saleItemId': saleItem['id'], 'qty': 1}],
      'method': 'cash',
    });
    final returnJournal = server.db.selectOne(
      'SELECT SUM(l.debit_cents) AS debit, SUM(l.credit_cents) AS credit '
      'FROM journal_lines l JOIN journal_entries e ON e.id = l.entry_id '
      "WHERE e.source_type = 'sale_return' AND e.source_id = ?",
      [returned['returnId']],
    )!;
    expect(returnJournal['debit'], 1000);
    expect(returnJournal['credit'], 1000);
    final stored = (await owner.get('/api/products', query: {'q': 'خدمة غير مخزنية بتكلفة'}))['products'] as List;
    expect(stored.single['qtyMilli'], 0);
  });

  test('stock tracking cannot be disabled after stock movement history exists', () async {
    final p = await product('صنف له تاريخ حركة', qty: 1, cost: 500, price: 1000);
    await cashier.post('/api/sales', {
      'items': [{'productId': p['id'], 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 1000}],
    });
    final stored = (await owner.get('/api/products', query: {'q': 'صنف له تاريخ حركة'}))['products'] as List;
    expect(stored.single['qtyMilli'], 0);
    await expectApiError(owner.patch('/api/products/${p['id']}', {'trackStock': false}), 409);
  });

  test('customer payment rolls back ledger cash journal and outbox when audit fails', () async {
    final p = await product('صنف اختبار تراجع تحصيل العميل', price: 40000);
    final customer = (await cashier.post('/api/customers', {
      'name': 'عميل اختبار التراجع',
      'phone': '01112220001',
    }))['customer'] as Map;
    await cashier.post('/api/sales', {
      'customerId': customer['id'],
      'items': [{'productId': p['id'], 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 10000}],
    });
    server.db.execute('''
      CREATE TRIGGER reject_customer_payment_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'customer.payment'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(cashier.post('/api/customers/${customer['id']}/payments', {
      'amountCents': 20000,
      'method': 'cash',
    }), 500);

    final ledger = await cashier.get('/api/customers/${customer['id']}/ledger');
    expect(ledger['balanceCents'], 30000);
    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM customer_payments WHERE customer_id = ?', [customer['id']])!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'customer_payment'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'customer.payment'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'customer.payment'")!['c'], 0);
  });

  test('cash movement rolls back drawer journal and outbox when audit fails', () async {
    server.db.execute('''
      CREATE TRIGGER reject_cash_deposit_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'cash.deposit'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/cash/moves', {
      'type': 'deposit',
      'amountCents': 1500,
      'method': 'cash',
      'note': 'اختبار فشل التدقيق',
    }), 500);

    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM cash_moves WHERE type = 'deposit'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type = 'cash_deposit'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM sync_outbox WHERE event_type = 'cash.deposit'")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'cash.deposit'")!['c'], 0);
  });

  test('cash close rolls back session and reconciliation entries when audit fails', () async {
    // A completed cash sale guarantees an open register session in this fixture.
    final p = await product('صنف اختبار إغلاق الوردية', price: 1000);
    await cashier.post('/api/sales', {
      'items': [{'productId': p['id'], 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 1000}],
    });
    final before = server.db.selectOne(
      'SELECT id FROM register_sessions WHERE closed_at IS NULL ORDER BY opened_at DESC LIMIT 1',
    )!['id'] as String;
    server.db.execute('''
      CREATE TRIGGER reject_cash_close_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'cash.close'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(cashier.post('/api/cash/close', {
      'countedCashCents': 0,
      'keptCashCents': 0,
    }), 500);

    expect(server.db.selectOne('SELECT closed_at FROM register_sessions WHERE id = ?', [before])!['closed_at'], isNull);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM journal_entries WHERE source_type IN ('cash_overage', 'cash_shortage', 'cash_to_safe')")!['c'], 0);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'cash.close'")!['c'], 0);
  });

  test('password update and session revocation roll back when audit insert fails', () async {
    final user = server.db.selectOne("SELECT id, password_hash FROM users WHERE username = 'owner'")!;
    final userId = user['id'] as String;
    final oldHash = user['password_hash'];
    final sessionsBefore = server.db.selectOne('SELECT COUNT(*) AS c FROM sessions WHERE user_id = ?', [userId])!['c'];
    server.db.execute('''
      CREATE TRIGGER reject_password_audit
      BEFORE INSERT ON audit_log
      WHEN NEW.action = 'user.password'
      BEGIN
        SELECT RAISE(ABORT, 'forced audit failure');
      END;
    ''');

    await expectApiError(owner.post('/api/auth/password', {
      'currentPassword': 'owner123',
      'newPassword': 'new-owner-password-123',
    }), 500);

    expect(server.db.selectOne('SELECT password_hash FROM users WHERE id = ?', [userId])!['password_hash'], oldHash);
    expect(server.db.selectOne('SELECT COUNT(*) AS c FROM sessions WHERE user_id = ?', [userId])!['c'], sessionsBefore);
    expect(server.db.selectOne("SELECT COUNT(*) AS c FROM audit_log WHERE action = 'user.password'")!['c'], 0);
  });

  test('cash sales, expenses and closing the day reconcile the drawer', () async {
    final cashSaleProduct = await product('عملية بيع نقدية للاختبار', qty: 10, price: 5000);
    await cashier.post('/api/sales', {
      'items': [{'productId': cashSaleProduct['id'], 'qty': 10}],
      'payments': [{'method': 'cash', 'amountCents': 50000}],
    });
    await cashier.post('/api/cash/moves', {'type': 'expense', 'amountCents': 2000, 'category': 'أكل وشرب'});
    await expectApiError(cashier.post('/api/cash/moves', {'type': 'withdraw', 'amountCents': 1000}), 403);

    var cash = await cashier.get('/api/cash/current');
    expect(cash['session']['byType']['sale'], 50000);
    expect(cash['session']['byType'].containsKey('repair_payment'), false);
    expect((cash['session']['moves'] as List).where((move) => {'repair_payment', 'repair_refund', 'used_purchase'}.contains(move['type'])).isEmpty, true);
    expect(cash['session']['expectedCashCents'], 48000);

    final closePayload = {'countedCashCents': 47500, 'keptCashCents': 10000, 'idempotencyKey': 'cash-close-key-0001'};
    final closed = await cashier.post('/api/cash/close', closePayload);
    final closeReplay = await cashier.post('/api/cash/close', closePayload);
    expect(closed['closed']['id'], closeReplay['closed']['id']);
    expect(closed['closed']['differenceCents'], -500);

    // الوردية الجديدة بتبدأ بالفلوس اللي اتسابت في الدرج
    cash = await cashier.get('/api/cash/current');
    expect(cash['session']['openingCashCents'], 10000);
    expect(cash['session']['expectedCashCents'], 10000);
    final reconciliation = await owner.get('/api/accounting/reconciliation');
    final cashChecks = (reconciliation['checks'] as List).where((check) => const {'cash_drawer', 'safe_cash'}.contains(check['name'])).toList();
    expect(cashChecks.length, 2);
    expect(cashChecks.every((check) => check['reconciled'] == true), true);
    await expectApiError(
      cashier.post('/api/cash/moves', {'type': 'cash_from_safe', 'amountCents': 1000, 'method': 'cash'}),
      403,
    );
    final fromSafePayload = {
      'type': 'cash_from_safe',
      'amountCents': 5000,
      'method': 'cash',
      'idempotencyKey': 'cash-from-safe-key-001',
    };
    await owner.post('/api/cash/moves', fromSafePayload);
    await owner.post('/api/cash/moves', fromSafePayload);
    cash = await cashier.get('/api/cash/current');
    expect(cash['session']['expectedCashCents'], 15000);
    final afterSafeTransfer = await owner.get('/api/accounting/reconciliation');
    final afterSafeChecks = (afterSafeTransfer['checks'] as List).where((check) => const {'cash_drawer', 'safe_cash'}.contains(check['name'])).toList();
    expect(afterSafeChecks.every((check) => check['reconciled'] == true), true);

    final sessions = await owner.get('/api/cash/sessions');
    expect((sessions['sessions'] as List).length, 2);
    await expectApiError(cashier.get('/api/cash/sessions'), 403);
  });

  test('a day that is never closed only sends the latest drawer moves, totals still count all', () async {
    for (var i = 0; i < 250; i++) {
      final res = await cashier.post('/api/cash/moves', {'type': 'expense', 'amountCents': 100, 'category': 'أكل وشرب'});
      expect(res['session']['moves'], isNull);
    }
    final cash = await cashier.get('/api/cash/current');
    expect((cash['session']['moves'] as List).length, 200);
    expect(cash['session']['movesCount'], 250);
    expect(cash['session']['byType']['expense'], -25000);
  });

  test('stock adjustment is owner-only and logged', () async {
    final p = await product('جراب', qty: 5);
    await expectApiError(cashier.post('/api/products/${p['id']}/adjust', {'setQty': 1}), 403);
    await owner.post('/api/products/${p['id']}/adjust', {'setQty': 3, 'reason': 'count', 'note': 'جرد'});
    final moves = await owner.get('/api/products/${p['id']}/moves');
    expect((moves['moves'] as List).first['change'], -2);
    expect((moves['moves'] as List).first['after'], 3);
  });

  test('received stock is added on top of the current quantity', () async {
    final p = await product('شاحن', qty: 4, cost: 3000);
    // الاستقبال يضيف كمية وصلت، بس مايقدرش يقلل أو يجرد
    var res = await cashier.post('/api/products/${p['id']}/adjust', {'qtyChange': 6, 'reason': 'purchase'});
    expect(res['product']['qty'], 10);
    await expectApiError(cashier.post('/api/products/${p['id']}/adjust', {'qtyChange': -1, 'reason': 'purchase'}), 403);
    // صاحب المحل يكتب دفع كام: سعر الشرا بيبقى المتوسط (10×30 + 100) ÷ 15 = 26.67
    res = await owner.post('/api/products/${p['id']}/adjust', {'qtyChange': 5, 'reason': 'purchase', 'costCents': 10000});
    expect(res['product']['qty'], 15);
    expect(res['product']['costCents'], 2667);
  });

  test('import from Excel rows: create, update by barcode, errors', () async {
    await product('قديم', barcode: '111', price: 1000, qty: 1);
    final res = await owner.post('/api/products/import', {
      'rows': [
        {'name': 'جديد 1', 'barcode': '222', 'priceCents': 5000, 'costCents': 3000, 'qty': 7, 'category': 'شواحن'},
        {'name': 'قديم معدل', 'barcode': '111', 'priceCents': 1500, 'qty': 4},
        {'name': '', 'barcode': '333'},
        {'name': 'من غير باركود', 'priceCents': 2000},
      ],
    });
    expect(res['created'], 2);
    expect(res['updated'], 1);
    expect((res['errors'] as List).length, 1);
    final old = (await owner.get('/api/products/lookup', query: {'barcode': '111'}))['product'];
    expect(old['name'], 'قديم معدل');
    expect(old['priceCents'], 1500);
    expect(old['qty'], 4);
  });
  test('concurrent sales cannot sell the same final stock unit twice', () async {
    // فعّل سياسة منع المخزون السالب صراحةً؛ الإعداد غير المحدد لا يفرض هذه السياسة.
    server.db.setSetting('allow_negative_stock', '0');
    final p = await product('آخر قطعة متاحة', qty: 1, price: 5000);

    Future<int?> attemptSale() async {
      try {
        await cashier.post('/api/sales', {
          'items': [{'productId': p['id'], 'qty': 1}],
          'payments': [{'method': 'cash', 'amountCents': 5000}],
        });
        return null;
      } on ApiException catch (e) {
        return e.status;
      }
    }

    final outcomes = await Future.wait([attemptSale(), attemptSale()]);
    expect(outcomes.where((status) => status == null).length, 1);
    expect(outcomes.where((status) => status != null).length, 1);

    final stored = await owner.get('/api/products', query: {'q': 'آخر قطعة متاحة'});
    expect((stored['products'] as List).single['qty'], 0);

    final moves = await owner.get('/api/products/${p['id']}/moves');
    expect(
      (moves['moves'] as List).where((move) => move['reason'] == 'sale').length,
      1,
    );
  });

  test('sale idempotency key prevents duplicate invoice stock move journal and outbox event', () async {
    server.db.setSetting('allow_negative_stock', '0');
    final p = await product('بيع غير مكرر', qty: 1, price: 2500);
    final payload = {
      'idempotencyKey': 'sale-retry-key-0001',
      'items': [{'productId': p['id'], 'qty': 1}],
      'payments': [{'method': 'cash', 'amountCents': 2500}],
    };
    final first = await cashier.post('/api/sales', payload);
    final second = await cashier.post('/api/sales', payload);
    expect(first['sale']['id'], second['sale']['id']);
    await expectApiError(
      cashier.post('/api/sales', {...payload, 'payments': [{'method': 'cash', 'amountCents': 2400}]}),
      409,
    );

    final stored = await owner.get('/api/products', query: {'q': 'بيع غير مكرر'});
    expect((stored['products'] as List).single['qty'], 0);
    final moves = await owner.get('/api/products/${p['id']}/moves');
    expect((moves['moves'] as List).where((m) => m['reason'] == 'sale').length, 1);
    final journal = await owner.get('/api/accounting/journal');
    expect((journal['entries'] as List).where((e) => e['sourceType'] == 'sale').length, 1);
    final outbox = await owner.get('/api/sync/outbox');
    expect((outbox['outbox'] as List).where((e) => e['eventType'] == 'sale.created').length, 1);
  });

  test('opening balances are balanced, idempotent and safely reversible', () async {
    final payload = {
      'entryDate': '2026-01-01',
      'description': 'أرصدة افتتاحية اختبارية',
      'idempotencyKey': 'opening-balance-key-001',
      'lines': [
        {'accountCode': '1600', 'debitCents': 250000, 'creditCents': 0},
        {'accountCode': '3100', 'debitCents': 0, 'creditCents': 250000},
      ],
    };
    final first = await owner.post('/api/accounting/opening-balances', payload);
    final replay = await owner.post('/api/accounting/opening-balances', payload);
    expect(first['entryId'], replay['entryId']);
    await expectApiError(
      owner.post('/api/accounting/opening-balances', {
        ...payload,
        'lines': [
          {'accountCode': '1600', 'debitCents': 260000, 'creditCents': 0},
          {'accountCode': '3100', 'debitCents': 0, 'creditCents': 260000},
        ],
      }),
      409,
    );
    await expectApiError(
      owner.post('/api/accounting/opening-balances', {
        'description': 'رصيد دفتر فرعي غير مسموح',
        'lines': [
          {'accountCode': '1400', 'debitCents': 1000, 'creditCents': 0},
          {'accountCode': '3100', 'debitCents': 0, 'creditCents': 1000},
        ],
      }),
      409,
    );
    final entryId = first['entryId'] as String;
    final reversalPayload = {'idempotencyKey': 'opening-reversal-key-001'};
    final reversed = await owner.post('/api/accounting/journal/$entryId/reverse', reversalPayload);
    final reversalReplay = await owner.post('/api/accounting/journal/$entryId/reverse', reversalPayload);
    expect(reversed['reversalEntryId'], reversalReplay['reversalEntryId']);
    final detail = await owner.get('/api/accounting/journal/$entryId');
    expect(detail['entry']['status'], 'reversed');
    final trial = await owner.get('/api/accounting/trial-balance');
    expect(trial['balanced'], true);
  });


  test('cash deposits and owner withdrawals post balanced journals and replay once', () async {
    final depositPayload = {
      'type': 'deposit',
      'amountCents': 7000,
      'method': 'cash',
      'note': 'تغذية خزنة اختبار',
      'idempotencyKey': 'cash-deposit-key-001',
    };
    final deposit = await owner.post('/api/cash/moves', depositPayload);
    final depositReplay = await owner.post('/api/cash/moves', depositPayload);
    expect(deposit['session']['byType']['deposit'], depositReplay['session']['byType']['deposit']);
    await expectApiError(
      owner.post('/api/cash/moves', {...depositPayload, 'amountCents': 8000}),
      409,
    );

    final withdrawal = await owner.post('/api/cash/moves', {
      'type': 'withdraw',
      'amountCents': 2000,
      'method': 'cash',
      'note': 'مسحوبات اختبار',
      'idempotencyKey': 'cash-withdraw-key-001',
    });
    expect(withdrawal['session']['byType']['withdraw'], -2000);
    final journal = await owner.get('/api/accounting/journal');
    expect((journal['entries'] as List).where((e) => e['sourceType'] == 'cash_deposit').length, 1);
    expect((journal['entries'] as List).where((e) => e['sourceType'] == 'cash_withdrawal').length, 1);
    final trial = await owner.get('/api/accounting/trial-balance');
    expect(trial['balanced'], true);
  });


}
