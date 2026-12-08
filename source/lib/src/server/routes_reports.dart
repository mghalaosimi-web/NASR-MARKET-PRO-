part of 'api_server.dart';

/// تقارير صاحب المحل: المبيعات، والصيانة، والفنيين، والخدمات، والمصروفات، والمخزون، والديون.
extension _ReportRoutes on AbdulmalikErpServer {
  void _registerReportRoutes(Router r) {
    r.get('/api/reports/summary', _authed(_reportSummary, only: {'owner'}));
  }

  Object? _reportSummary(Request req, AuthUser u) {
    final qp = req.url.queryParameters;
    final from = _validDate(qp['from']) ?? _localDayStartUtc();
    final to = _validDate(qp['to']) ?? _localDayStartUtc(1);
    return {'from': from, 'to': to, ...buildReport(from, to)};
  }

  /// بيحسب التقرير لفترة (UTC ISO). بيستخدمه كمان ملخص الفروع.
  Map<String, Object?> buildReport(String from, String to) {
    int sum(String sql, [List<Object?> params = const []]) => (db.selectOne(sql, params)!.values.first as int?) ?? 0;
    final range = [from, to];

    // ---------------- المبيعات
    final salesRow = db.selectOne(
      'SELECT COUNT(*) AS c, COALESCE(SUM(total_cents - returned_cents), 0) AS revenue, COALESCE(SUM(discount_cents), 0) AS discount, '
      'COALESCE(SUM(returned_cents), 0) AS returned FROM sales WHERE created_at >= ? AND created_at < ?',
      range,
    )!;
    final salesCost = sum(
      'SELECT COALESCE(SUM(CAST((i.cost_cents * (i.base_qty_milli - i.returned_base_qty_milli) + 500) / 1000 AS INTEGER)), 0) FROM sale_items i JOIN sales s ON s.id = i.sale_id '
      'WHERE s.created_at >= ? AND s.created_at < ?',
      range,
    );
    final salesRevenue = salesRow['revenue'] as int;
    final topProducts = db.select(
      'SELECT i.name, SUM((i.qty_milli - i.returned_qty_milli) / 1000.0) AS qty, '
      'SUM(CAST(((i.qty_milli - i.returned_qty_milli) * i.unit_price_cents + 500) / 1000 AS INTEGER)) AS revenue, '
      'SUM(CAST(((i.qty_milli - i.returned_qty_milli) * i.unit_price_cents + 500) / 1000 AS INTEGER)) - '
      'SUM(CAST((i.cost_cents * (i.base_qty_milli - i.returned_base_qty_milli) + 500) / 1000 AS INTEGER)) AS profit FROM sale_items i JOIN sales s ON s.id = i.sale_id '
      'WHERE s.created_at >= ? AND s.created_at < ? GROUP BY i.product_id, i.name HAVING qty > 0 ORDER BY revenue DESC LIMIT 15',
      range,
    );
    final byCashier = db.select(
      'SELECT u.name, COUNT(*) AS count, SUM(s.total_cents - s.returned_cents) AS revenue FROM sales s LEFT JOIN users u ON u.id = s.user_id '
      'WHERE s.created_at >= ? AND s.created_at < ? GROUP BY s.user_id ORDER BY revenue DESC',
      range,
    );

    // ---------------- الخدمات والمحافظ
    final commissions = sum('SELECT COALESCE(SUM(commission_cents), 0) FROM wallet_txns WHERE created_at >= ? AND created_at < ?', range);
    final byWallet = db.select(
      'SELECT w.name, COUNT(t.id) AS count, COALESCE(SUM(t.commission_cents), 0) AS commission FROM wallet_txns t JOIN wallets w ON w.id = t.wallet_id '
      "WHERE t.created_at >= ? AND t.created_at < ? AND t.type NOT IN ('adjust', 'topup', 'withdraw') GROUP BY w.id ORDER BY commission DESC",
      range,
    );

    // ---------------- المصروفات
    final expenses = -sum("SELECT COALESCE(SUM(amount_cents), 0) FROM cash_moves WHERE type = 'expense' AND created_at >= ? AND created_at < ?", range);
    final byCategory = db.select(
      "SELECT COALESCE(category, note, 'أخرى') AS name, -SUM(amount_cents) AS total FROM cash_moves WHERE type = 'expense' AND created_at >= ? AND created_at < ? "
      'GROUP BY COALESCE(category, note) ORDER BY total DESC',
      range,
    );
    final cashDiff = sum(
      'SELECT COALESCE(SUM(counted_cash_cents - expected_cash_cents), 0) FROM register_sessions WHERE closed_at >= ? AND closed_at < ? AND counted_cash_cents IS NOT NULL',
      range,
    );

    // ---------------- يوم بيوم (للرسم)
    final daily = <String, Map<String, int>>{};
    void addDaily(String sql, String key) {
      for (final r in db.select(sql, range)) {
        daily.putIfAbsent(r['d'] as String, () => {'sales': 0, 'expenses': 0})[key] = (r['v'] as int?) ?? 0;
      }
    }

    addDaily("SELECT date(created_at, 'localtime') AS d, SUM(total_cents - returned_cents) AS v FROM sales WHERE created_at >= ? AND created_at < ? GROUP BY d", 'sales');
    addDaily("SELECT date(created_at, 'localtime') AS d, -SUM(amount_cents) AS v FROM cash_moves WHERE type = 'expense' AND created_at >= ? AND created_at < ? GROUP BY d", 'expenses');

    // ---------------- المخزون والذمم (الأرصدة الحالية، وليست مقيدة بالفترة)
    final stockValue = sum('SELECT COALESCE(SUM(CAST((qty_milli * cost_cents + 500) / 1000 AS INTEGER)), 0) FROM products WHERE active = 1 AND track_stock = 1 AND qty_milli > 0 AND serialized = 0');
    final deadStock = db.select(
      'SELECT p.name, p.qty_milli / 1000.0 AS qty, CAST((p.qty_milli * p.cost_cents + 500) / 1000 AS INTEGER) AS value FROM products p WHERE p.active = 1 AND p.track_stock = 1 AND p.qty_milli > 0 AND p.serialized = 0 '
      'AND NOT EXISTS (SELECT 1 FROM sale_items i JOIN sales s ON s.id = i.sale_id WHERE i.product_id = p.id AND s.created_at >= ?) '
      'AND p.created_at < ? ORDER BY value DESC LIMIT 20',
      [DateTime.now().toUtc().subtract(const Duration(days: 60)).toIso8601String(), DateTime.now().toUtc().subtract(const Duration(days: 60)).toIso8601String()],
    );
    final lowStock = db.select('SELECT name, qty_milli / 1000.0 AS qty, low_stock FROM products WHERE active = 1 AND track_stock = 1 AND serialized = 0 AND qty_milli <= low_stock * 1000 ORDER BY qty_milli LIMIT 30');
    final debtors = <Map<String, Object?>>[];
    for (final c in db.select('SELECT id, name, phone FROM customers')) {
      final b = _customerBalance(c['id'] as String);
      if (b > 0) debtors.add({'name': c['name'], 'phone': c['phone'], 'balanceCents': b});
    }
    debtors.sort((a, b) => (b['balanceCents'] as int).compareTo(a['balanceCents'] as int));
    final suppliers = <Map<String, Object?>>[];
    for (final s in db.select('SELECT id, name FROM suppliers WHERE active = 1')) {
      final b = _supplierBalance(s['id'] as String);
      if (b > 0) suppliers.add({'name': s['name'], 'balanceCents': b});
    }

    final salesProfit = salesRevenue - salesCost;
    return {
      'sales': {
        'count': salesRow['c'],
        'revenueCents': salesRevenue,
        'costCents': salesCost,
        'profitCents': salesProfit,
        'discountCents': salesRow['discount'],
        'returnsCents': salesRow['returned'],
        'topProducts': topProducts,
        'byCashier': byCashier,
      },
      'services': {'commissionCents': commissions, 'byWallet': byWallet},
      'used': {'bought': usedBought['c'], 'boughtCents': usedBought['s']},
      'expenses': {'totalCents': expenses, 'byCategory': byCategory},
      'cashDifferenceCents': cashDiff,
      'netProfitCents': salesProfit - expenses,
      'daily': (daily.entries.toList()..sort((a, b) => a.key.compareTo(b.key))).map((e) => {'date': e.key, ...e.value}).toList(),
      'stock': {'valueCents': stockValue, 'deadStock': deadStock, 'lowStock': lowStock},
      'receivables': {'totalCents': debtors.fold<int>(0, (s, d) => s + (d['balanceCents'] as int)), 'customers': debtors.take(30).toList()},
      'payables': {'totalCents': suppliers.fold<int>(0, (s, d) => s + (d['balanceCents'] as int)), 'suppliers': suppliers},
    };
  }
}
