import 'dart:io';

import 'package:abdulmalik_erp/src/core/api_client.dart';
import 'package:abdulmalik_erp/src/server/api_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cloud synchronization stays opt-in and local setup creates no cloud credentials', () async {
    final dir = await Directory.systemTemp.createTemp('nasr_cloud_disabled_');
    final server = AbdulmalikErpServer(
      dataDir: dir.path,
      requestedPort: 0,
      cloudSync: false,
    );
    ApiClient? api;
    try {
      await server.start();
      api = ApiClient('http://127.0.0.1:${server.port}');
      api.token = (await api.post('/api/setup', {
        'shopName': 'سوبر ماركت محلي',
        'ownerName': 'المالك',
        'username': 'owner',
        'password': 'owner123',
      }))['token'] as String;

      expect(server.db.setting('cloud_email'), isNull);
      expect(server.db.setting('cloud_password'), isNull);
      expect(server.db.setting('cloud_refresh_token'), isNull);
      expect((await api.get('/api/shop'))['name'], 'سوبر ماركت محلي');
    } finally {
      api?.close();
      await server.stop();
      await dir.delete(recursive: true);
    }
  });
}
