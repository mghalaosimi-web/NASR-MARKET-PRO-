import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/realtime.dart';
import '../../core/session.dart';

class DashboardStats {
  DashboardStats(Map<String, dynamic> json)
      : salesTodayCount = json['salesTodayCount'] as int? ?? 0,
        salesTodayCents = json['salesTodayCents'] as int? ?? 0,
        salesCollectedTodayCents = json['salesCollectedTodayCents'] as int? ?? 0,
        lowStockCount = json['lowStockCount'] as int? ?? 0;

  final int salesTodayCount;
  final int salesTodayCents;
  final int salesCollectedTodayCents;
  final int lowStockCount;
}

final dashboardProvider = FutureProvider.autoDispose<DashboardStats>((ref) async {
  refreshOn(ref, 'sales');
  refreshOn(ref, 'products');
  final api = ref.watch(sessionProvider).value!.api!;
  return DashboardStats(await api.get('/api/dashboard'));
});
