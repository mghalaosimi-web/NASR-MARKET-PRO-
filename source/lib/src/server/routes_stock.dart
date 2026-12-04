part of 'api_server.dart';

/// الموردون، وفواتير الشراء، والأجهزة بأرقام IMEI، وشراء الأجهزة المستعملة، والملفات (صور الهويات).
extension _StockRoutes on AbdulmalikErpServer {
  void _registerStockRoutes(Router r) {
    r.get('/api/suppliers', _authed(_listSuppliers, only: _cashStaff));
    r.post('/api/suppliers', _authed(_createSupplier, only: _cashStaff));
    r.get('/api/suppliers/<id>', _authed(_getSupplier, only: _cashStaff));
    r.patch('/api/suppliers/<id>', _authed(_updateSupplier, only: _cashStaff));
    r.post('/api/suppliers/<id>/payments', _authed(_paySupplier, only: _cashStaff));
    r.post('/api/suppliers/<id>/refunds', _authed(_refundSupplier, only: {'owner'}));

    r.get('/api/purchases', _authed(_listPurchases, only: _cashStaff));
    r.post('/api/purchases', _authed(_createPurchase, only: _cashStaff));
    r.get('/api/purchases/<id>', _authed(_getPurchase, only: _cashStaff));
    r.post('/api/purchases/<id>/return', _authed(_returnPurchase, only: {'owner'}));

    r.get('/api/units', _authed(_listUnits));
    r.post('/api/units', _authed(_addUnits, only: _cashStaff));
    r.patch('/api/units/<id>', _authed(_updateUnit, only: _cashStaff));
    r.post('/api/units/buy-used', _authed(_buyUsed, only: _cashStaff));
    r.get('/api/imei/<imei>', _authed(_imeiHistory));

    r.post('/api/files', _authed(_uploadFile, only: _cashStaff));
    r.get('/api/files/<id>', _authed(_downloadFile, only: _cashStaff));
  }

  // ================================================================ suppliers

  int _supplierBalance(String id) {
    final bought = db.selectOne('SELECT COALESCE(SUM(total_cents), 0) AS s FROM purchases WHERE supplier_id = ?', [id])!['s'] as int;
    final paidOnInvoices = db.selectOne('SELECT COALESCE(SUM(paid_cents), 0) AS s FROM purchases WHERE supplier_id = ?', [id])!['s'] as int;
    final paid = db.selectOne('SELECT COALESCE(SUM(amount_cents), 0) AS s FROM supplier_payments WHERE supplier_id = ?', [id])!['s'] as int;
    final returned = db.selectOne('SELECT COALESCE(SUM(total_cents), 0) AS s FROM purchase_returns WHERE supplier_id = ?', [id])!['s'] as int;
    final refunded = db.selectOne('SELECT COALESCE(SUM(amount_cents), 0) AS s FROM supplier_refunds WHERE supplier_id = ?', [id])!['s'] as int;
    return bought - paidOnInvoices - paid - returned + refunded;
  }

  Map<String, Object?> _supplierJson(Map<String, Object?> s) => {
        'id': s['id'],
        'name': s['name'],
        'phone': s['phone'],
        'notes': s['notes'],
        'balanceCents': _supplierBalance(s['id'] as String),
      };

  Object? _listSuppliers(Request req, AuthUser u) {
    final rows = db.select('SELECT * FROM suppliers WHERE active = 1 ORDER BY name COLLATE NOCASE');
    return {'suppliers': rows.map(_supplierJson).toList()};
  }

  Future<Object?> _createSupplier(Request req, AuthUser u) async {
    final body = await _body(req);
    final id = _uuid.v4();
    final now = nowIso();
    db.execute(
      'INSERT INTO suppliers(id, name, phone, notes, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?)',
      [id, _requiredText(body, 'name', 'اسم المورد'), _optionalText(body, 'phone'), _optionalText(body, 'notes'), now, now],
    );
    _broadcast('suppliers');
    return {'supplier': _supplierJson(db.selectOne('SELECT * FROM suppliers WHERE id = ?', [id])!)};
  }

  Future<Object?> _updateSupplier(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final s = db.selectOne('SELECT * FROM suppliers WHERE id = ?', [id]);
    if (s == null) throw ApiError(404, 'هذا المورد غير موجود');
    final body = await _body(req);
    db.execute(
      'UPDATE suppliers SET name = ?, phone = ?, notes = ?, active = ?, updated_at = ? WHERE id = ?',
      [
        body.containsKey('name') ? _requiredText(body, 'name', 'اسم المورد') : s['name'],
        body.containsKey('phone') ? _optionalText(body, 'phone') : s['phone'],
        body.containsKey('notes') ? _optionalText(body, 'notes') : s['notes'],
        body['active'] == false ? 0 : 1,
        nowIso(),
        id,
      ],
    );
    _broadcast('suppliers');
    return {'supplier': _supplierJson(db.selectOne('SELECT * FROM suppliers WHERE id = ?', [id])!)};
  }

  Object? _getSupplier(Request req, AuthUser u) {
    final id = req.params['id']!;
    final s = db.selectOne('SELECT * FROM suppliers WHERE id = ?', [id]);
    if (s == null) throw ApiError(404, 'هذا المورد غير موجود');
    final purchases = db.select('$_purchaseSelect WHERE p.supplier_id = ? ORDER BY p.created_at DESC LIMIT 200', [id]);
    final payments = db.select(
      'SELECT sp.*, u.name AS user_name FROM supplier_payments sp LEFT JOIN users u ON u.id = sp.user_id WHERE sp.supplier_id = ? ORDER BY sp.created_at DESC',
      [id],
    );
    final refunds = db.select(
      'SELECT sr.*, u.name AS user_name FROM supplier_refunds sr LEFT JOIN users u ON u.id = sr.user_id WHERE sr.supplier_id = ? ORDER BY sr.created_at DESC',
      [id],
    );
    return {
      'supplier': _supplierJson(s),
      'purchases': purchases.map(_purchaseSummary).toList(),
      'payments': payments
          .map((p) => {'amountCents': p['amount_cents'], 'method': p['method'], 'note': p['note'], 'userName': p['user_name'], 'createdAt': p['created_at']})
          .toList(),
      'refunds': refunds.map((r) => {
        'id': r['id'], 'purchaseReturnId': r['purchase_return_id'],
        'amountCents': r['amount_cents'], 'method': r['method'],
        'note': r['note'], 'userName': r['user_name'], 'createdAt': r['created_at'],
      }).toList(),
    };
  }

