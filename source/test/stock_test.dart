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
    dir = await Directory.systemTemp.createTemp('fixtrack_stock');
    server = AbdulmalikErpServer(dataDir: dir.path, requestedPort: 0, cloudSync: false);
    await server.start();
    final base = 'http://127.0.0.1:${server.port}';
    owner = ApiClient(base);
    owner.token = (await owner.post('/api/setup', {'shopName': 'محل', 'ownerName': 'أحمد', 'username': 'owner', 'password': 'owner123'}))['token'] as String;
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

  test('supermarket supplier purchase keeps payable, stock, cash and balanced journal', () async {
    final product = (await owner.post('/api/products', {
      'name': 'سكر 1 كجم', 'category': 'مواد غذائية', 'costCents': 1800, 'priceCents': 2200, 'qty': 0,
    }))['product'] as Map;
    final supplier = (await owner.post('/api/suppliers', {
      'name': 'مورد مواد غذائية', 'phone': '770000001',
    }))['supplier'] as Map;

    final response = await cashier.post('/api/purchases', {
      'supplierId': supplier['id'],
      'items': [{'productId': product['id'], 'qty': 20, 'unitCostCents': 1800}],
      'paidCents': 20000,
      'method': 'cash',
    });
    expect(response['purchase']['totalCents'], 36000);
    expect(response['purchase']['dueCents'], 16000);

    final stored = await owner.get('/api/products', query: {'q': 'سكر 1 كجم'});
    expect((stored['products'] as List).single['qty'], 20);
    expect((stored['products'] as List).single['costCents'], 1800);
    final supplierDetail = await cashier.get('/api/suppliers/${supplier['id']}');
    expect(supplierDetail['supplier']['balanceCents'], 16000);

    final cash = await cashier.get('/api/cash/current');
    expect(cash['session']['byType']['purchase_payment'], -20000);

    final journal = await owner.get('/api/accounting/journal');
    final entry = (journal['entries'] as List).singleWhere((item) => item['sourceType'] == 'purchase') as Map;
    expect(entry['debitCents'], entry['creditCents']);
  });

  test('legacy serialized purchases and IMEI endpoints are disabled without deleting historical products', () async {
    final legacy = (await owner.post('/api/products', {
      'name': 'هاتف تاريخي', 'category': 'موبايلات', 'costCents': 1500000, 'priceCents': 1800000, 'qty': 0,
    }))['product'] as Map;
    server.db.execute('UPDATE products SET serialized = 1 WHERE id = ?', [legacy['id']]);

    await expectApiError(owner.post('/api/purchases', {
      'items': [{'productId': legacy['id'], 'unitCostCents': 1500000, 'qty': 1}],
    }), 400);

    final grocery = (await owner.post('/api/products', {
      'name': 'أرز تاريخي', 'category': 'مواد غذائية', 'costCents': 1000, 'priceCents': 1500, 'qty': 0,
    }))['product'] as Map;
    await expectApiError(owner.post('/api/purchases', {
      'items': [{'productId': grocery['id'], 'unitCostCents': 1000, 'qty': 1, 'units': [{'imei': '356789104561234'}]}],
    }), 400);

    await expectApiError(cashier.get('/api/units'), 404);
    await expectApiError(cashier.post('/api/units', {'productId': legacy['id'], 'units': []}), 404);
    await expectApiError(cashier.post('/api/units/buy-used', {}), 404);
    await expectApiError(cashier.get('/api/imei/356789104561234'), 404);

    expect(server.db.selectOne('SELECT id FROM products WHERE id = ?', [legacy['id']]), isNotNull);
    expect(server.db.selectOne('SELECT serialized FROM products WHERE id = ?', [legacy['id']])!['serialized'], 1);
    expect(server.db.selectOne('SELECT id FROM purchases'), isNull);
    expect(server.db.selectOne('SELECT id FROM units'), isNull);
  });

  test('wallets: cash in/out, recharge, commission and drawer effects', () async {
    await expectApiError(cashier.post('/api/wallets', {'name': 'x', 'kind': 'vodafone'}), 403);
    final w = (await owner.post('/api/wallets', {'name': 'فودافون كاش 010', 'kind': 'vodafone', 'balanceCents': 500000}))['wallet'] as Map;
    expect(w['balanceCents'], 500000);

    // إيداع لعميل 1000 + عمولة 10: المحفظة تقل 1000 والدرج يزيد 1010
    var r = await cashier.post('/api/wallets/${w['id']}/txns', {'type': 'cash_in', 'amountCents': 100000, 'commissionCents': 1000, 'customerPhone': '01011111111'});
    expect(r['wallet']['balanceCents'], 400000);
    // سحب لعميل 2000 وعمولة 20: المحفظة تزيد 2000 والدرج يقل 1980
    r = await cashier.post('/api/wallets/${w['id']}/txns', {'type': 'cash_out', 'amountCents': 200000, 'commissionCents': 2000});
    expect(r['wallet']['balanceCents'], 600000);
    // شحن رصيد 50 وعمولة 2
    r = await cashier.post('/api/wallets/${w['id']}/txns', {'type': 'recharge', 'amountCents': 5000, 'commissionCents': 200});
    expect(r['wallet']['balanceCents'], 595000);
    expect(r['wallet']['todayCommissionCents'], 3200);

    await expectApiError(cashier.post('/api/wallets/${w['id']}/txns', {'type': 'cash_in', 'amountCents': 99900000}), 400);
    await expectApiError(cashier.post('/api/wallets/${w['id']}/txns', {'type': 'adjust', 'amountCents': 100}), 403);

    final cash = await cashier.get('/api/cash/current');
    expect(cash['session']['byType']['service'], 101000 - 198000 + 5200);
  });
  test('purchase idempotency prevents duplicate receipt, payable journal and outbox', () async {
    final product = (await owner.post('/api/products', {
      'name': 'شراء مرة واحدة',
      'category': 'مواد غذائية',
      'costCents': 1000,
      'priceCents': 1500,
      'qty': 0,
    }))['product'] as Map<String, dynamic>;
    final payload = {
      'idempotencyKey': 'purchase-retry-key-001',
      'items': [{'productId': product['id'], 'qty': 2, 'unitCostCents': 1000}],
      'paidCents': 2000,
      'method': 'cash',
    };
    final first = await owner.post('/api/purchases', payload);
    final second = await owner.post('/api/purchases', payload);
    expect(first['purchase']['id'], second['purchase']['id']);
    await expectApiError(
      owner.post('/api/purchases', {...payload, 'paidCents': 1500}),
      409,
    );

    final stored = await owner.get('/api/products', query: {'q': 'شراء مرة واحدة'});
    expect((stored['products'] as List).single['qty'], 2);
    final moves = await owner.get('/api/products/${product['id']}/moves');
    expect((moves['moves'] as List).where((m) => m['reason'] == 'purchase').length, 1);
    final journal = await owner.get('/api/accounting/journal');
    expect((journal['entries'] as List).where((e) => e['sourceType'] == 'purchase').length, 1);
    final outbox = await owner.get('/api/sync/outbox');
    expect((outbox['outbox'] as List).where((e) => e['eventType'] == 'purchase.created').length, 1);
  });

}
