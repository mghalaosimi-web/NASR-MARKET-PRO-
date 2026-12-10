part of 'api_server.dart';

const _customerStaff = {'owner', 'reception'};

/// Customer records are part of supermarket sales, not repair tickets.
extension _CustomerRoutes on AbdulmalikErpServer {
  void _registerCustomerRoutes(Router r) {
    r.get('/api/customers', _authed(_listCustomers, only: _customerStaff));
    r.get('/api/customers/lookup', _authed(_lookupCustomer, only: _customerStaff));
    r.get('/api/customers/<id>', _authed(_getCustomer, only: _customerStaff));
    r.patch('/api/customers/<id>', _authed(_updateCustomer, only: _customerStaff));
  }

  Object? _listCustomers(Request req, AuthUser u) {
    final q = (req.url.queryParameters['q'] ?? '').trim();
    final limit = (int.tryParse(req.url.queryParameters['limit'] ?? '') ?? 50).clamp(1, 200);
    final offset = int.tryParse(req.url.queryParameters['offset'] ?? '') ?? 0;
    final where = <String>[];
    final params = <Object?>[];
    if (q.isNotEmpty) {
      final phone = normalizePhone(q);
      where.add('(c.name LIKE ?${phone.length >= 3 ? ' OR c.phone_norm LIKE ?' : ''})');
      params.add('%$q%');
      if (phone.length >= 3) params.add('%$phone%');
    }
    final rows = db.select(
      'SELECT c.*, COUNT(s.id) AS sales_count, MAX(s.created_at) AS last_sale_at '
      'FROM customers c LEFT JOIN sales s ON s.customer_id = c.id '
      '${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} '
      'GROUP BY c.id ORDER BY COALESCE(MAX(s.created_at), c.created_at) DESC LIMIT ? OFFSET ?',
      [...params, limit, offset],
    );
    return {
      'customers': rows.map((row) => {
        ..._customerJson(row),
        'balanceCents': _customerBalance(row['id'] as String),
      }).toList(),
    };
  }

  Object? _lookupCustomer(Request req, AuthUser u) {
    final phone = normalizePhone(req.url.queryParameters['phone'] ?? '');
    if (phone.length < 6) return {'customer': null};
    final row = db.selectOne(
      'SELECT c.*, (SELECT COUNT(*) FROM sales s WHERE s.customer_id = c.id) AS sales_count, '
      '(SELECT MAX(created_at) FROM sales s WHERE s.customer_id = c.id) AS last_sale_at '
      'FROM customers c WHERE c.phone_norm = ? ORDER BY c.updated_at DESC LIMIT 1',
      [phone],
    );
    return {'customer': row == null ? null : _customerJson(row)};
  }

  Object? _getCustomer(Request req, AuthUser u) {
    final row = db.selectOne(
      'SELECT c.*, (SELECT COUNT(*) FROM sales s WHERE s.customer_id = c.id) AS sales_count, '
      '(SELECT MAX(created_at) FROM sales s WHERE s.customer_id = c.id) AS last_sale_at '
      'FROM customers c WHERE c.id = ?',
      [req.params['id']],
    );
    if (row == null) throw ApiError(404, 'هذا العميل غير موجود');
    return {
      'customer': {
        ..._customerJson(row),
        'balanceCents': _customerBalance(row['id'] as String),
      },
    };
  }

  Future<Object?> _updateCustomer(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final row = db.selectOne('SELECT * FROM customers WHERE id = ?', [id]);
    if (row == null) throw ApiError(404, 'هذا العميل غير موجود');
    final body = await _body(req);
    final name = body.containsKey('name') ? _requiredText(body, 'name', 'اسم العميل') : row['name'] as String;
    final phone = body.containsKey('phone') ? _validPhone(body['phone']) : row['phone'] as String;
    final whatsapp = body.containsKey('whatsapp') ? _optionalText(body, 'whatsapp') : row['whatsapp'] as String?;
    final notes = body.containsKey('notes') ? _optionalText(body, 'notes') : row['notes'] as String?;
    db.transaction(() {
      db.execute(
        'UPDATE customers SET name = ?, phone = ?, phone_norm = ?, whatsapp = ?, notes = ?, updated_at = ? WHERE id = ?',
        [name, phone, normalizePhone(phone), whatsapp, notes, nowIso(), id],
      );
      _audit(u.id, 'customer.update', 'customer', id, name);
    });
    _broadcast('customers');
    return {'customer': _customerJson(db.selectOne(
      'SELECT c.*, (SELECT COUNT(*) FROM sales s WHERE s.customer_id = c.id) AS sales_count, '
      '(SELECT MAX(created_at) FROM sales s WHERE s.customer_id = c.id) AS last_sale_at '
      'FROM customers c WHERE c.id = ?', [id])!)};
  }

  int _customerBalance(String customerId) {
    final sales = db.selectOne(
      'SELECT COALESCE(SUM(total_cents - returned_cents - paid_cents), 0) AS s FROM sales WHERE customer_id = ?',
      [customerId],
    )!['s'] as int;
    final paid = db.selectOne(
      'SELECT COALESCE(SUM(amount_cents), 0) AS s FROM customer_payments WHERE customer_id = ?',
      [customerId],
    )!['s'] as int;
    return sales - paid;
  }

  Map<String, Object?> _customerJson(Map<String, Object?> row) => {
    'id': row['id'],
    'name': row['name'],
    'phone': row['phone'],
    'whatsapp': row['whatsapp'],
    'notes': row['notes'],
    'createdAt': row['created_at'],
    'salesCount': row['sales_count'] ?? 0,
    'lastSaleAt': row['last_sale_at'],
  };

  String _validPhone(Object? raw) {
    final value = (raw as String? ?? '').trim();
    final digits = normalizePhone(value);
    if (digits.length < 6 || digits.length > 15) throw ApiError(400, 'رقم الهاتف غير صحيح');
    return value;
  }
}
