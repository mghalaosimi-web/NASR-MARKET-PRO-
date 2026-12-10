part of 'api_server.dart';

/// Endpoints مشتركة لواجهة السوبرماركت، مستقلة عن نظام تذاكر الصيانة.
extension _RetailRoutes on AbdulmalikErpServer {
  void _registerRetailRoutes(Router r) {
    r.get('/api/staff', _authed(_listRetailStaff, only: _cashStaff));
    r.get('/api/dashboard', _authed(_retailDashboard, only: _cashStaff));
  }

  Object? _listRetailStaff(Request req, AuthUser u) {
    final rows = db.select("SELECT id, name, role FROM users WHERE active = 1 AND role <> 'technician' ORDER BY name");
    return {'staff': rows};
  }

  Object? _retailDashboard(Request req, AuthUser u) {
    final todayStart = _retailDayStartUtc();
    final sales = db.selectOne(
      'SELECT COUNT(*) AS c, COALESCE(SUM(total_cents - returned_cents), 0) AS s FROM sales WHERE created_at >= ?',
      [todayStart],
    )!;
    final collected = db.selectOne(
      'SELECT COALESCE(SUM(paid_cents - returned_cents), 0) AS s FROM sales WHERE created_at >= ?',
      [todayStart],
    )!['s'];
    final lowStock = db.selectOne(
      'SELECT COUNT(*) AS c FROM products WHERE active = 1 AND track_stock = 1 AND serialized = 0 AND qty <= low_stock',
    )!['c'];
    return {
      'salesTodayCount': sales['c'],
      'salesTodayCents': sales['s'],
      'salesCollectedTodayCents': collected,
      'lowStockCount': lowStock,
    };
  }

  String _retailDayStartUtc() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).toUtc().toIso8601String();
  }
}
