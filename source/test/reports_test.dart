import 'dart:io';

import 'package:abdulmalik_erp/src/core/api_client.dart';
import 'package:abdulmalik_erp/src/server/api_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late AbdulmalikErpServer server;
  late ApiClient api;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nasr_reports_');
    server = AbdulmalikErpServer(dataDir: dir.path, requestedPort: 0, cloudSync: false);
    await server.start();
    api = ApiClient('http://127.0.0.1:${server.port}');
    api.token = (await api.post('/api/setup', {
      'shopName': 'محل', 'ownerName': 'أحمد', 'username': 'owner', 'password': 'owner123',
    }))['token'] as String;
  });

  tearDown(() async {
    api.close();
    await server.stop();
    await dir.delete(recursive: true);
  });

  test('supermarket sales, returns, expenses and stock reconcile in reports', () async {
    final product = (await api.post('/api/products', {
      'name': 'جراب',
      'costCents': 3000,
      'priceCents': 7500,
      'qty': 10,
    }))['product'] as Map;
    final sale = await api.post('/api/sales', {
      'items': [{'productId': product['id'], 'qty': 3}],
      'payments': [{'method': 'cash', 'amountCents': 22500}],
    });
    await api.post('/api/sales/${sale['sale']['id']}/return', {
      'items': [{'saleItemId': (sale['items'] as List).single['id'], 'qty': 1}],
    });
    await api.post('/api/cash/moves', {
      'type': 'expense',
      'amountCents': 5000,
      'category': 'مستلزمات المحل',
    });

    final report = await api.get('/api/reports/summary');
    final sales = report['sales'] as Map;
    expect(sales['count'], 1);
    expect(sales['revenueCents'], 15000);
    expect(sales['costCents'], 6000);
    expect(sales['profitCents'], 9000);
    expect((sales['topProducts'] as List).single['qty'], 2);

    expect(report.containsKey('repairs'), false);
    expect(report.containsKey('technicians'), false);
    expect(report.containsKey('used'), false);
    expect((report['daily'] as List).single['sales'], 15000);
    expect(report['expenses']['totalCents'], 5000);
    expect(report['netProfitCents'], 4000);
    expect(report['stock']['valueCents'], 8 * 3000);
  });

  test('reports are owner-only', () async {
    await api.post('/api/users', {
      'name': 'سارة', 'username': 'sara', 'password': 'sara1234', 'role': 'reception',
    });
    final cashier = ApiClient(api.baseUrl);
    cashier.token = (await cashier.post('/api/auth/login', {
      'username': 'sara', 'password': 'sara1234',
    }))['token'] as String;
    try {
      await cashier.get('/api/reports/summary');
      fail('reports should be forbidden to cashier');
    } on ApiException catch (e) {
      expect(e.status, 403);
    } finally {
      cashier.close();
    }
  });
}
