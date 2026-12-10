import 'dart:io';

import 'package:abdulmalik_erp/src/core/api_client.dart';
import 'package:abdulmalik_erp/src/server/api_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('open edition', () {
    late Directory dir;
    late AbdulmalikErpServer server;
    late ApiClient api;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('nasr_open_edition_');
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

    Future<void> recordSale(String name) async {
      final product = (await api.post('/api/products', {
        'name': name,
        'costCents': 1000,
        'priceCents': 2000,
        'qty': 5,
      }))['product'] as Map;
      await api.post('/api/sales', {
        'items': [{'productId': product['id'], 'qty': 1}],
        'payments': [{'method': 'cash', 'amountCents': 2000}],
      });
    }

    test('new shop is open with no expiry and normal supermarket work remains enabled', () async {
      final status = await api.get('/api/license');
      expect(status['state'], 'active');
      expect(status['plan'], 'open');
      expect(status['expiresAt'], isNull);
      expect(status['devices'], 999);

      await recordSale('صنف قبل تغيير الساعة');
      server.db.setSetting('trial_started', DateTime.now().toUtc().subtract(const Duration(days: 900)).toIso8601String());
      server.db.setSetting('license_clock', DateTime.now().toUtc().add(const Duration(days: 900)).toIso8601String());

      expect((await api.get('/api/license'))['state'], 'active');
      await recordSale('صنف بعد تغيير الساعة');
      expect((await api.get('/api/sales'))['sales'].length, 2);
    });

    test('clock changes do not restrict the open edition', () async {
      server.db.setSetting('license_clock', DateTime.now().toUtc().add(const Duration(days: 10)).toIso8601String());
      expect((await api.get('/api/license'))['state'], 'active');
      await recordSale('بيع بعد تغيير الساعة');
    });
  });
}