  Future<Object?> _paySupplier(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final s = db.selectOne('SELECT * FROM suppliers WHERE id = ?', [id]);
    if (s == null) throw ApiError(404, 'هذا المورد غير موجود');
    final body = await _body(req);
    final amount = _cents(body['amountCents'], 'المبلغ');
    if (amount <= 0) throw ApiError(400, 'يُرجى إدخال المبلغ');
    final method = PaymentMethod.parse(body['method'] as String?);
    final key = _validatedIdempotencyKey(body);
    final paymentId = _uuid.v4();
    var paymentReplayed = false;
    final result = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('supplier_payment:$id', key, body);
        if (replay != null) { paymentReplayed = true; return replay; }
      }
      db.execute(
        'INSERT INTO supplier_payments(id, supplier_id, amount_cents, method, note, user_id, created_at) VALUES(?, ?, ?, ?, ?, ?, ?)',
        [paymentId, id, amount, method.name, _optionalText(body, 'note'), u.id, nowIso()],
      );
      _cashMove('supplier_payment', -amount, method, userId: u.id, refType: 'supplier', refId: id, note: s['name'] as String);
      _postJournal(
        sourceType: 'supplier_payment',
        sourceId: paymentId,
        description: 'دفعة إلى المورد ${s['name']}',
        lines: [
          {'accountCode': '2100', 'debitCents': amount, 'creditCents': 0, 'description': 'تخفيض رصيد المورد'},
          {'accountCode': _paymentAccount(method), 'debitCents': 0, 'creditCents': amount, 'description': 'سداد للمورد'},
        ],
        userId: u.id,
      );
      _recordOutbox('supplier.payment', paymentId, {'supplierId': id, 'amountCents': amount, 'method': method.name});
      final response = <String, Object?>{'supplier': _supplierJson(s)};
      if (key != null) _rememberIdempotency('supplier_payment:$id', key, body, response);
      return response;
    });
    if (!paymentReplayed) {
      _audit(u.id, 'supplier.payment', 'supplier', id, '${s['name']}: ${_money(amount)}');
      _broadcast('suppliers');
      _broadcast('cash');
    }
    return result;
  }

  Future<Object?> _refundSupplier(Request req, AuthUser u) async {
    final supplierId = req.params['id']!;
    final body = await _body(req);
    final returnId = body['purchaseReturnId'];
    if (returnId is! String || returnId.trim().isEmpty) throw ApiError(400, 'حدد مستند مرتجع الشراء');
    final amount = _cents(body['amountCents'], 'مبلغ الاسترداد');
    if (amount <= 0) throw ApiError(400, 'مبلغ الاسترداد يجب أن يكون أكبر من صفر');
    final method = PaymentMethod.parse(body['method'] as String?);
    final key = _validatedIdempotencyKey(body);
    final idempotencyBody = <String, dynamic>{...body, '_supplierId': supplierId};
    final refundId = _uuid.v4();
    var refundReplayed = false;
    final result = db.transaction(() {
      final replay = key == null ? null : _idempotencyReplay('supplier_refund', key, idempotencyBody);
      if (replay != null) { refundReplayed = true; return replay; }
      final supplier = db.selectOne('SELECT * FROM suppliers WHERE id = ?', [supplierId]);
      if (supplier == null) throw ApiError(404, 'هذا المورد غير موجود');
      final purchaseReturn = db.selectOne(
        'SELECT * FROM purchase_returns WHERE id = ? AND supplier_id = ?',
        [returnId, supplierId],
      );
      if (purchaseReturn == null) throw ApiError(404, 'مستند مرتجع الشراء غير موجود لهذا المورد');
      final alreadyRefunded = db.selectOne(
        'SELECT COALESCE(SUM(amount_cents), 0) AS amount FROM supplier_refunds WHERE purchase_return_id = ?',
        [returnId],
      )!['amount'] as int;
      final remaining = (purchaseReturn['total_cents'] as int) - alreadyRefunded;
      final supplierCreditAvailable = (-_supplierBalance(supplierId)).clamp(0, remaining);
      if (amount > remaining || amount > supplierCreditAvailable) {
        throw ApiError(409, 'مبلغ الاسترداد يتجاوز رصيد المورد الدائن المتاح بعد تسوية المستحقات');
      }
      final now = nowIso();
      db.execute(
        'INSERT INTO supplier_refunds(id, supplier_id, purchase_return_id, amount_cents, method, idempotency_key, note, user_id, created_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [refundId, supplierId, returnId, amount, method.name, key, _optionalText(body, 'note'), u.id, now],
      );
      _cashMove('supplier_refund', amount, method, userId: u.id, refType: 'purchase_return', refId: returnId, note: 'استرداد من المورد ${supplier['name']}');
      _postJournal(
        sourceType: 'supplier_refund',
        sourceId: refundId,
        description: 'استرداد نقدي من المورد ${supplier['name']}',
        lines: [
          {'accountCode': _paymentAccount(method), 'debitCents': amount, 'creditCents': 0, 'description': 'مبلغ مسترد من المورد'},
          {'accountCode': '2100', 'debitCents': 0, 'creditCents': amount, 'description': 'تسوية رصيد المورد'},
        ],
        userId: u.id,
      );
      _recordOutbox('supplier.refunded', refundId, {
        'supplierId': supplierId, 'purchaseReturnId': returnId,
        'amountCents': amount, 'method': method.name,
      });
      final response = <String, Object?>{
        'refund': {'id': refundId, 'purchaseReturnId': returnId, 'amountCents': amount, 'method': method.name},
        'supplierBalanceCents': _supplierBalance(supplierId),
      };
      if (key != null) _rememberIdempotency('supplier_refund', key, idempotencyBody, response);
      return response;
    });
    if (!refundReplayed) {
      _audit(u.id, 'supplier.refund', 'supplier', supplierId, '${_money(amount)}');
      _broadcast('suppliers');
      _broadcast('cash');
    }
    return result;
  }

  // ================================================================ purchases

  static const _purchaseSelect = '''
    SELECT p.*, s.name AS supplier_name, u.name AS user_name,
           (SELECT COUNT(*) FROM purchase_items i WHERE i.purchase_id = p.id) AS items_count,
           (SELECT COALESCE(SUM(pr.total_cents), 0) FROM purchase_returns pr WHERE pr.purchase_id = p.id) AS returned_cents
    FROM purchases p LEFT JOIN suppliers s ON s.id = p.supplier_id LEFT JOIN users u ON u.id = p.user_id''';

  Map<String, Object?> _purchaseSummary(Map<String, Object?> p) => {
        'id': p['id'],
        'number': p['number'],
        'supplierId': p['supplier_id'],
        'supplierName': p['supplier_name'],
        'totalCents': p['total_cents'],
        'paidCents': p['paid_cents'],
        'returnedCents': p['returned_cents'] ?? 0,
        'dueCents': (p['total_cents'] as int) - (p['paid_cents'] as int) - (p['returned_cents'] as int? ?? 0),
        'itemsCount': p['items_count'],
        'note': p['note'],
        'userName': p['user_name'],
        'createdAt': p['created_at'],
      };

  Object? _listPurchases(Request req, AuthUser u) {
    final rows = db.select('$_purchaseSelect ORDER BY p.created_at DESC LIMIT 200');
    return {'purchases': rows.map(_purchaseSummary).toList()};
  }

  Object? _getPurchase(Request req, AuthUser u) {
    final p = db.selectOne('$_purchaseSelect WHERE p.id = ?', [req.params['id']]);
    if (p == null) throw ApiError(404, 'هذه الفاتورة غير موجودة');
    final items = db.select('SELECT * FROM purchase_items WHERE purchase_id = ? ORDER BY rowid', [p['id']]);
    final units = db.select('SELECT product_id, imei, color, storage FROM units WHERE purchase_id = ?', [p['id']]);
    return {
      'purchase': _purchaseSummary(p),
      'items': items
          .map((i) => {
                'id': i['id'],
                'productId': i['product_id'],
                'name': i['name'],
                'qty': i['qty'],
                'qtyMilli': i['qty_milli'],
                'baseQtyMilli': i['base_qty_milli'],
                'baseUnitCostCents': i['base_unit_cost_cents'],
                'returnedQtyMilli': i['returned_qty_milli'],
                'returnedBaseQtyMilli': i['returned_base_qty_milli'],
                'productUnitId': i['product_unit_id'],
                'batchId': i['batch_id'],
                'unitCostCents': i['unit_cost_cents'],
                'imeis': units.where((x) => x['product_id'] == i['product_id']).map((x) => x['imei']).toList(),
              })
          .toList(),
    };
  }

  /// فاتورة شراء من مورد: تُضاف البضاعة إلى المخزون، وتُسجّل الأجهزة بأرقام IMEI، ويُخصم المبلغ المدفوع من الصندوق.
  Future<Object?> _returnPurchase(Request req, AuthUser u) async {
    final purchaseId = req.params['id']!;
    final body = await _body(req);
    final key = _validatedIdempotencyKey(body);
    final idempotencyBody = <String, dynamic>{...body, '_purchaseId': purchaseId};
    final returnId = _uuid.v4();
    var replayed = false;
    final response = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('purchase_return', key, idempotencyBody);
        if (replay != null) { replayed = true; return replay; }
      }
      final purchase = db.selectOne('SELECT * FROM purchases WHERE id = ?', [purchaseId]);
      if (purchase == null) throw ApiError(404, 'فاتورة الشراء غير موجودة');
      final rawItems = body['items'];
      if (rawItems is! List || rawItems.isEmpty) throw ApiError(400, 'حدد أصناف وكميات المرتجع');
      final plan = <({Map<String, Object?> item, int qtyMilli, int baseQtyMilli, int supplierValue, int inventoryValue})>[];
      final seenItems = <String>{};
      var total = 0;
      var inventoryValue = 0;
      for (final raw in rawItems) {
        if (raw is! Map || raw['purchaseItemId'] is! String) throw ApiError(400, 'بيانات بند المرتجع غير صحيحة');
        final itemId = raw['purchaseItemId'] as String;
        if (!seenItems.add(itemId)) throw ApiError(400, 'لا تكرر بند الشراء نفسه في مستند المرتجع');
        final item = db.selectOne('SELECT * FROM purchase_items WHERE id = ? AND purchase_id = ?', [itemId, purchaseId]);
        if (item == null) throw ApiError(400, 'البند غير موجود في فاتورة الشراء');
        final qtyMilli = raw['quantityMilli'] is int
            ? raw['quantityMilli'] as int
            : (raw['qty'] is int ? (raw['qty'] as int) * 1000 : 0);
        final purchasedQtyMilli = item['qty_milli'] as int;
        final alreadyReturned = item['returned_qty_milli'] as int;
        if (qtyMilli <= 0 || qtyMilli > purchasedQtyMilli - alreadyReturned) {
          throw ApiError(400, 'كمية المرتجع تتجاوز الكمية المشتراة المتبقية');
        }
        final purchasedBase = item['base_qty_milli'] as int;
        final converted = qtyMilli * purchasedBase;
        if (converted % purchasedQtyMilli != 0) throw ApiError(400, 'كمية المرتجع لا تتوافق مع دقة وحدة الشراء');
        final baseQtyMilli = converted ~/ purchasedQtyMilli;
        final supplierValue = (baseQtyMilli * (item['base_unit_cost_cents'] as int) + 500) ~/ 1000;
        final product = db.selectOne('SELECT cost_cents FROM products WHERE id = ?', [item['product_id']]);
        if (product == null) throw ApiError(409, 'الصنف المرتبط بفاتورة الشراء لم يعد موجوداً');
        final invValue = (baseQtyMilli * (product['cost_cents'] as int) + 500) ~/ 1000;
        if (item['batch_id'] != null) {
          final batch = db.selectOne('SELECT qty_milli FROM product_batches WHERE id = ?', [item['batch_id']]);
          if (batch == null || (batch['qty_milli'] as int) < baseQtyMilli) {
            throw ApiError(409, 'رصيد دفعة الشراء لا يكفي لمرتجع المورد');
          }
        } else {
          final stock = db.selectOne(
            'SELECT qty_milli FROM warehouse_stock WHERE warehouse_id = ? AND product_id = ?',
            ['default-warehouse', item['product_id']],
          );
          if (stock == null || (stock['qty_milli'] as int) < baseQtyMilli) {
            throw ApiError(409, 'رصيد المستودع الرئيسي أقل من كمية المرتجع؛ انقل الكمية أولاً إلى المستودع الرئيسي');
          }
        }
        plan.add((item: item, qtyMilli: qtyMilli, baseQtyMilli: baseQtyMilli, supplierValue: supplierValue, inventoryValue: invValue));
        total += supplierValue;
        inventoryValue += invValue;
      }
      final now = nowIso();
      final number = db.selectOne('SELECT COALESCE(MAX(return_no), 0) + 1 AS n FROM purchase_returns')!['n'] as int;
      db.execute(
        'INSERT INTO purchase_returns(id, return_no, purchase_id, supplier_id, total_cents, note, user_id, created_at, idempotency_key) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [returnId, number, purchaseId, purchase['supplier_id'], total, _optionalText(body, 'note'), u.id, now, key],
      );
      for (final entry in plan) {
        final item = entry.item;
        final productId = item['product_id'] as String;
        final batchId = item['batch_id'] as String?;
        if (batchId != null) {
          final batch = db.selectOne('SELECT * FROM product_batches WHERE id = ?', [batchId])!;
          final warehouseId = batch['warehouse_id'] as String;
          final batchAfter = (batch['qty_milli'] as int) - entry.baseQtyMilli;
          final product = db.selectOne('SELECT qty_milli FROM products WHERE id = ?', [productId])!;
          final productAfter = (product['qty_milli'] as int) - entry.baseQtyMilli;
          if (productAfter < 0) throw ApiError(409, 'لا يمكن أن يصبح رصيد المنتج سالباً');
          db.execute('UPDATE product_batches SET qty_milli = ?, status = ?, updated_at = ? WHERE id = ?',
              [batchAfter, batchAfter == 0 ? 'closed' : batch['status'], now, batchId]);
          db.execute('UPDATE products SET qty_milli = ?, qty = ?, updated_at = ? WHERE id = ?',
              [productAfter, productAfter ~/ 1000, now, productId]);
          db.execute('UPDATE warehouse_stock SET qty_milli = qty_milli - ?, updated_at = ? WHERE warehouse_id = ? AND product_id = ?',
              [entry.baseQtyMilli, now, warehouseId, productId]);
          db.execute(
            'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
            'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [productId, -(entry.baseQtyMilli ~/ 1000), productAfter ~/ 1000, -entry.baseQtyMilli, productAfter, warehouseId, batchId, 'return_supplier', 'purchase_return', returnId, 'مرتجع شراء رقم $number', u.id, now],
          );
        } else {
          _moveStockMilli(productId, -entry.baseQtyMilli, 'return_supplier', refType: 'purchase_return', refId: returnId, userId: u.id);
        }
        db.execute(
          'UPDATE purchase_items SET returned_qty_milli = returned_qty_milli + ?, returned_base_qty_milli = returned_base_qty_milli + ? WHERE id = ?',
          [entry.qtyMilli, entry.baseQtyMilli, item['id']],
        );
        db.execute(
          'INSERT INTO purchase_return_items(id, purchase_return_id, purchase_item_id, product_id, batch_id, quantity_milli, base_quantity_milli, unit_cost_cents, base_unit_cost_cents) '
          'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [_uuid.v4(), returnId, item['id'], productId, batchId, entry.qtyMilli, entry.baseQtyMilli, item['unit_cost_cents'], item['base_unit_cost_cents']],
        );
      }
      final journalLines = <Map<String, Object?>>[
        if (total > 0) {'accountCode': '2100', 'debitCents': total, 'creditCents': 0, 'description': 'تخفيض مستحق المورد'},
        if (inventoryValue > 0) {'accountCode': '1300', 'debitCents': 0, 'creditCents': inventoryValue, 'description': 'إخراج بضاعة مرتجعة للمورد'},
        if (total > inventoryValue) {'accountCode': '4200', 'debitCents': 0, 'creditCents': total - inventoryValue, 'description': 'فرق سعر مردودات مشتريات'},
        if (inventoryValue > total) {'accountCode': '6900', 'debitCents': inventoryValue - total, 'creditCents': 0, 'description': 'فرق تقييم مردودات مشتريات'},
      ];
      if (journalLines.isNotEmpty) {
        _postJournal(sourceType: 'purchase_return', sourceId: returnId, description: 'مرتجع شراء رقم $number', lines: journalLines, userId: u.id);
      }
      _recordOutbox('purchase.returned', returnId, {
        'purchaseId': purchaseId,
        'supplierId': purchase['supplier_id'],
        'totalCents': total,
        'items': [for (final entry in plan) {'purchaseItemId': entry.item['id'], 'quantityMilli': entry.qtyMilli, 'baseQuantityMilli': entry.baseQtyMilli}],
      });
      final result = <String, Object?>{'return': {'id': returnId, 'number': number, 'totalCents': total}};
      if (key != null) _rememberIdempotency('purchase_return', key, idempotencyBody, result);
      return result;
    });
    if (!replayed) {
      _audit(u.id, 'purchase.return', 'purchase', purchaseId, 'مرتجع شراء');
      _broadcast('products');
      _broadcast('stock');
      _broadcast('suppliers');
      _broadcast('cash');
    }
    return response;
  }

  Future<Object?> _createPurchase(Request req, AuthUser u) async {
    await _requireLicense();
    final body = await _body(req);
    final idempotencyKey = _validatedIdempotencyKey(body);
    if (idempotencyKey != null) {
      final replay = _idempotencyReplay('purchase_create', idempotencyKey, body);
      if (replay != null) {
        final row = db.selectOne('$_purchaseSelect WHERE p.id = ?', [replay['purchaseId']])!;
        return {'purchase': _purchaseSummary(row), 'number': replay['number']};
      }
      final legacyKey = db.selectOne('SELECT id FROM purchases WHERE idempotency_key = ?', [idempotencyKey]);
      if (legacyKey != null) throw ApiError(409, 'مفتاح منع التكرار مستخدم في سجل شراء أقدم؛ أرسل مفتاحاً جديداً');
    }
    final supplierId = body['supplierId'] as String?;
    if (supplierId != null && db.selectOne('SELECT id FROM suppliers WHERE id = ?', [supplierId]) == null) {
      throw ApiError(400, 'هذا المورد غير موجود');
    }
    final items = body['items'];
    if (items is! List || items.isEmpty) throw ApiError(400, 'الفاتورة فارغة');
    final updateCost = body['updateCost'] != false;

    final plan = <({
      Map<String, Object?> product,
      int qty,
      int qtyMilli,
      int baseQtyMilli,
      int cost,
      int baseCost,
      String? productUnitId,
      String? batchNumber,
      String? manufactureDate,
      String? expiryDate,
      List<Map> units,
    })>[];
    var total = 0;
    final seenImeis = <String>{};
    for (final it in items) {
      if (it is! Map) continue;
      final p = db.selectOne('SELECT * FROM products WHERE id = ?', [it['productId']]);
      if (p == null) throw ApiError(400, 'يوجد صنف غير موجود');
      final cost = _cents(it['unitCostCents'], 'سعر الشراء');
      final units = (it['units'] as List? ?? const []).whereType<Map>().toList();
      final productUnitId = it['productUnitId'] as String?;
      Map<String, Object?>? productUnit;
      if (p['serialized'] == 1) {
        if (productUnitId != null) throw ApiError(400, 'لا تستخدم وحدات تعبئة مع أجهزة IMEI');
      } else if (productUnitId != null) {
        productUnit = db.selectOne(
          "SELECT * FROM product_units WHERE id = ? AND product_id = ? AND active = 1",
          [productUnitId, p['id']],
        );
        if (productUnit == null) throw ApiError(400, 'وحدة الشراء غير موجودة أو موقوفة');
      }
      final qtyMilli = p['serialized'] == 1
          ? units.length * 1000
          : (it['quantityMilli'] is int ? it['quantityMilli'] as int : (it['qty'] is int ? (it['qty'] as int) * 1000 : 0));
      if (qtyMilli <= 0 || qtyMilli > 100000000000) {
        throw ApiError(400, p['serialized'] == 1 ? 'سجّل الـ IMEI لكل جهاز من "${p['name']}"' : 'الكمية غير صحيحة');
      }
      final factorMilli = productUnit == null ? 1000 : productUnit['factor_milli'] as int;
      final baseQtyMilli = _toBaseQuantityMilli(qtyMilli, factorMilli);
      final baseCost = productUnit == null ? cost : ((cost * 1000 + factorMilli ~/ 2) ~/ factorMilli);
      final batchNumberRaw = it['batchNumber'];
      if (batchNumberRaw != null && batchNumberRaw is! String) throw ApiError(400, 'رقم التشغيلة غير صحيح');
      final batchNumber = (batchNumberRaw as String?)?.trim();
      String? batchDate(Object? raw, String label) {
        if (raw == null || raw == '') return null;
        if (raw is! String || raw.length != 10 || raw[4] != '-' || raw[7] != '-') {
          throw ApiError(400, label + ' يجب أن يكون بصيغة YYYY-MM-DD');
        }
        final parsed = DateTime.tryParse(raw);
        if (parsed == null || parsed.toIso8601String().substring(0, 10) != raw) {
          throw ApiError(400, label + ' غير صحيح');
        }
        return raw;
      }
      final manufactureDate = batchDate(it['manufactureDate'], 'تاريخ الإنتاج');
      final expiryDate = batchDate(it['expiryDate'], 'تاريخ الانتهاء');
      if (expiryDate != null && batchNumber == null) throw ApiError(400, 'يجب إدخال رقم التشغيلة عند تسجيل تاريخ الانتهاء');
      if (manufactureDate != null && expiryDate != null && expiryDate.compareTo(manufactureDate) < 0) {
        throw ApiError(400, 'تاريخ الانتهاء يسبق تاريخ الإنتاج');
      }
      for (final unit in units) {
        final imei = _validImei(unit['imei']);
        if (!seenImeis.add(imei)) throw ApiError(400, 'الـ IMEI $imei متكرر في الفاتورة');
        if (db.selectOne("SELECT id FROM units WHERE (imei = ? OR imei2 = ?) AND status = 'in_stock'", [imei, imei]) != null) {
          throw ApiError(409, 'الجهاز $imei موجود في المخزون بالفعل');
        }
      }
      plan.add((
        product: p,
        qty: qtyMilli ~/ 1000,
        qtyMilli: qtyMilli,
        baseQtyMilli: baseQtyMilli,
        cost: cost,
        baseCost: baseCost,
        productUnitId: productUnitId,
        batchNumber: batchNumber,
        manufactureDate: manufactureDate,
        expiryDate: expiryDate,
        units: units,
      ));
      total += (cost * qtyMilli + 500) ~/ 1000;
    }
    final paid = body['paidCents'] == null ? total : _cents(body['paidCents'], 'المدفوع');
    if (paid > total) throw ApiError(400, 'المدفوع أكبر من الفاتورة');
    if (paid < total && supplierId == null) throw ApiError(400, 'يجب ربط الشراء الآجل بمورد');
    final method = PaymentMethod.parse(body['method'] as String?);

    final id = _uuid.v4();
    final now = nowIso();
    String? reusedPurchaseId;
    final number = db.transaction(() {
      if (idempotencyKey != null) {
        final replay = _idempotencyReplay('purchase_create', idempotencyKey, body);
        if (replay != null) {
          reusedPurchaseId = replay['purchaseId'] as String;
          return replay['number'] as int;
        }
        final legacyKey = db.selectOne('SELECT id FROM purchases WHERE idempotency_key = ?', [idempotencyKey]);
        if (legacyKey != null) throw ApiError(409, 'مفتاح منع التكرار مستخدم في سجل شراء أقدم؛ أرسل مفتاحاً جديداً');
      }
      final number = db.selectOne('SELECT COALESCE(MAX(number), 0) + 1 AS n FROM purchases')!['n'] as int;
      db.execute(
        'INSERT INTO purchases(id, number, supplier_id, total_cents, paid_cents, note, user_id, created_at, idempotency_key) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, number, supplierId, total, paid, _optionalText(body, 'note'), u.id, now, idempotencyKey],
      );
      for (final line in plan) {
        final p = line.product;
        final purchaseItemId = _uuid.v4();
        final batchId = line.batchNumber == null ? null : _uuid.v4();
        if (batchId != null) {
          db.execute(
            'INSERT INTO product_batches(id, product_id, warehouse_id, batch_number, manufacture_date, expiry_date, received_qty_milli, qty_milli, cost_cents, status, source_type, source_id, created_by, created_at, updated_at) '
            "VALUES(?, ?, 'default-warehouse', ?, ?, ?, ?, ?, ?, 'active', 'purchase', ?, ?, ?, ?)",
            [batchId, p['id'], line.batchNumber, line.manufactureDate, line.expiryDate, line.baseQtyMilli, line.baseQtyMilli, line.baseCost, id, u.id, now, now],
          );
          db.execute(
            'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?) '
            'ON CONFLICT(warehouse_id, product_id) DO UPDATE SET qty_milli = warehouse_stock.qty_milli + excluded.qty_milli, updated_at = excluded.updated_at',
            ['default-warehouse', p['id'], line.baseQtyMilli, now],
          );
        }
        db.execute(
          'INSERT INTO purchase_items(id, purchase_id, product_id, name, qty, qty_milli, base_qty_milli, base_unit_cost_cents, unit_cost_cents, product_unit_id, batch_id) '
          'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            purchaseItemId, id, p['id'], p['name'], line.qty, line.qtyMilli, line.baseQtyMilli,
            line.baseCost, line.cost, line.productUnitId, batchId,
          ],
        );
        for (final unit in line.units) {
          _insertUnit(p, unit, cost: line.cost, source: 'supplier', purchaseId: id, supplierId: supplierId, userId: u.id);
        }
        _moveStockMilli(
          p['id'] as String,
          line.baseQtyMilli,
          'purchase',
          refType: 'purchase',
          refId: id,
          userId: u.id,
          note: 'فاتورة شراء رقم $number',
          updateWarehouseStock: batchId == null,
          batchId: batchId,
        );
        if (updateCost) {
          final current = db.selectOne('SELECT qty_milli, cost_cents FROM products WHERE id = ?', [p['id']])!;
          final totalQtyMilli = (current['qty_milli'] as int?) ?? 0;
          final incomingQtyMilli = line.baseQtyMilli;
          final oldQtyMilli = (totalQtyMilli - incomingQtyMilli).clamp(0, totalQtyMilli).toInt();
          final oldValue = oldQtyMilli * (current['cost_cents'] as int);
          final incomingValue = incomingQtyMilli * line.baseCost;
          final weightedAverageCost = totalQtyMilli <= 0 ? line.baseCost : ((oldValue + incomingValue + totalQtyMilli ~/ 2) ~/ totalQtyMilli);
          db.execute('UPDATE products SET cost_cents = ?, updated_at = ? WHERE id = ?', [weightedAverageCost, nowIso(), p['id']]);
        }
      }
      if (paid > 0) {
        _cashMove('purchase_payment', -paid, method, userId: u.id, refType: 'purchase', refId: id, note: 'شراء رقم $number');
      }
      if (total > 0) {
        _postJournal(
          sourceType: 'purchase',
          sourceId: id,
          description: 'شراء رقم $number',
          lines: [
            {'accountCode': '1300', 'debitCents': total, 'creditCents': 0, 'description': 'إضافة المخزون من فاتورة الشراء'},
            if (paid > 0) {'accountCode': _paymentAccount(method), 'debitCents': 0, 'creditCents': paid, 'description': 'المدفوع للمورد'},
            if (total > paid) {'accountCode': '2100', 'debitCents': 0, 'creditCents': total - paid, 'description': 'رصيد المورد المستحق'},
          ],
          userId: u.id,
        );
      }
      if (idempotencyKey != null) {
        _rememberIdempotency('purchase_create', idempotencyKey, body, {'purchaseId': id, 'number': number});
      }
      _recordOutbox('purchase.created', id, {
        'id': id,
        'number': number,
        'supplierId': supplierId,
        'totalCents': total,
        'paidCents': paid,
        'items': [
          for (final line in plan) {
            'productId': line.product['id'],
            'quantityMilli': line.qtyMilli,
            'baseQuantityMilli': line.baseQtyMilli,
            'productUnitId': line.productUnitId,
            'unitCostCents': line.cost,
            'baseUnitCostCents': line.baseCost,
            'batchNumber': line.batchNumber,
            'manufactureDate': line.manufactureDate,
            'expiryDate': line.expiryDate,
          },
        ],
      });
      return number;
    });
    if (reusedPurchaseId != null) {
      final row = db.selectOne('$_purchaseSelect WHERE p.id = ?', [reusedPurchaseId])!;
      return {'purchase': _purchaseSummary(row), 'number': number};
    }
    _audit(u.id, 'purchase.create', 'purchase', id, '#$number ${_money(total)}');
    _broadcast('products');
    _broadcast('units');
    _broadcast('suppliers');
    _broadcast('cash');
    return {'purchase': _purchaseSummary(db.selectOne('$_purchaseSelect WHERE p.id = ?', [id])!), 'number': number};
  }

  // ================================================================ units (IMEI)

  String _validImei(Object? raw) {
    final v = latinDigits((raw as String? ?? '').trim()).replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^[0-9A-Za-z]{8,20}$').hasMatch(v)) throw ApiError(400, 'الـ IMEI أو السيريال "$raw" غير صحيح');
    return v;
  }

  /// IMEI الهواتف المحمولة 15 رقم وآخر رقم فيهم check digit (Luhn). بنستخدمه كتنبيه بس.
  bool _luhnOk(String imei) {
    if (!RegExp(r'^\d{15}$').hasMatch(imei)) return false;
    var sum = 0;
    for (var i = 0; i < 15; i++) {
      var d = int.parse(imei[14 - i]);
      if (i.isOdd) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
    }
    return sum % 10 == 0;
  }

  String _insertUnit(Map<String, Object?> product, Map unit,
      {required int cost, required String source, String? purchaseId, String? supplierId, String? userId, Map<String, Object?> seller = const {}}) {
    final id = _uuid.v4();
    final now = nowIso();
    final imei2 = (unit['imei2'] as String? ?? '').trim();
    db.execute(
      'INSERT INTO units(id, product_id, imei, imei2, condition, color, storage, notes, cost_cents, price_cents, warranty_months, status, source, '
      'purchase_id, supplier_id, seller_name, seller_phone, seller_national_id, seller_id_photo, created_by, created_at, updated_at) '
      "VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'in_stock', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
      [
        id, product['id'], _validImei(unit['imei']), imei2.isEmpty ? null : _validImei(imei2),
        unit['condition'] == 'used' ? 'used' : 'new',
        (unit['color'] as String?)?.trim(), (unit['storage'] as String?)?.trim(), (unit['notes'] as String?)?.trim(),
        cost, unit['priceCents'] is int ? unit['priceCents'] : null, unit['warrantyMonths'] is int ? unit['warrantyMonths'] : null,
        source, purchaseId, supplierId,
        seller['name'], seller['phone'], seller['nationalId'], seller['idPhoto'],
        userId, now, now,
      ],
    );
    return id;
  }

  Map<String, Object?> _unitJson(Map<String, Object?> x, {bool showCost = false, bool showSeller = false}) => {
        'id': x['id'],
        'productId': x['product_id'],
        'productName': x['product_name'],
        'imei': x['imei'],
        'imei2': x['imei2'],
        'condition': x['condition'],
        'color': x['color'],
        'storage': x['storage'],
        'notes': x['notes'],
        'priceCents': x['price_cents'] ?? x['product_price'],
        'warrantyMonths': x['warranty_months'] ?? x['product_warranty'],
        'status': x['status'],
        'source': x['source'],
        'createdAt': x['created_at'],
        'soldAt': x['sold_at'],
        'saleId': x['sale_id'],
        if (showCost) 'costCents': x['cost_cents'],
        if (showSeller) ...{
          'sellerName': x['seller_name'],
          'sellerPhone': x['seller_phone'],
          'sellerNationalId': x['seller_national_id'],
          'sellerIdPhoto': x['seller_id_photo'],
          'supplierName': x['supplier_name'],
        },
      };

  static const _unitSelect = '''
    SELECT x.*, p.name AS product_name, p.price_cents AS product_price, p.warranty_months AS product_warranty, s.name AS supplier_name
    FROM units x JOIN products p ON p.id = x.product_id LEFT JOIN suppliers s ON s.id = x.supplier_id''';

  Object? _listUnits(Request req, AuthUser u) {
    final qp = req.url.queryParameters;
    final where = <String>[];
    final params = <Object?>[];
    final status = qp['status'] ?? 'in_stock';
    if (status != 'all') {
      where.add('x.status = ?');
      params.add(status);
    }
    if ((qp['productId'] ?? '').isNotEmpty) {
      where.add('x.product_id = ?');
      params.add(qp['productId']);
    }
    if (qp['condition'] == 'new' || qp['condition'] == 'used') {
      where.add('x.condition = ?');
      params.add(qp['condition']);
    }
    final q = latinDigits((qp['q'] ?? '').trim());
    if (q.isNotEmpty) {
      where.add('(x.imei LIKE ? OR x.imei2 LIKE ? OR p.name LIKE ?)');
      params.addAll(['%$q%', '%$q%', '%$q%']);
    }
    final rows = db.select('$_unitSelect ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY x.created_at DESC LIMIT 300', params);
    return {'units': rows.map((x) => _unitJson(x, showCost: u.isOwner, showSeller: u.role != 'technician')).toList()};
  }

  /// إضافة أجهزة إلى المخزون دون فاتورة شراء (مثل رصيد أول المدة).
  Future<Object?> _addUnits(Request req, AuthUser u) async {
    await _requireLicense();
    final body = await _body(req);
    final p = db.selectOne('SELECT * FROM products WHERE id = ?', [body['productId']]);
    if (p == null) throw ApiError(400, 'هذا الصنف غير موجود');
    if (p['serialized'] != 1) throw ApiError(400, 'هذا الصنف غير مسجل بوصفه جهازاً ذا رقم IMEI');
    final units = (body['units'] as List? ?? const []).whereType<Map>().toList();
    if (units.isEmpty) throw ApiError(400, 'سجّل رقم IMEI لجهاز واحد على الأقل');
    final cost = body['costCents'] == null ? p['cost_cents'] as int : _cents(body['costCents'], 'سعر الشراء');
    final ids = db.transaction(() {
      final ids = <String>[];
      for (final unit in units) {
        final imei = _validImei(unit['imei']);
        if (db.selectOne("SELECT id FROM units WHERE (imei = ? OR imei2 = ?) AND status = 'in_stock'", [imei, imei]) != null) {
          throw ApiError(409, 'الجهاز $imei موجود في المخزون بالفعل');
        }
        ids.add(_insertUnit(p, unit, cost: cost, source: 'manual', userId: u.id));
      }
      _moveStock(p['id'] as String, units.length, 'initial', userId: u.id, note: 'إضافة أجهزة');
      return ids;
    });
    _audit(u.id, 'unit.add', 'product', p['id'] as String, '${p['name']} × ${ids.length}');
    _broadcast('units');
    _broadcast('products');
    return {'added': ids.length};
  }

  Future<Object?> _updateUnit(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final x = db.selectOne('SELECT * FROM units WHERE id = ?', [id]);
    if (x == null) throw ApiError(404, 'الجهاز غير موجود.');
    final body = await _body(req);
    db.execute(
      'UPDATE units SET price_cents = ?, color = ?, storage = ?, notes = ?, warranty_months = ?, updated_at = ? WHERE id = ?',
      [
        body.containsKey('priceCents') ? (body['priceCents'] == null ? null : _cents(body['priceCents'], 'السعر')) : x['price_cents'],
        body.containsKey('color') ? _optionalText(body, 'color') : x['color'],
        body.containsKey('storage') ? _optionalText(body, 'storage') : x['storage'],
        body.containsKey('notes') ? _optionalText(body, 'notes') : x['notes'],
        body.containsKey('warrantyMonths') ? body['warrantyMonths'] as int? : x['warranty_months'],
        nowIso(),
        id,
      ],
    );
    _broadcast('units');
    return {'unit': _unitJson(db.selectOne('$_unitSelect WHERE x.id = ?', [id])!, showCost: u.isOwner, showSeller: true)};
  }

  /// جميع المعلومات المسجلة عن رقم IMEI: ممن تم الشراء، ولمن تم البيع، ومتى دخل الجهاز للصيانة.
  /// تُعرض هذه المعلومات قبل شراء جهاز مستعمل للمساعدة في تجنب شراء الأجهزة المسروقة.
  Object? _imeiHistory(Request req, AuthUser u) {
    final imei = latinDigits(req.params['imei']!.trim());
    final units = db.select(
      '$_unitSelect LEFT JOIN sales sl ON sl.id = x.sale_id WHERE x.imei = ? OR x.imei2 = ? ORDER BY x.created_at DESC',
      [imei, imei],
    );
    final tickets = db.select(
      'SELECT t.id, t.number, t.status, t.brand, t.model, t.created_at, c.name AS customer_name, c.phone AS customer_phone '
      'FROM tickets t JOIN customers c ON c.id = t.customer_id WHERE t.imei = ? ORDER BY t.created_at DESC',
      [imei],
    );
    final soldTo = <String, String?>{};
    for (final x in units.where((x) => x['sale_id'] != null)) {
      soldTo[x['id'] as String] = db.selectOne(
        'SELECT c.name FROM sales s LEFT JOIN customers c ON c.id = s.customer_id WHERE s.id = ?',
        [x['sale_id']],
      )?['name'] as String?;
    }
    return {
      'imei': imei,
      'validImei': _luhnOk(imei),
      'units': units
          .map((x) => {..._unitJson(x, showCost: u.isOwner, showSeller: u.role != 'technician'), 'soldToName': soldTo[x['id']]})
          .toList(),
      'tickets': tickets
          .map((t) => {
                'id': t['id'],
                'number': t['number'],
                'status': t['status'],
                'device': '${t['brand']} ${t['model']}',
                'customerName': t['customer_name'],
                if (u.role != 'technician') 'customerPhone': t['customer_phone'],
                'createdAt': t['created_at'],
              })
          .toList(),
    };
  }

  /// شراء جهاز مستعمل من عميل: بيانات البائع وصورة هويته، ويُصرف المبلغ من الصندوق، ثم يُضاف الجهاز إلى المخزون.
  Future<Object?> _buyUsed(Request req, AuthUser u) async {
    await _requireLicense();
    final body = await _body(req);
    final sellerName = _requiredText(body, 'sellerName', 'اسم البائع');
    final sellerPhone = _validPhone(body['sellerPhone']);
    final nationalId = latinDigits((body['sellerNationalId'] as String? ?? '').trim());
    if (!isValidNationalId(nationalId)) throw ApiError(400, 'رقم الهوية الوطنية أو الإقامة غير صحيح.');
    final photo = body['idPhotoId'] as String?;
    if (photo == null || db.selectOne('SELECT id FROM files WHERE id = ?', [photo]) == null) {
      throw ApiError(400, 'يجب إرفاق صورة هوية البائع.');
    }
    final imei = _validImei(body['imei']);
    if (db.selectOne("SELECT id FROM units WHERE (imei = ? OR imei2 = ?) AND status = 'in_stock'", [imei, imei]) != null) {
      throw ApiError(409, 'الجهاز موجود في المخزون بالفعل.');
    }
    final cost = _cents(body['costCents'], 'سعر الشراء');
    if (cost <= 0) throw ApiError(400, 'يُرجى إدخال المبلغ المستحق للبائع.');
    final method = PaymentMethod.parse(body['method'] as String?);

    // الموديل: صنف موجود، أو صنف جديد بيتعمل (مستعمل وله IMEI)
    Map<String, Object?>? product;
    if (body['productId'] != null) {
      product = db.selectOne('SELECT * FROM products WHERE id = ?', [body['productId']]);
      if (product == null) throw ApiError(400, 'هذا الطراز غير موجود');
    }
    final id = db.transaction(() {
      if (product == null) {
        final pid = _uuid.v4();
        final now = nowIso();
        db.execute(
          'INSERT INTO products(id, name, category, cost_cents, price_cents, qty, low_stock, track_stock, serialized, created_at, updated_at) '
          "VALUES(?, ?, ?, ?, ?, 0, 0, 1, 1, ?, ?)",
          [pid, _requiredText(body, 'model', 'موديل الجهاز'), 'أجهزة مستعملة', cost,
           body['priceCents'] is int ? body['priceCents'] : cost, now, now],
        );
        product = db.selectOne('SELECT * FROM products WHERE id = ?', [pid]);
      } else if (product!['serialized'] != 1) {
        db.execute('UPDATE products SET serialized = 1 WHERE id = ?', [product!['id']]);
      }
      final unitId = _insertUnit(
        product!,
        {...body, 'imei': imei, 'condition': 'used'},
        cost: cost,
        source: 'customer',
        userId: u.id,
        seller: {'name': sellerName, 'phone': sellerPhone, 'nationalId': nationalId, 'idPhoto': photo},
      );
      _moveStock(product!['id'] as String, 1, 'purchase', refType: 'unit', refId: unitId, userId: u.id, note: 'شراء جهاز مستعمل من $sellerName');
      _cashMove('used_purchase', -cost, method, userId: u.id, refType: 'unit', refId: unitId, note: '${product!['name']} من $sellerName');
      return unitId;
    });
    _audit(u.id, 'unit.buy_used', 'unit', id, '${product!['name']} • $imei • $sellerName • ${_money(cost)}');
    _broadcast('units');
    _broadcast('products');
    _broadcast('cash');
    return {'unit': _unitJson(db.selectOne('$_unitSelect WHERE x.id = ?', [id])!, showCost: true, showSeller: true), 'validImei': _luhnOk(imei)};
  }

  // ================================================================ files

  Future<Object?> _uploadFile(Request req, AuthUser u) async {
    final body = await _body(req);
    final List<int> bytes;
    try {
      bytes = base64.decode(body['data'] as String? ?? '');
    } catch (_) {
      throw ApiError(400, 'الملف غير صحيح');
    }
    if (bytes.isEmpty) throw ApiError(400, 'الملف فارغ');
    if (bytes.length > 4 * 1024 * 1024) throw ApiError(400, 'الصورة كبيرة جداً');
    final jpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    final png = bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50;
    if (!jpeg && !png) throw ApiError(400, 'يجب أن تكون الصورة بصيغة JPG أو PNG.');
    final id = _uuid.v4();
    final dir = Directory(p.join(dataDir, 'files'))..createSync(recursive: true);
    File(p.join(dir.path, id)).writeAsBytesSync(bytes);
    db.execute(
      'INSERT INTO files(id, kind, mime, size, user_id, created_at) VALUES(?, ?, ?, ?, ?, ?)',
      [id, (body['kind'] as String? ?? 'other'), jpeg ? 'image/jpeg' : 'image/png', bytes.length, u.id, nowIso()],
    );
    return {'id': id};
  }

  Response _downloadFileResponse(String id) {
    final meta = db.selectOne('SELECT * FROM files WHERE id = ?', [id]);
    final f = File(p.join(dataDir, 'files', id));
    if (meta == null || !f.existsSync()) throw ApiError(404, 'الملف غير موجود');
    return Response.ok(f.readAsBytesSync(), headers: {'content-type': meta['mime'] as String, 'cache-control': 'private, max-age=86400'});
  }

  Object? _downloadFile(Request req, AuthUser u) => _downloadFileResponse(req.params['id']!);
}
