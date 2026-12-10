part of 'api_server.dart';

const _cashStaff = {'owner', 'reception'};

/// أقصى عدد حركات بيظهر في شاشة الدرج (الإجماليات بتتحسب من كل الحركات).
const _cashMovesShown = 200;

/// أنواع حركات الخزنة. الموجب داخل للخزنة والسالب خارج.
const cashMoveTypes = {
  'sale': 'بيع',
  'sale_refund': 'مرتجع بيع',
  'customer_payment': 'تحصيل من عميل',
  'expense': 'مصروف',
  'deposit': 'إيداع في الخزنة',
  'withdraw': 'سحب من الخزنة',
  'supplier_payment': 'دفعة لمورد',
  'supplier_refund': 'استرداد من مورد',
  'cash_overage': 'زيادة جرد الخزنة',
  'cash_shortage': 'عجز جرد الخزنة',
  'cash_to_safe': 'تحويل النقدية إلى الخزنة الآمنة',
  'cash_from_safe': 'سحب نقدية من الخزنة الآمنة',
  'purchase_payment': 'فاتورة شراء',
  'service': 'خدمات ومحافظ',
  'wallet_topup': 'تغذية محفظة',
  'wallet_withdraw': 'سحب من محفظة',
};

const defaultExpenseCategories = ['إيجار', 'كهرباء', 'رواتب', 'بضاعة', 'مأكولات ومشروبات', 'مواصلات', 'إنترنت وهاتف', 'تصليحات للمحل', 'أخرى'];

extension _PosRoutes on AbdulmalikErpServer {
  void _registerPosRoutes(Router r) {
    r.get('/api/products', _authed(_listProducts));
    r.get('/api/products/lookup', _authed(_lookupProduct));
    r.get('/api/products/categories', _authed(_productCategories));
    r.post('/api/products', _authed(_createProduct, only: _cashStaff));
    r.post('/api/products/barcode', _authed((req, u) => {'barcode': _newBarcode()}, only: _cashStaff));
    r.post('/api/products/import', _authed(_importProducts, only: {'owner'}));
    r.patch('/api/products/<id>', _authed(_updateProduct, only: _cashStaff));
    r.post('/api/products/<id>/adjust', _authed(_adjustStock, only: {'owner', 'reception'}));
    r.get('/api/products/<id>/moves', _authed(_productMoves, only: _cashStaff));

    r.post('/api/customers', _authed(_createCustomer, only: _cashStaff));
    r.get('/api/customers/<id>/ledger', _authed(_customerLedger, only: _cashStaff));
    r.post('/api/customers/<id>/payments', _authed(_collectFromCustomer, only: _cashStaff));

    r.post('/api/sales', _authed(_createSale, only: _cashStaff));
    r.get('/api/sales', _authed(_listSales, only: _cashStaff));
    r.get('/api/sales/<id>', _authed(_getSale, only: _cashStaff));
    r.post('/api/sales/<id>/return', _authed(_returnSale, only: _cashStaff));

    r.get('/api/cash/current', _authed(_cashCurrent, only: _cashStaff));
    r.post('/api/cash/moves', _authed(_addCashMove, only: _cashStaff));
    r.post('/api/cash/close', _authed(_closeCash, only: _cashStaff));
    r.get('/api/cash/sessions', _authed(_cashSessions, only: {'owner'}));
  }

  // ================================================================ products

  Map<String, Object?> _productJson(Map<String, Object?> p) => {
        'id': p['id'],
        'name': p['name'],
        'barcode': p['barcode'],
        'category': p['category'],
        'costCents': p['cost_cents'],
        'priceCents': p['price_cents'],
        'qty': p['qty'],
        'qtyMilli': p['qty_milli'] ?? ((p['qty'] as int) * 1000),
        'lowStock': p['low_stock'],
        'trackStock': p['track_stock'] == 1,
        'serialized': p['serialized'] == 1,
        'warrantyMonths': p['warranty_months'] ?? 0,
        'active': p['active'] == 1,
        'notes': p['notes'],
        'imageFileId': p['image_file_id'],
        'updatedAt': p['updated_at'],
      };

  Object? _listProducts(Request req, AuthUser u) {
    final qp = req.url.queryParameters;
    final q = (qp['q'] ?? '').trim();
    final where = <String>['active = 1', 'serialized = 0'];
    final params = <Object?>[];
    if (q.isNotEmpty) {
      where.add('(name LIKE ? OR barcode = ? OR category LIKE ?)');
      params.addAll(['%$q%', q, '%$q%']);
    }
    if ((qp['category'] ?? '').isNotEmpty) {
      where.add('category = ?');
      params.add(qp['category']);
    }
    // افصل الأكسسوارات عن المخزون العام دون تغيير بنية قاعدة البيانات أو كسر الأصناف القديمة.
    if (qp['section'] == 'accessories') {
      where.add("category LIKE 'الأكسسوارات::%'");
    } else if (qp['section'] == 'general') {
      where.add("(category IS NULL OR category NOT LIKE 'الأكسسوارات::%')");
    }
    if (qp['low'] == '1') where.add('track_stock = 1 AND qty_milli <= low_stock * 1000');
    if (qp['inactive'] == '1') where[0] = 'active = 0';
    final limit = (int.tryParse(qp['limit'] ?? '') ?? 100).clamp(1, 500);
    final offset = int.tryParse(qp['offset'] ?? '') ?? 0;
    final orderBy = qp['section'] == 'accessories'
        ? 'created_at DESC, name COLLATE NOCASE'
        : 'name COLLATE NOCASE';
    final rows = db.select(
      'SELECT * FROM products WHERE ${where.join(' AND ')} ORDER BY $orderBy LIMIT ? OFFSET ?',
      [...params, limit, offset],
    );
    final summaryWhere = <String>['active = 1', 'serialized = 0'];
    if (qp['section'] == 'accessories') {
      summaryWhere.add("category LIKE 'الأكسسوارات::%'");
    } else if (qp['section'] == 'general') {
      summaryWhere.add("(category IS NULL OR category NOT LIKE 'الأكسسوارات::%')");
    }
    final totals = db.selectOne(
      'SELECT COUNT(*) AS c, COALESCE(SUM(CASE WHEN track_stock = 1 AND qty_milli > 0 THEN CAST((qty_milli * cost_cents + 500) / 1000 AS INTEGER) ELSE 0 END), 0) AS value, '
      'COALESCE(SUM(CASE WHEN track_stock = 1 AND qty_milli <= low_stock * 1000 THEN 1 ELSE 0 END), 0) AS low '
      'FROM products WHERE ${summaryWhere.join(' AND ')}',
    )!;
    return {
      'products': rows.map(_productJson).toList(),
      'count': totals['c'],
      'lowCount': totals['low'],
      if (u.isOwner) 'stockValueCents': totals['value'],
    };
  }

  /// الرمز الشريطي لصنف، أو رقم IMEI لجهاز موجود في المخزون (يؤدي مسح رقم IMEI في نقطة البيع إلى إضافته مباشرة).
  Object? _lookupProduct(Request req, AuthUser u) {
    final code = latinDigits((req.url.queryParameters['barcode'] ?? '').trim());
    if (code.isEmpty) return {'product': null};
    final p = db.selectOne('SELECT * FROM products WHERE barcode = ? AND active = 1 AND serialized = 0', [code]);
    if (p != null) return {'product': _productJson(p)};
    final productUnit = db.selectOne(
      'SELECT pu.* FROM product_units pu JOIN products p ON p.id = pu.product_id '
      'WHERE pu.barcode = ? AND pu.active = 1 AND p.active = 1 AND p.serialized = 0',
      [code],
    );
    if (productUnit != null) {
      final product = db.selectOne('SELECT * FROM products WHERE id = ?', [productUnit['product_id']])!;
      return {'product': _productJson(product), 'productUnit': _productUnitJson(productUnit)};
    }
    // لا يُستخدم IMEI كمعرّف بحث في كتالوج السوبرماركت.
    return {'product': null};
  }

  Object? _productCategories(Request req, AuthUser u) {
    // اعرض التصنيفات المستخدمة حديثاً أولاً، حتى يظهر التصنيف الذي أُضيف للتو في مقدمة الاقتراحات.
    final rows = db.select(
      "SELECT category, MAX(updated_at) AS latest FROM products "
      "WHERE category IS NOT NULL AND category <> '' AND active = 1 AND serialized = 0 "
      "GROUP BY category ORDER BY latest DESC, category COLLATE NOCASE",
    );
    return {'categories': rows.map((r) => r['category']).toList()};
  }

  String? _validBarcode(Object? raw, {String? exceptId}) {
    final v = (raw as String? ?? '').trim();
    if (v.isEmpty) return null;
    if (v.length > 64) throw ApiError(400, 'الرمز الشريطي طويل جداً');
    final other = db.selectOne('SELECT id, name FROM products WHERE barcode = ?', [v]);
    if (other != null && other['id'] != exceptId) throw ApiError(409, 'الرمز الشريطي مسجل لصنف آخر: ${other['name']}');
    if (db.selectOne('SELECT id FROM product_units WHERE barcode = ?', [v]) != null) {
      throw ApiError(409, 'الرمز الشريطي مستخدم لوحدة تعبئة لصنف آخر');
    }
    return v;
  }

  /// باركود داخلي EAN-13 بيبدأ بـ 20 (مخصص للاستخدام الداخلي في المحلات).
  String _newBarcode() {
    for (var i = 0; i < 50; i++) {
      final body = '20${List.generate(10, (_) => randomBytes(1)[0] % 10).join()}';
      var sum = 0;
      for (var j = 0; j < 12; j++) {
        sum += int.parse(body[j]) * (j.isEven ? 1 : 3);
      }
      final code = '$body${(10 - sum % 10) % 10}';
      if (db.selectOne('SELECT id FROM products WHERE barcode = ?', [code]) == null && db.selectOne('SELECT id FROM product_units WHERE barcode = ?', [code]) == null) return code;
    }
    throw ApiError(500, 'تعذّر إنشاء رمز شريطي جديد');
  }

  Future<Object?> _createProduct(Request req, AuthUser u) async {
    final body = await _body(req);
    final id = _uuid.v4();
    final now = nowIso();
    if (body['serialized'] == true) throw ApiError(400, 'الأصناف التسلسلية وأرقام IMEI غير مدعومة في كتالوج السوبرماركت');
    final qty = body['qty'] is int ? body['qty'] as int : 0;
    if (qty < 0) throw ApiError(400, 'رصيد أول المدة لا يمكن أن يكون سالباً');
    if (body['trackStock'] == false && qty != 0) {
      throw ApiError(400, 'لا يمكن تحديد رصيد أول المدة لصنف لا يتتبع المخزون');
    }
    db.transaction(() {
      db.execute(
        'INSERT INTO products(id, name, barcode, category, cost_cents, price_cents, qty, low_stock, track_stock, serialized, warranty_months, notes, image_file_id, created_at, updated_at) '
        'VALUES(?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          id, _requiredText(body, 'name', 'اسم الصنف'), _validBarcode(body['barcode']), _optionalText(body, 'category'),
          body['costCents'] == null ? 0 : _cents(body['costCents'], 'سعر الشراء'),
          body['priceCents'] == null ? 0 : _cents(body['priceCents'], 'سعر البيع'),
          body['lowStock'] is int ? (body['lowStock'] as int).clamp(0, 100000) : 0,
          body['trackStock'] != false ? 1 : 0,
          0,
          body['warrantyMonths'] is int ? (body['warrantyMonths'] as int).clamp(0, 120) : 0,
          _optionalText(body, 'notes'), _optionalText(body, 'imageFileId'), now, now,
        ],
      );
      if (qty != 0) {
        _moveStock(id, qty, 'initial', userId: u.id, note: 'رصيد أول المدة');
        final openingValue = qty * _cents(body['costCents'] ?? 0, 'تكلفة الوحدة');
        if (openingValue > 0) {
          _postJournal(
            sourceType: 'opening_stock',
            sourceId: id,
            description: 'رصيد أول المدة للصنف ${body['name']}',
            lines: [
              {'accountCode': '1300', 'debitCents': openingValue, 'creditCents': 0, 'description': 'إثبات مخزون أول المدة'},
              {'accountCode': '3100', 'debitCents': 0, 'creditCents': openingValue, 'description': 'مقابل رصيد أول المدة'},
            ],
            userId: u.id,
          );
        }
        _recordOutbox('inventory.opening_stock', id, {'productId': id, 'quantityMilli': qty * 1000, 'costCents': body['costCents'] ?? 0});
      }
    });
    _audit(u.id, 'product.create', 'product', id, body['name'] as String?);
    _broadcast('products');
    return {'product': _productJson(db.selectOne('SELECT * FROM products WHERE id = ?', [id])!)};
  }

  Future<Object?> _updateProduct(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final p = db.selectOne('SELECT * FROM products WHERE id = ?', [id]);
    if (p == null) throw ApiError(404, 'هذا الصنف غير موجود');
    final body = await _body(req);
    if (p['serialized'] == 1) throw ApiError(409, 'هذا سجل صنف تسلسلي تاريخي وغير متاح للتعديل في السوبرماركت');
    if (body['serialized'] == true) throw ApiError(400, 'الأصناف التسلسلية وأرقام IMEI غير مدعومة في السوبرماركت');
    // سعر الشراء بيبان لصاحب المحل بس، فالاستقبال مايقدرش يغيّره
    if (!u.isOwner && body.containsKey('costCents')) throw ApiError(403, 'يقتصر تعديل سعر الشراء على مالك المحل');
    final sets = <String, Object?>{};
    if (body.containsKey('name')) sets['name'] = _requiredText(body, 'name', 'اسم الصنف');
    if (body.containsKey('barcode')) sets['barcode'] = _validBarcode(body['barcode'], exceptId: id);
    if (body.containsKey('category')) sets['category'] = _optionalText(body, 'category');
    if (body.containsKey('costCents')) sets['cost_cents'] = _cents(body['costCents'], 'سعر الشراء');
    if (body.containsKey('priceCents')) sets['price_cents'] = _cents(body['priceCents'], 'سعر البيع');
    if (body.containsKey('lowStock')) sets['low_stock'] = (body['lowStock'] as int? ?? 0).clamp(0, 100000);
    if (body.containsKey('trackStock') && p['serialized'] != 1) sets['track_stock'] = body['trackStock'] == false ? 0 : 1;
    if (body['warrantyMonths'] is int) sets['warranty_months'] = (body['warrantyMonths'] as int).clamp(0, 120);
    if (body.containsKey('notes')) sets['notes'] = _optionalText(body, 'notes');
    if (body.containsKey('imageFileId')) sets['image_file_id'] = _optionalText(body, 'imageFileId');
    if (body.containsKey('active')) sets['active'] = body['active'] == false ? 0 : 1;
    if (sets.isNotEmpty) {
      db.transaction(() {
        if (sets['track_stock'] == 0) {
          final current = db.selectOne('SELECT qty_milli FROM products WHERE id = ?', [id]);
          if (current == null) throw ApiError(404, 'هذا الصنف غير موجود');
          final warehouseQty = db.selectOne(
            'SELECT COALESCE(SUM(qty_milli), 0) AS quantity FROM warehouse_stock WHERE product_id = ?',
            [id],
          )!['quantity'] as int;
          final batchHistory = db.selectOne(
            'SELECT 1 AS found FROM product_batches WHERE product_id = ? LIMIT 1',
            [id],
          );
          final stockHistory = db.selectOne(
            'SELECT 1 AS found FROM stock_moves WHERE product_id = ? LIMIT 1',
            [id],
          );
          if ((current['qty_milli'] as int) != 0 || warehouseQty != 0 ||
              batchHistory != null || stockHistory != null) {
            throw ApiError(409, 'لا يمكن إيقاف تتبع المخزون قبل تصفية الرصيد وسجل الدفعات؛ عالج المخزون أولاً');
          }
        }
        db.execute('UPDATE products SET ${sets.keys.map((k) => '$k = ?').join(', ')}, updated_at = ? WHERE id = ?', [...sets.values, nowIso(), id]);
      });
      if (sets.containsKey('price_cents') && sets['price_cents'] != p['price_cents']) {
        _audit(u.id, 'product.price', 'product', id, '${p['name']}: من ${_money(p['price_cents'] as int)} لـ ${_money(sets['price_cents'] as int)}');
      }
      _broadcast('products');
    }
    return {'product': _productJson(db.selectOne('SELECT * FROM products WHERE id = ?', [id])!)};
  }

  /// All inventory quantity changes pass through this exact milli-unit ledger.
  int _moveStock(String productId, int change, String reason, {String? refType, String? refId, String? note, String? userId, bool updateWarehouseStock = true}) =>
      _moveStockMilli(productId, change * 1000, reason, refType: refType, refId: refId, note: note, userId: userId, updateWarehouseStock: updateWarehouseStock);

  int _moveStockMilli(String productId, int changeMilli, String reason,
      {String? refType, String? refId, String? note, String? userId, bool updateWarehouseStock = true,
      bool recordLedger = true, String warehouseId = 'default-warehouse', String? batchId}) {
    final p = db.selectOne('SELECT qty, qty_milli, track_stock, name FROM products WHERE id = ?', [productId]);
    if (p == null) throw ApiError(400, 'الصنف غير موجود');
    if (p['track_stock'] != 1) return p['qty'] as int;
    final currentMilli = (p['qty_milli'] as int?) ?? ((p['qty'] as int) * 1000);
    final afterMilli = currentMilli + changeMilli;
    final after = afterMilli ~/ 1000;
    // Final stock validation is inside BEGIN IMMEDIATE, so concurrent sales serialize.
    if (reason == 'sale' && afterMilli < 0 && db.setting('allow_negative_stock') == '0') {
      throw ApiError(409, 'نفدت كمية "${p['name']}" أثناء تنفيذ البيع. حدّث السلة ثم أعد المحاولة.');
    }
    final now = nowIso();
    db.execute('UPDATE products SET qty = ?, qty_milli = ?, updated_at = ? WHERE id = ?', [after, afterMilli, now, productId]);
    if (updateWarehouseStock) {
      db.execute(
        'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?) '
        'ON CONFLICT(warehouse_id, product_id) DO UPDATE SET qty_milli = warehouse_stock.qty_milli + excluded.qty_milli, updated_at = excluded.updated_at',
        [warehouseId, productId, changeMilli, now],
      );
    }
    if (recordLedger) {
      db.execute(
        'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [productId, changeMilli ~/ 1000, after, changeMilli, afterMilli, warehouseId, batchId, reason, refType, refId, note, userId, now],
      );
    }
    return after;
  }

  Future<Object?> _adjustStock(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final body = await _body(req);
    final reason = const {'purchase', 'count', 'damaged', 'lost', 'return_supplier', 'other'}.contains(body['reason']) ? body['reason'] as String : 'other';
    if (!u.isOwner && (reason != 'purchase' || (body['qtyChangeMilli'] is int ? (body['qtyChangeMilli'] as int) <= 0 : (body['qtyChange'] is int ? (body['qtyChange'] as int) <= 0 : true)))) {
      throw ApiError(403, 'لا يمكن تعديل الجرد إلا من قِبل مالك المحل. يمكنك إضافة كمية واردة');
    }
    final key = _validatedIdempotencyKey(body);
    final adjustmentId = _uuid.v4();
    final result = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('stock_adjust:$id', key, body);
        if (replay != null) return (replayed: true, response: replay, changeMilli: 0, productName: '', product: replay['product'] as Map<String, Object?>);
      }
      final product = db.selectOne('SELECT * FROM products WHERE id = ?', [id]);
      if (product == null) throw ApiError(404, 'هذا الصنف غير موجود');
      if (product['serialized'] == 1) throw ApiError(400, 'تُضاف الأجهزة المسجلة بأرقام IMEI وتُحذف بصورة فردية، ولا تُدار من خلال الجرد');
      if (product['track_stock'] != 1) throw ApiError(409, 'لا يمكن إجراء تسوية مخزون لصنف لا يتتبع المخزون');
      final batchCount = db.selectOne('SELECT COUNT(*) AS n FROM product_batches WHERE product_id = ?', [id])!['n'] as int;
      if (batchCount > 0) throw ApiError(409, 'هذا الصنف له تشغيلات؛ استخدم تسوية الدفعة حتى لا يختلف رصيد الدفعات عن رصيد المنتج');
      final currentMilli = (product['qty_milli'] as int?) ?? ((product['qty'] as int) * 1000);
      int changeMilli;
      if (body['setQtyMilli'] is int) {
        changeMilli = (body['setQtyMilli'] as int) - currentMilli;
      } else if (body['qtyChangeMilli'] is int) {
        changeMilli = body['qtyChangeMilli'] as int;
      } else if (body['setQty'] is int) {
        changeMilli = (body['setQty'] as int) * 1000 - currentMilli;
      } else if (body['qtyChange'] is int) {
        changeMilli = (body['qtyChange'] as int) * 1000;
      } else {
        throw ApiError(400, 'يُرجى إدخال الكمية');
      }
      if (changeMilli == 0) {
        final response = <String, Object?>{'product': _productJson(product)};
        if (key != null) _rememberIdempotency('stock_adjust:$id', key, body, response);
        return (replayed: false, response: response, changeMilli: 0, productName: product['name'] as String, product: _productJson(product));
      }
      if (currentMilli + changeMilli < 0 && db.setting('allow_negative_stock') == '0') {
        throw ApiError(409, 'لا يمكن أن يصبح رصيد المخزون سالباً');
      }
      if (!u.isOwner && (reason != 'purchase' || changeMilli <= 0)) {
        throw ApiError(403, 'لا يمكن تعديل الجرد إلا من قِبل مالك المحل. يمكنك إضافة كمية واردة');
      }
      // Manual purchase receipt costCents is the total incoming value, not a unit price.
      final incomingTotalCost = u.isOwner && body['costCents'] is int && (body['costCents'] as int) > 0 && changeMilli > 0
          ? body['costCents'] as int
          : null;
      if (incomingTotalCost != null) {
        final newQtyMilli = currentMilli + changeMilli;
        final oldCost = product['cost_cents'] as int;
        final weightedAverage = newQtyMilli <= 0
            ? ((incomingTotalCost * 1000 + changeMilli ~/ 2) ~/ changeMilli)
            : ((currentMilli * oldCost + incomingTotalCost * 1000 + newQtyMilli ~/ 2) ~/ newQtyMilli);
        db.execute('UPDATE products SET cost_cents = ?, updated_at = ? WHERE id = ?', [weightedAverage, nowIso(), id]);
      }
      final amount = (changeMilli.abs() * (product['cost_cents'] as int) + 500) ~/ 1000;
      _moveStockMilli(id, changeMilli, reason, refType: 'adjustment', refId: adjustmentId, userId: u.id, note: _optionalText(body, 'note'));
      if (amount > 0 && reason != 'purchase') {
        final lines = changeMilli < 0
            ? [
                {'accountCode': '6900', 'debitCents': amount, 'creditCents': 0, 'description': 'فاقد/تالف/تسوية مخزون'},
                {'accountCode': '1300', 'debitCents': 0, 'creditCents': amount, 'description': 'تخفيض قيمة المخزون'},
              ]
            : [
                {'accountCode': '1300', 'debitCents': amount, 'creditCents': 0, 'description': 'زيادة المخزون بالجرد'},
                {'accountCode': '4200', 'debitCents': 0, 'creditCents': amount, 'description': 'فروقات جرد موجبة'},
              ];
        _postJournal(sourceType: 'inventory_adjustment', sourceId: adjustmentId, description: 'تسوية مخزون ${product['name']}', lines: lines, userId: u.id);
      }
      _recordOutbox('inventory.adjusted', adjustmentId, {
        'productId': id,
        'quantityChangeMilli': changeMilli,
        'reason': reason,
        'costCents': amount,
        'note': _optionalText(body, 'note'),
      });
      final updated = db.selectOne('SELECT * FROM products WHERE id = ?', [id])!;
      final response = <String, Object?>{'product': _productJson(updated)};
      if (key != null) _rememberIdempotency('stock_adjust:$id', key, body, response);
      return (replayed: false, response: response, changeMilli: changeMilli, productName: product['name'] as String, product: _productJson(updated));
    });
    if (!result.replayed && result.changeMilli != 0) {
      _audit(u.id, 'product.adjust', 'product', id, '${result.productName}: ${result.changeMilli > 0 ? '+' : ''}${result.changeMilli} milli ($reason)');
      _broadcast('products');
    }
    return result.response;
  }

  Object? _productMoves(Request req, AuthUser u) {
    final rows = db.select(
      'SELECT m.*, u.name AS user_name, w.name AS warehouse_name, b.batch_number AS batch_number '
      'FROM stock_moves m LEFT JOIN users u ON u.id = m.user_id '
      'LEFT JOIN warehouses w ON w.id = m.warehouse_id '
      'LEFT JOIN product_batches b ON b.id = m.batch_id '
      'WHERE m.product_id = ? ORDER BY m.id DESC LIMIT 200',
      [req.params['id']],
    );
    return {
      'moves': rows
          .map((m) => {
                'change': m['qty_change'],
                'after': m['qty_after'],
                'changeMilli': m['qty_change_milli'] ?? ((m['qty_change'] as int) * 1000),
                'afterMilli': m['qty_after_milli'] ?? ((m['qty_after'] as int) * 1000),
                'reason': m['reason'],
                'warehouseId': m['warehouse_id'],
                'warehouseName': m['warehouse_name'],
                'batchId': m['batch_id'],
                'batchNumber': m['batch_number'],
                'refType': m['ref_type'],
                'refId': m['ref_id'],
                'note': m['note'],
                'userName': m['user_name'],
                'createdAt': m['created_at'],
              })
          .toList(),
    };
  }

  /// استيراد الأصناف من البرنامج السابق (الصفوف مستخرجة من Excel بعد تحديد المستخدم للأعمدة).
  /// لو الباركود أو الاسم موجود بيتحدّث، وإلا بيتضاف.
  Future<Object?> _importProducts(Request req, AuthUser u) async {
    final body = await _body(req);
    final rows = body['rows'];
    if (rows is! List || rows.isEmpty) throw ApiError(400, 'لا توجد بيانات');
    if (rows.length > 5000) throw ApiError(400, 'الدفعة كبيرة، ابعت 5000 صنف بالكتير في المرة');
    final updateQty = body['updateQty'] != false;
    var created = 0, updated = 0;
    final errors = <String>[];
    final now = nowIso();

    db.transaction(() {
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        if (r is! Map) continue;
        final name = (r['name'] as String? ?? '').trim();
        final barcode = (r['barcode'] as String? ?? '').trim();
        if (name.isEmpty) {
          errors.add('صف ${i + 1}: الاسم فارغ');
          continue;
        }
        int? cents(Object? v) => v is int && v >= 0 ? v : null;
        final existing = barcode.isNotEmpty
            ? db.selectOne('SELECT * FROM products WHERE barcode = ?', [barcode])
            : db.selectOne('SELECT * FROM products WHERE name = ? AND barcode IS NULL', [name]);
        final qty = r['qty'] is int ? r['qty'] as int : null;
        if (existing == null) {
          final id = _uuid.v4();
          db.execute(
            'INSERT INTO products(id, name, barcode, category, cost_cents, price_cents, qty, low_stock, track_stock, created_at, updated_at) '
            'VALUES(?, ?, ?, ?, ?, ?, 0, ?, 1, ?, ?)',
            [id, name, barcode.isEmpty ? null : barcode, (r['category'] as String?)?.trim(), cents(r['costCents']) ?? 0, cents(r['priceCents']) ?? 0,
             r['lowStock'] is int ? r['lowStock'] : 0, now, now],
          );
          if (qty != null && qty != 0) _moveStock(id, qty, 'import', userId: u.id, note: 'استيراد');
          created++;
        } else {
          db.execute(
            'UPDATE products SET name = ?, category = COALESCE(?, category), cost_cents = COALESCE(?, cost_cents), '
            'price_cents = COALESCE(?, price_cents), active = 1, updated_at = ? WHERE id = ?',
            [name, (r['category'] as String?)?.trim(), cents(r['costCents']), cents(r['priceCents']), now, existing['id']],
          );
          if (updateQty && qty != null && qty != existing['qty']) {
            _moveStock(existing['id'] as String, qty - (existing['qty'] as int), 'import', userId: u.id, note: 'استيراد');
          }
          updated++;
        }
      }
    });
    _audit(u.id, 'product.import', 'product', null, 'جديد $created، تحديث $updated');
    _broadcast('products');
    return {'created': created, 'updated': updated, 'errors': errors.take(50).toList()};
  }

  // ================================================================ customers (balance)

  Future<Object?> _createCustomer(Request req, AuthUser u) async {
    final body = await _body(req);
    final phone = _validPhone(body['phone']);
    final existing = db.selectOne('SELECT * FROM customers WHERE phone_norm = ?', [normalizePhone(phone)]);
    if (existing != null) return {'customer': _customerJson(existing), 'existing': true};
    final id = _uuid.v4();
    final now = nowIso();
    db.execute(
      'INSERT INTO customers(id, name, phone, phone_norm, whatsapp, notes, created_at, updated_at) VALUES(?, ?, ?, ?, ?, ?, ?, ?)',
      [id, _requiredText(body, 'name', 'اسم العميل'), phone, normalizePhone(phone), _optionalText(body, 'whatsapp'), null, now, now],
    );
    _broadcast('customers');
    return {'customer': _customerJson(db.selectOne('SELECT * FROM customers WHERE id = ?', [id])!)};
  }

  Object? _customerLedger(Request req, AuthUser u) {
    final id = req.params['id']!;
    if (db.selectOne('SELECT id FROM customers WHERE id = ?', [id]) == null) throw ApiError(404, 'العميل غير موجود');
    final entries = <Map<String, Object?>>[
      for (final s in db.select('SELECT id, number, total_cents, paid_cents, returned_cents, created_at FROM sales WHERE customer_id = ? AND total_cents - returned_cents - paid_cents <> 0', [id]))
        {'type': 'sale', 'refId': s['id'], 'label': 'فاتورة بيع #${s['number']}', 'amountCents': (s['total_cents'] as int) - (s['returned_cents'] as int) - (s['paid_cents'] as int), 'createdAt': s['created_at']},
      for (final p in db.select('SELECT * FROM customer_payments WHERE customer_id = ?', [id]))
        {'type': 'payment', 'refId': p['id'], 'label': 'تحصيل (${PaymentMethod.parse(p['method'] as String?).label})', 'amountCents': -(p['amount_cents'] as int), 'createdAt': p['created_at'], 'note': p['note']},
    ]..sort((a, b) => (b['createdAt'] as String? ?? '').compareTo(a['createdAt'] as String? ?? ''));
    return {'balanceCents': _customerBalance(id), 'entries': entries};
  }

  Future<Object?> _collectFromCustomer(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final body = await _body(req);
    final amount = _cents(body['amountCents'], 'المبلغ');
    if (amount <= 0) throw ApiError(400, 'يُرجى إدخال المبلغ');
    final method = PaymentMethod.parse(body['method'] as String?);
    final key = _validatedIdempotencyKey(body);
    final pid = _uuid.v4();
    var replayed = false;
    final result = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('customer_payment:$id', key, body);
        if (replay != null) {
          replayed = true;
          return replay;
        }
      }
      final customer = db.selectOne('SELECT * FROM customers WHERE id = ?', [id]);
      if (customer == null) throw ApiError(404, 'العميل غير موجود');
      final balance = _customerBalance(id);
      if (amount > balance) throw ApiError(400, 'المبلغ أكبر من المستحق على العميل (${_money(balance)})');
      db.execute(
        'INSERT INTO customer_payments(id, customer_id, amount_cents, method, note, user_id, created_at) VALUES(?, ?, ?, ?, ?, ?, ?)',
        [pid, id, amount, method.name, _optionalText(body, 'note'), u.id, nowIso()],
      );
      _cashMove('customer_payment', amount, method, userId: u.id, refType: 'customer', refId: id, note: customer['name'] as String);
      _postJournal(
        sourceType: 'customer_payment',
        sourceId: pid,
        description: 'تحصيل من العميل ${customer['name']}',
        lines: [
          {'accountCode': _paymentAccount(method), 'debitCents': amount, 'creditCents': 0, 'description': 'تحصيل نقدي/بنكي'},
          {'accountCode': '1400', 'debitCents': 0, 'creditCents': amount, 'description': 'تخفيض رصيد العميل'},
        ],
        userId: u.id,
      );
      _recordOutbox('customer.payment', pid, {'customerId': id, 'amountCents': amount, 'method': method.name});
      final response = <String, Object?>{'balanceCents': _customerBalance(id)};
      if (key != null) _rememberIdempotency('customer_payment:$id', key, body, response);
      return response;
    });
    if (!replayed) {
      _audit(u.id, 'customer.payment', 'customer', id, '${_money(amount)}');
      _broadcast('customers');
      _broadcast('cash');
    }
    return result;
  }

  // ================================================================ sales

  Future<Object?> _createSale(Request req, AuthUser u) async {
    await _requireLicense();
    final body = await _body(req);
    final idempotencyKey = _validatedIdempotencyKey(body);
    if (idempotencyKey != null) {
      final replay = _idempotencyReplay('sale_create', idempotencyKey, body);
      if (replay != null) return _saleDetail(replay['saleId'] as String, number: replay['number'] as int);
      final legacyKey = db.selectOne('SELECT id FROM sales WHERE idempotency_key = ?', [idempotencyKey]);
      if (legacyKey != null) throw ApiError(409, 'مفتاح منع التكرار مستخدم في سجل بيع أقدم؛ أرسل مفتاحاً جديداً');
    }
    final items = body['items'];
    if (items is! List || items.isEmpty) throw ApiError(400, 'الفاتورة فارغة');
    final customerId = body['customerId'] as String?;
    if (customerId != null && db.selectOne('SELECT id FROM customers WHERE id = ?', [customerId]) == null) {
      throw ApiError(400, 'العميل غير موجود');
    }
    final canDiscount = u.isOwner || db.setting('cashier_can_discount') != '0';

    final lines = <Map<String, Object?>>[];
    var subtotal = 0;
    for (final it in items) {
      if (it is! Map) continue;
      final quantityMilli = it['quantityMilli'] is int
          ? it['quantityMilli'] as int
          : (it['qty'] is int ? (it['qty'] as int) * 1000 : 0);
      if (quantityMilli <= 0 || quantityMilli > 100000000000) throw ApiError(400, 'الكمية غير صحيحة');
      final p = db.selectOne('SELECT * FROM products WHERE id = ? AND active = 1', [it['productId']]);
      if (p == null) throw ApiError(400, 'يوجد صنف في الفاتورة غير موجود');
      if (p['serialized'] == 1) throw ApiError(409, 'الأصناف التسلسلية التاريخية غير متاحة للبيع في نقطة بيع السوبرماركت');

      Map<String, Object?>? serializedUnit;
      Map<String, Object?>? productUnit;
      if (p['serialized'] == 1) {
        serializedUnit = db.selectOne('SELECT * FROM units WHERE id = ? AND product_id = ?', [it['unitId'], p['id']]);
        if (serializedUnit == null) throw ApiError(400, 'يُرجى تحديد الجهاز (IMEI) المراد بيعه من "${p['name']}"');
        if (serializedUnit['status'] != 'in_stock') throw ApiError(409, 'الجهاز ${serializedUnit['imei']} سبق بيعه');
        if (quantityMilli != 1000 || it['productUnitId'] != null) throw ApiError(400, 'كل جهاز مسجل بالـ IMEI يباع كوحدة واحدة');
        if (lines.any((line) => (line['serializedUnit'] as Map?)?['id'] == serializedUnit!['id'])) {
          throw ApiError(400, 'الجهاز ${serializedUnit['imei']} متكرر في الفاتورة');
        }
      } else if (it['productUnitId'] != null) {
        productUnit = db.selectOne(
          "SELECT * FROM product_units WHERE id = ? AND product_id = ? AND active = 1",
          [it['productUnitId'], p['id']],
        );
        if (productUnit == null) throw ApiError(400, 'وحدة البيع غير موجودة أو موقوفة');
      }

      final factorMilli = productUnit == null ? 1000 : productUnit['factor_milli'] as int;
      final baseQtyMilli = _toBaseQuantityMilli(quantityMilli, factorMilli);
      if (serializedUnit == null && p['track_stock'] == 1 &&
          (p['qty_milli'] as int) < baseQtyMilli &&
          db.setting('allow_negative_stock') == '0') {
        throw ApiError(400, 'الكمية المتاحة من "${p['name']}" أقل من الكمية المطلوبة');
      }

      final listPrice = serializedUnit?['price_cents'] as int? ??
          productUnit?['price_cents'] as int? ??
          p['price_cents'] as int;
      final price = it['unitPriceCents'] == null ? listPrice : _cents(it['unitPriceCents'], 'السعر');
      if (price < listPrice && !canDiscount) throw ApiError(403, 'لا يُسمح لك بالبيع بسعر أقل من السعر المحدد');
      lines.add({
        'product': p,
        'qty': quantityMilli ~/ 1000,
        'qtyMilli': quantityMilli,
        'baseQtyMilli': baseQtyMilli,
        'price': price,
        'serializedUnit': serializedUnit,
        'productUnit': productUnit,
      });
      subtotal += (price * quantityMilli + 500) ~/ 1000;
    }
    final discount = body['discountCents'] == null ? 0 : _cents(body['discountCents'], 'الخصم');
    if (discount > 0 && !canDiscount) throw ApiError(403, 'لا يُسمح لك بإجراء خصم');
    if (discount > subtotal) throw ApiError(400, 'الخصم أكبر من الفاتورة');
    final total = subtotal - discount;

    final payments = <(PaymentMethod, int)>[];
    for (final pay in (body['payments'] as List? ?? const [])) {
      if (pay is! Map) continue;
      final amount = _cents(pay['amountCents'], 'المبلغ');
      if (amount > 0) payments.add((PaymentMethod.parse(pay['method'] as String?), amount));
    }
    final paid = payments.fold<int>(0, (s, p) => s + p.$2);
    if (paid > total) throw ApiError(400, 'المدفوع أكبر من الفاتورة');
    if (paid < total && customerId == null) throw ApiError(400, 'يتطلب البيع الآجل تحديد العميل. يُرجى اختيار العميل أولاً.');

    final id = _uuid.v4();
    final now = nowIso();
    String? reusedSaleId;
    final number = db.transaction(() {
      if (idempotencyKey != null) {
        final replay = _idempotencyReplay('sale_create', idempotencyKey, body);
        if (replay != null) {
          reusedSaleId = replay['saleId'] as String;
          return replay['number'] as int;
        }
        final legacyKey = db.selectOne('SELECT id FROM sales WHERE idempotency_key = ?', [idempotencyKey]);
        if (legacyKey != null) throw ApiError(409, 'مفتاح منع التكرار مستخدم في سجل بيع أقدم؛ أرسل مفتاحاً جديداً');
      }
      final number = db.selectOne('SELECT COALESCE(MAX(number), 0) + 1 AS n FROM sales')!['n'] as int;
      final session = _openSessionId(u.id);
      db.execute(
        'INSERT INTO sales(id, number, customer_id, session_id, subtotal_cents, discount_cents, total_cents, paid_cents, note, user_id, created_at, idempotency_key) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, number, customerId, session, subtotal, discount, total, paid, _optionalText(body, 'note'), u.id, now, idempotencyKey],
      );
      for (final l in lines) {
        final plannedProduct = l['product'] as Map<String, Object?>;
        final p = db.selectOne(
          'SELECT * FROM products WHERE id = ? AND active = 1',
          [plannedProduct['id']],
        );
        if (p == null) throw ApiError(409, 'أحد أصناف الفاتورة لم يعد متاحاً للبيع');
        l['product'] = p;
        final serializedUnit = l['serializedUnit'] as Map<String, Object?>?;
        final plannedProductUnit = l['productUnit'] as Map<String, Object?>?;
        Map<String, Object?>? productUnit;
        if (plannedProductUnit != null) {
          productUnit = db.selectOne(
            'SELECT * FROM product_units WHERE id = ? AND product_id = ? AND active = 1',
            [plannedProductUnit['id'], p['id']],
          );
          if (productUnit == null || productUnit['factor_milli'] != plannedProductUnit['factor_milli']) {
            throw ApiError(409, 'تغيرت وحدة البيع أو أُوقفت؛ حدّث السلة ثم أعد المحاولة');
          }
          l['productUnit'] = productUnit;
        }
        final quantityMilli = l['qtyMilli'] as int;
        final baseQtyMilli = l['baseQtyMilli'] as int;
        final batchAllocations = serializedUnit == null ? _consumeProductBatches(p['id'] as String, baseQtyMilli) : const <Map<String, Object?>>[];
        db.execute(
          'INSERT INTO sale_items(id, sale_id, product_id, name, qty, qty_milli, base_qty_milli, batch_allocations, unit_price_cents, cost_cents, unit_id, product_unit_id) '
          'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            _uuid.v4(), id, p['id'], p['name'], quantityMilli ~/ 1000, quantityMilli, baseQtyMilli,
            jsonEncode(batchAllocations), l['price'],
            serializedUnit?['cost_cents'] ?? (p['track_stock'] == 1 ? p['cost_cents'] : 0),
            serializedUnit?['id'], productUnit?['id'],
          ],
        );
        if (serializedUnit != null) {
          db.execute("UPDATE units SET status = 'sold', sale_id = ?, sold_at = ?, updated_at = ? WHERE id = ?", [id, now, now, serializedUnit['id']]);
        }
        _moveStockMilli(
          p['id'] as String,
          -baseQtyMilli,
          'sale',
          refType: 'sale',
          refId: id,
          userId: u.id,
          note: serializedUnit == null ? null : 'IMEI ${serializedUnit['imei']}',
          updateWarehouseStock: batchAllocations.isEmpty,
          recordLedger: batchAllocations.isEmpty,
        );
        if (batchAllocations.isNotEmpty) {
          var runningGlobal = (db.selectOne('SELECT qty_milli FROM products WHERE id = ?', [p['id']])!['qty_milli'] as int) + baseQtyMilli;
          for (final allocation in batchAllocations) {
            final allocated = allocation['quantityMilli'] as int;
            runningGlobal -= allocated;
            db.execute(
              'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
              'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
              [p['id'], -(allocated ~/ 1000), runningGlobal ~/ 1000, -allocated, runningGlobal, allocation['warehouseId'], allocation['batchId'], 'sale', 'sale', id, 'صرف FEFO', u.id, now],
            );
          }
        }
      }
      if (lines.any((l) => l['serializedUnit'] != null)) _broadcast('units');
      for (final (method, amount) in payments) {
        _cashMove('sale', amount, method, userId: u.id, refType: 'sale', refId: id, note: 'فاتورة #$number');
      }
      final costOfGoods = lines.fold<int>(0, (sum, line) {
        final p = line['product'] as Map<String, Object?>;
        if (p['track_stock'] != 1) return sum;
        final unit = line['serializedUnit'] as Map<String, Object?>?;
        final cost = (unit?['cost_cents'] as int?) ?? (p['cost_cents'] as int);
        return sum + (cost * (line['baseQtyMilli'] as int) + 500) ~/ 1000;
      });
      final journalLines = <Map<String, Object?>>[
        for (final payment in payments) {'accountCode': _paymentAccount(payment.$1), 'debitCents': payment.$2, 'creditCents': 0, 'description': 'المقبوض من فاتورة البيع'},
        if (total > paid) {'accountCode': '1400', 'debitCents': total - paid, 'creditCents': 0, 'description': 'ذمم العميل'},
        if (total > 0) {'accountCode': '4100', 'debitCents': 0, 'creditCents': total, 'description': 'إيراد المبيعات'},
        if (costOfGoods > 0) {'accountCode': '5100', 'debitCents': costOfGoods, 'creditCents': 0, 'description': 'تكلفة البضاعة المباعة'},
        if (costOfGoods > 0) {'accountCode': '1300', 'debitCents': 0, 'creditCents': costOfGoods, 'description': 'تخفيض المخزون'},
      ];
      if (journalLines.isNotEmpty) {
        _postJournal(sourceType: 'sale', sourceId: id, description: 'بيع رقم $number', lines: journalLines, userId: u.id);
      }
      if (idempotencyKey != null) {
        _rememberIdempotency('sale_create', idempotencyKey, body, {'saleId': id, 'number': number});
      }
      _recordOutbox('sale.created', id, {
        'id': id,
        'number': number,
        'customerId': customerId,
        'subtotalCents': subtotal,
        'discountCents': discount,
        'totalCents': total,
        'paidCents': paid,
        'items': [
          for (final line in lines) {
            'productId': (line['product'] as Map<String, Object?>)['id'],
            'quantityMilli': line['qtyMilli'],
            'baseQuantityMilli': line['baseQtyMilli'],
            'productUnitId': (line['productUnit'] as Map<String, Object?>?)?['id'],
            'unitPriceCents': line['price'],
          },
        ],
        'payments': [for (final payment in payments) {'method': payment.$1.name, 'amountCents': payment.$2}],
      });
        return number;
    });
    if (reusedSaleId != null) return _saleDetail(reusedSaleId!, number: number);
    _audit(u.id, 'sale.create', 'sale', id, '#$number ${_money(total)}${paid < total ? ' (آجل ${_money(total - paid)})' : ''}');
    _broadcast('products');
    _broadcast('sales');
    _broadcast('cash');
    if (customerId != null) _broadcast('customers');
    return _saleDetail(id, number: number);
  }

  Map<String, Object?> _saleSummary(Map<String, Object?> s) => {
        'id': s['id'],
        'number': s['number'],
        'customerId': s['customer_id'],
        'customerName': s['customer_name'],
        'subtotalCents': s['subtotal_cents'],
        'discountCents': s['discount_cents'],
        'totalCents': s['total_cents'],
        'paidCents': s['paid_cents'],
        'returnedCents': s['returned_cents'],
        'dueCents': (s['total_cents'] as int) - (s['returned_cents'] as int) - (s['paid_cents'] as int),
        'itemsCount': s['items_count'],
        'userName': s['user_name'],
        'note': s['note'],
        'createdAt': s['created_at'],
      };

  static const _saleSelect = '''
    SELECT s.*, c.name AS customer_name, u.name AS user_name,
           (SELECT COALESCE(SUM(qty), 0) FROM sale_items i WHERE i.sale_id = s.id) AS items_count
    FROM sales s LEFT JOIN customers c ON c.id = s.customer_id LEFT JOIN users u ON u.id = s.user_id''';

  Object? _listSales(Request req, AuthUser u) {
    final qp = req.url.queryParameters;
    final q = (qp['q'] ?? '').trim();
    final where = <String>[];
    final params = <Object?>[];
    if (q.isNotEmpty) {
      final n = int.tryParse(latinDigits(q));
      where.add('(c.name LIKE ?${n != null ? ' OR s.number = ?' : ''} OR EXISTS (SELECT 1 FROM sale_items i WHERE i.sale_id = s.id AND i.name LIKE ?))');
      params.add('%$q%');
      if (n != null) params.add(n);
      params.add('%$q%');
    }
    if (qp['from'] != null) {
      where.add('s.created_at >= ?');
      params.add(_validDate(qp['from']));
    }
    if (qp['to'] != null) {
      where.add('s.created_at < ?');
      params.add(_validDate(qp['to']));
    }
    if (qp['due'] == '1') where.add('s.total_cents - s.returned_cents - s.paid_cents > 0');
    final limit = (int.tryParse(qp['limit'] ?? '') ?? 100).clamp(1, 500);
    final rows = db.select('$_saleSelect ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY s.created_at DESC LIMIT ?', [...params, limit]);
    return {'sales': rows.map(_saleSummary).toList()};
  }

  Object? _getSale(Request req, AuthUser u) => _saleDetail(req.params['id']!, showCost: u.isOwner);

  Map<String, Object?> _saleDetail(String id, {int? number, bool showCost = false}) {
    final s = db.selectOne('$_saleSelect WHERE s.id = ?', [id]);
    if (s == null) throw ApiError(404, 'الفاتورة غير موجودة');
    final items = db.select(
      'SELECT i.*, x.imei, x.imei2, x.condition, COALESCE(x.warranty_months, p.warranty_months, 0) AS warranty_months '
      'FROM sale_items i LEFT JOIN units x ON x.id = i.unit_id LEFT JOIN products p ON p.id = i.product_id WHERE i.sale_id = ? ORDER BY i.rowid',
      [id],
    );
    final moves = db.select("SELECT * FROM cash_moves WHERE ref_type = 'sale' AND ref_id = ? ORDER BY created_at", [id]);
    return {
      'sale': _saleSummary(s),
      'items': items
          .map((i) => {
                'id': i['id'],
                'productId': i['product_id'],
                'name': i['name'],
                'qty': i['qty'],
                'qtyMilli': i['qty_milli'],
                'baseQtyMilli': i['base_qty_milli'],
                'returnedQty': i['returned_qty'],
                'returnedQtyMilli': i['returned_qty_milli'],
                'returnedBaseQtyMilli': i['returned_base_qty_milli'],
                'productUnitId': i['product_unit_id'],
                'unitPriceCents': i['unit_price_cents'],
                'unitId': i['unit_id'],
                if (showCost) 'costCents': i['cost_cents'],
              })
          .toList(),
      'payments': moves
          .map((m) => {'type': m['type'], 'amountCents': m['amount_cents'], 'method': m['method'], 'createdAt': m['created_at']})
          .toList(),
    };
  }

  Future<Object?> _returnSale(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final body = await _body(req);
    final wanted = body['items'];
    if (wanted is! List || wanted.isEmpty) throw ApiError(400, 'يُرجى تحديد الأصناف المراد إرجاعها');

    final rawKey = body['idempotencyKey'];
    if (rawKey != null && rawKey is! String) throw ApiError(400, 'مفتاح منع التكرار غير صحيح');
    final idempotencyKey = rawKey is String ? rawKey.trim() : null;
    if (idempotencyKey != null && (idempotencyKey.length < 8 || idempotencyKey.length > 128)) {
      throw ApiError(400, 'مفتاح منع التكرار غير صحيح');
    }
    final method = PaymentMethod.parse(body['method'] as String?);
    final idempotencyBody = <String, dynamic>{...body, '_saleId': id};

    // All reads that determine returnable quantities now occur inside BEGIN IMMEDIATE.
    // This serializes concurrent returns and prevents two requests from returning
    // the same remaining quantity.
    final result = db.transaction(() {
      if (idempotencyKey != null) {
        final replay = _idempotencyReplay('sale_return', idempotencyKey, idempotencyBody);
        if (replay != null) {
          return <String, Object?>{...replay, 'replayed': true};
        }
      }
      final sale = db.selectOne('SELECT * FROM sales WHERE id = ?', [id]);
      if (sale == null) throw ApiError(404, 'الفاتورة غير موجودة');

      if (idempotencyKey != null) {
        final legacyKey = db.selectOne('SELECT id FROM sale_returns WHERE idempotency_key = ?', [idempotencyKey]);
        if (legacyKey != null) {
          throw ApiError(409, 'مفتاح منع التكرار مستخدم في سجل أقدم لا يحتوي بصمة الطلب؛ أرسل مفتاحاً جديداً');
        }
      }

      var value = 0;
      final plan = <({Map<String, Object?> item, int qtyMilli, int baseQtyMilli})>[];
      final seenItems = <String>{};
      for (final raw in wanted) {
        if (raw is! Map || raw['saleItemId'] is! String) {
          throw ApiError(400, 'بيانات بند المرتجع غير صحيحة');
        }
        final saleItemId = raw['saleItemId'] as String;
        if (!seenItems.add(saleItemId)) {
          throw ApiError(400, 'لا تكرر الصنف نفسه في مستند المرتجع');
        }
        final item = db.selectOne(
          'SELECT * FROM sale_items WHERE id = ? AND sale_id = ?',
          [saleItemId, id],
        );
        if (item == null) throw ApiError(400, 'الصنف غير مدرج في هذه الفاتورة');

        final qtyMilli = raw['quantityMilli'] is int
            ? raw['quantityMilli'] as int
            : (raw['qty'] is int ? (raw['qty'] as int) * 1000 : 0);
        final soldQtyMilli = (item['qty_milli'] as int?) ?? ((item['qty'] as int) * 1000);
        final returnedQtyMilli = (item['returned_qty_milli'] as int?) ?? ((item['returned_qty'] as int) * 1000);
        final leftMilli = soldQtyMilli - returnedQtyMilli;
        if (qtyMilli <= 0) throw ApiError(400, 'كمية المرتجع يجب أن تكون أكبر من صفر');
        if (qtyMilli > leftMilli) {
          throw ApiError(400, 'لا يمكن إرجاع كمية تتجاوز الكمية المباعة المتبقية من "${item['name']}"');
        }

        final soldBaseQtyMilli = (item['base_qty_milli'] as int?) ?? soldQtyMilli;
        final convertedBase = qtyMilli * soldBaseQtyMilli;
        if (convertedBase % soldQtyMilli != 0) {
          throw ApiError(400, 'كمية المرتجع لا تتوافق مع دقة وحدة البيع');
        }
        final baseQtyMilli = convertedBase ~/ soldQtyMilli;
        plan.add((item: item, qtyMilli: qtyMilli, baseQtyMilli: baseQtyMilli));
        value += (qtyMilli * (item['unit_price_cents'] as int) + 500) ~/ 1000;
      }
      if (plan.isEmpty) throw ApiError(400, 'يُرجى تحديد الأصناف المراد إرجاعها');

      // الخصم بيتوزع على الأصناف بالنسبة، فالمرتجع بيتحسب بعد الخصم.
      final subtotal = sale['subtotal_cents'] as int;
      if ((sale['discount_cents'] as int) > 0 && subtotal > 0) {
        value = (value * (sale['total_cents'] as int) + subtotal ~/ 2) ~/ subtotal;
      }

      // المرتجع بيقلل الآجل الأول، والباقي بيرجع للعميل فلوس.
      final due = (sale['total_cents'] as int) -
          (sale['returned_cents'] as int) -
          (sale['paid_cents'] as int);
      final cashBack = (value - (due > 0 ? due : 0)).clamp(0, value);
      final returnId = _uuid.v4();
      final returnedCost = plan.fold<int>(0, (sum, entry) {
        final productId = entry.item['product_id'] as String?;
        if (productId == null) return sum;
        final product = db.selectOne('SELECT track_stock FROM products WHERE id = ?', [productId]);
        if (product == null || product['track_stock'] != 1) return sum;
        return sum + ((entry.item['cost_cents'] as int) * entry.baseQtyMilli + 500) ~/ 1000;
      });
      final returnNo = db.selectOne(
        'SELECT COALESCE(MAX(return_no), 0) + 1 AS n FROM sale_returns',
      )!['n'] as int;
      final now = nowIso();

      db.execute(
        'INSERT INTO sale_returns(id, return_no, sale_id, total_cents, cash_back_cents, payment_method, idempotency_key, note, user_id, created_at) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [returnId, returnNo, id, value, cashBack, method.name, idempotencyKey, _optionalText(body, 'note'), u.id, now],
      );

      for (final entry in plan) {
        final item = entry.item;
        final qtyMilli = entry.qtyMilli;
        final baseQtyMilli = entry.baseQtyMilli;
        final originalBatchAllocations = item['batch_allocations'] as String? ?? '[]';
        final hasBatchAllocations = (jsonDecode(originalBatchAllocations) as List).isNotEmpty;
        final returnedBatchAllocations = _restoreProductBatches(item, baseQtyMilli);

        db.execute(
          'UPDATE sale_items SET returned_qty = (returned_qty_milli + ?) / 1000, '
          'returned_qty_milli = returned_qty_milli + ?, returned_base_qty_milli = returned_base_qty_milli + ?, '
          'returned_batch_allocations = ? WHERE id = ?',
          [qtyMilli, qtyMilli, baseQtyMilli, returnedBatchAllocations, item['id']],
        );
        db.execute(
          'INSERT INTO sale_return_items(id, sale_return_id, sale_item_id, product_id, quantity_milli, base_quantity_milli, unit_price_cents, cost_cents, returned_batch_allocations) '
          'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [_uuid.v4(), returnId, item['id'], item['product_id'], qtyMilli, baseQtyMilli,
            item['unit_price_cents'], item['cost_cents'], returnedBatchAllocations],
        );

        if (item['product_id'] != null) {
          _moveStockMilli(
            item['product_id'] as String,
            baseQtyMilli,
            'return',
            refType: 'sale',
            refId: id,
            userId: u.id,
            updateWarehouseStock: !hasBatchAllocations,
            recordLedger: !hasBatchAllocations,
          );
          if (hasBatchAllocations) {
            final allocations = (jsonDecode(returnedBatchAllocations) as List).whereType<Map>().toList();
            var runningGlobal = (db.selectOne(
              'SELECT qty_milli FROM products WHERE id = ?',
              [item['product_id']],
            )!['qty_milli'] as int) - baseQtyMilli;
            for (final allocation in allocations) {
              final allocated = allocation['quantityMilli'] as int;
              runningGlobal += allocated;
              db.execute(
                'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
                'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [item['product_id'], allocated ~/ 1000, runningGlobal ~/ 1000, allocated, runningGlobal,
                  allocation['warehouseId'], allocation['batchId'], 'return', 'sale', id,
                  'إرجاع إلى الدفعة الأصلية', u.id, nowIso()],
              );
            }
          }
        }
        if (item['unit_id'] != null) {
          db.execute(
            "UPDATE units SET status = 'in_stock', sale_id = NULL, sold_at = NULL, updated_at = ? WHERE id = ?",
            [nowIso(), item['unit_id']],
          );
          _broadcast('units');
        }
      }

      db.execute(
        'UPDATE sales SET returned_cents = returned_cents + ?, paid_cents = paid_cents - ? WHERE id = ?',
        [value, cashBack, id],
      );
      if (cashBack > 0) {
        _cashMove(
          'sale_refund',
          -cashBack,
          method,
          userId: u.id,
          refType: 'sale',
          refId: id,
          note: 'مرتجع فاتورة #${sale['number']}',
        );
      }

      final journalLines = <Map<String, Object?>>[
        if (value > 0) {'accountCode': '4300', 'debitCents': value, 'creditCents': 0, 'description': 'مردودات المبيعات'},
        if (cashBack > 0) {'accountCode': _paymentAccount(method), 'debitCents': 0, 'creditCents': cashBack, 'description': 'المبلغ المعاد للعميل'},
        if (value > cashBack) {'accountCode': '1400', 'debitCents': 0, 'creditCents': value - cashBack, 'description': 'تخفيض ذمم العميل'},
        if (returnedCost > 0) {'accountCode': '1300', 'debitCents': returnedCost, 'creditCents': 0, 'description': 'إعادة البضاعة للمخزون'},
        if (returnedCost > 0) {'accountCode': '5100', 'debitCents': 0, 'creditCents': returnedCost, 'description': 'عكس تكلفة البضاعة المباعة'},
      ];
      if (journalLines.isNotEmpty) {
        _postJournal(
          sourceType: 'sale_return',
          sourceId: returnId,
          description: 'مرتجع فاتورة #${sale['number']}',
          lines: journalLines,
          userId: u.id,
        );
      }
      _recordOutbox('sale.returned', returnId, {
        'saleId': id,
        'returnNumber': returnNo,
        'returnValueCents': value,
        'cashBackCents': cashBack,
        'method': method.name,
        'items': [
          for (final entry in plan)
            {'saleItemId': entry.item['id'], 'quantityMilli': entry.qtyMilli, 'baseQuantityMilli': entry.baseQtyMilli},
        ],
      });

      final response = <String, Object?>{
        'returnId': returnId,
        'returnNumber': returnNo,
        'refundCents': cashBack,
        'returnValueCents': value,
        'replayed': false,
      };
      if (idempotencyKey != null) _rememberIdempotency('sale_return', idempotencyKey, idempotencyBody, response);
      return response;
    });

    if (result['replayed'] != true) {
      _audit(u.id, 'sale.return', 'sale', id, '#${result['returnNumber']} ${_money(result['returnValueCents'] as int)}');
      _broadcast('products');
      _broadcast('sales');
      _broadcast('cash');
    }
    return {
      ..._saleDetail(id),
      'refundCents': result['refundCents'],
      'returnValueCents': result['returnValueCents'],
      'returnId': result['returnId'],
      'returnNumber': result['returnNumber'],
      'idempotentReplay': result['replayed'],
    };
  }

  // ================================================================ cash drawer

  /// يعيد هذا الإجراء الوردية المفتوحة، أو ينشئ وردية جديدة برصيد النقدية المتبقي في الخزنة من المرة السابقة.
  String _openSessionId(String? userId) {
    final open = db.selectOne('SELECT id FROM register_sessions WHERE closed_at IS NULL ORDER BY opened_at DESC LIMIT 1');
    if (open != null) return open['id'] as String;
    final last = db.selectOne('SELECT kept_cash_cents FROM register_sessions WHERE closed_at IS NOT NULL ORDER BY closed_at DESC LIMIT 1');
    final id = _uuid.v4();
    db.execute(
      'INSERT INTO register_sessions(id, branch_id, opened_by, opened_at, opening_cash_cents) VALUES(?, ?, ?, ?, ?)',
      [id, db.selectOne('SELECT id FROM branches WHERE is_local = 1 LIMIT 1')?['id'], userId, nowIso(), last?['kept_cash_cents'] ?? 0],
    );
    return id;
  }

  String _cashMove(String type, int amount, PaymentMethod method,
      {String? userId, String? refType, String? refId, String? category, String? note}) {
    final id = _uuid.v4();
    db.execute(
      'INSERT INTO cash_moves(id, session_id, type, amount_cents, method, category, ref_type, ref_id, note, user_id, created_at) '
      'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [id, _openSessionId(userId), type, amount, method.name, category, refType, refId, note, userId, nowIso()],
    );
    return id;
  }

  Map<String, Object?> _sessionSummary(String sessionId, {bool withMoves = false}) {
    final s = db.selectOne(
      'SELECT r.*, o.name AS opened_by_name, c.name AS closed_by_name FROM register_sessions r '
      'LEFT JOIN users o ON o.id = r.opened_by LEFT JOIN users c ON c.id = r.closed_by WHERE r.id = ?',
      [sessionId],
    )!;
    final byMethod = <String, int>{for (final m in PaymentMethod.values) m.name: 0};
    final byType = <String, int>{};
    const legacyTypes = {'repair_payment', 'repair_refund', 'used_purchase'};
    for (final r in db.select('SELECT type, method, SUM(amount_cents) AS s FROM cash_moves WHERE session_id = ? GROUP BY type, method', [sessionId])) {
      byMethod[r['method'] as String] = (byMethod[r['method']] ?? 0) + (r['s'] as int);
      final type = legacyTypes.contains(r['type']) ? 'legacy_archive' : r['type'] as String;
      byType[type] = (byType[type] ?? 0) + (r['s'] as int);
    }
    final opening = s['opening_cash_cents'] as int;
    return {
      'id': s['id'],
      'openedAt': s['opened_at'],
      'openedBy': s['opened_by_name'],
      'closedAt': s['closed_at'],
      'closedBy': s['closed_by_name'],
      'openingCashCents': opening,
      'byMethod': byMethod,
      'byType': byType,
      'expectedCashCents': s['closed_at'] == null ? opening + byMethod['cash']! : s['expected_cash_cents'],
      'countedCashCents': s['counted_cash_cents'],
      'keptCashCents': s['kept_cash_cents'],
      'differenceCents': s['counted_cash_cents'] == null ? null : (s['counted_cash_cents'] as int) - (s['expected_cash_cents'] as int),
      'note': s['note'],
      // آخر الحركات بس: لو اليوم ما اتقفلش أسابيع، الحركات بتبقى بالآلاف وكانت بتتقل السيرفر كله
      if (withMoves) 'movesCount': db.selectOne("SELECT COUNT(*) AS c FROM cash_moves WHERE session_id = ? AND type NOT IN ('repair_payment', 'repair_refund', 'used_purchase')", [sessionId])!['c'],
      if (withMoves)
        'moves': db
            .select("SELECT m.*, u.name AS user_name FROM cash_moves m LEFT JOIN users u ON u.id = m.user_id WHERE m.session_id = ? AND m.type NOT IN ('repair_payment', 'repair_refund', 'used_purchase') "
                'ORDER BY m.created_at DESC LIMIT $_cashMovesShown', [sessionId])
            .map((m) => {
                  'id': m['id'],
                  'type': m['type'],
                  'amountCents': m['amount_cents'],
                  'method': m['method'],
                  'category': m['category'],
                  'refType': m['ref_type'],
                  'refId': m['ref_id'],
                  'note': m['note'],
                  'userName': m['user_name'],
                  'createdAt': m['created_at'],
                })
            .toList(),
    };
  }

  Object? _cashCurrent(Request req, AuthUser u) {
    final id = db.transaction(() => _openSessionId(u.id));
    return {'session': _sessionSummary(id, withMoves: true), 'expenseCategories': defaultExpenseCategories};
  }

  Future<Object?> _addCashMove(Request req, AuthUser u) async {
    final body = await _body(req);
    final type = body['type'];
    if (!const {'expense', 'deposit', 'withdraw', 'cash_from_safe'}.contains(type)) throw ApiError(400, 'نوع الحركة غير صحيح');
    final amount = _cents(body['amountCents'], 'المبلغ');
    if (amount <= 0) throw ApiError(400, 'يُرجى إدخال المبلغ');
    if ((type == 'withdraw' || type == 'cash_from_safe') && !u.isOwner) throw ApiError(403, 'هذه الحركة لصاحب المحل فقط');
    final note = _optionalText(body, 'note');
    final category = _optionalText(body, 'category');
    if (type == 'expense' && note == null && category == null) throw ApiError(400, 'يُرجى تحديد بند المصروف');
    final method = PaymentMethod.parse(body['method'] as String?);
    if (type == 'cash_from_safe' && method != PaymentMethod.cash) {
      throw ApiError(400, 'التحويل من الخزنة الآمنة إلى الدرج يجب أن يكون نقدياً');
    }
    final key = _validatedIdempotencyKey(body);
    var replayed = false;
    final response = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('cash_move', key, body);
        if (replay != null) { replayed = true; return replay; }
      }
      if (type == 'cash_from_safe') {
        final safeBalance = db.selectOne(
          'SELECT COALESCE(SUM(l.debit_cents - l.credit_cents), 0) AS balance FROM journal_lines l JOIN accounts a ON a.id = l.account_id JOIN journal_entries e ON e.id = l.entry_id WHERE a.code = \'1110\' AND e.status = \'posted\'',
        )!['balance'] as int;
        if (amount > safeBalance) throw ApiError(409, 'المبلغ المطلوب أكبر من النقدية المتاحة في الخزنة الآمنة');
      }
      final cashMoveId = _cashMove(type as String,
          (type == 'deposit' || type == 'cash_from_safe') ? amount : -amount,
          method, userId: u.id, category: category, note: note);
      if (type == 'expense') {
        final expenseAccount = switch (category) {
          'إيجار' => '6100',
          'رواتب' => '6200',
          'كهرباء' => '6300',
          'مواصلات' => '6400',
          'تصليحات للمحل' => '6500',
          _ => '6900',
        };
        _postJournal(
          sourceType: 'cash_expense',
          sourceId: cashMoveId,
          description: 'مصروف: ${category ?? note ?? ''}',
          lines: [
            {'accountCode': expenseAccount, 'debitCents': amount, 'creditCents': 0, 'description': category},
            {'accountCode': _paymentAccount(method), 'debitCents': 0, 'creditCents': amount, 'description': 'صرف من الصندوق/البنك'},
          ],
          userId: u.id,
        );
      } else if (type == 'deposit') {
        _postJournal(
          sourceType: 'cash_deposit',
          sourceId: cashMoveId,
          description: 'إيداع مالك إلى الخزنة/البنك',
          lines: [
            {'accountCode': _paymentAccount(method), 'debitCents': amount, 'creditCents': 0, 'description': 'زيادة النقدية'},
            {'accountCode': '3100', 'debitCents': 0, 'creditCents': amount, 'description': 'رأس مال مودع'},
          ],
          userId: u.id,
        );
      } else if (type == 'cash_from_safe') {
        _postJournal(
          sourceType: 'cash_from_safe',
          sourceId: cashMoveId,
          description: 'سحب نقدية من الخزنة الآمنة إلى الدرج',
          lines: [
            {'accountCode': '1100', 'debitCents': amount, 'creditCents': 0, 'description': 'زيادة نقدية الدرج'},
            {'accountCode': '1110', 'debitCents': 0, 'creditCents': amount, 'description': 'تخفيض النقدية المحفوظة'},
          ],
          userId: u.id,
        );
      } else {
        _postJournal(
          sourceType: 'cash_withdrawal',
          sourceId: cashMoveId,
          description: 'مسحوبات المالك من الخزنة/البنك',
          lines: [
            {'accountCode': '3400', 'debitCents': amount, 'creditCents': 0, 'description': 'مسحوبات المالك'},
            {'accountCode': _paymentAccount(method), 'debitCents': 0, 'creditCents': amount, 'description': 'تخفيض النقدية'},
          ],
          userId: u.id,
        );
      }
      _recordOutbox('cash.$type', cashMoveId, {
        'amountCents': amount, 'method': method.name, 'category': category, 'note': note,
      });
      final sessionId = _openSessionId(u.id);
      final result = <String, Object?>{'session': _sessionSummary(sessionId)};
      if (key != null) _rememberIdempotency('cash_move', key, body, result);
      return result;
    });
    if (!replayed) {
      _audit(u.id, 'cash.$type', 'cash', null, '${_money(amount)} ${note ?? body['category'] ?? ''}');
      _broadcast('cash');
    }
    return response;
  }

  Future<Object?> _closeCash(Request req, AuthUser u) async {
    final body = await _body(req);
    final counted = _cents(body['countedCashCents'], 'النقدية الموجودة في الصندوق');
    final kept = body['keptCashCents'] == null ? counted : _cents(body['keptCashCents'], 'المبلغ المتبقي في الصندوق');
    if (kept > counted) throw ApiError(400, 'المبلغ المتبقي في الصندوق يتجاوز المبلغ الذي جرى إحصاؤه');
    final key = _validatedIdempotencyKey(body);
    var replayed = false;
    final result = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('cash_close', key, body);
        if (replay != null) { replayed = true; return replay; }
      }
      final open = db.selectOne(
        'SELECT id FROM register_sessions WHERE closed_at IS NULL ORDER BY opened_at DESC LIMIT 1',
      );
      if (open == null) throw ApiError(409, 'لا توجد وردية مفتوحة لإغلاقها');
      final id = open['id'] as String;
      final summary = _sessionSummary(id);
      final expected = summary['expectedCashCents'] as int;
      final difference = counted - expected;
      if (difference > 0) {
        final moveId = _cashMove('cash_overage', difference, PaymentMethod.cash,
            userId: u.id, refType: 'register_session', refId: id, note: 'زيادة جرد الخزنة');
        _postJournal(
          sourceType: 'cash_overage',
          sourceId: moveId,
          description: 'زيادة فعلية في جرد الخزنة',
          lines: [
            {'accountCode': '1100', 'debitCents': difference, 'creditCents': 0, 'description': 'زيادة النقدية الفعلية'},
            {'accountCode': '4200', 'debitCents': 0, 'creditCents': difference, 'description': 'فروقات خزنة دائنة'},
          ],
          userId: u.id,
        );
        _recordOutbox('cash.overage', moveId, {'sessionId': id, 'amountCents': difference});
      } else if (difference < 0) {
        final shortage = -difference;
        final moveId = _cashMove('cash_shortage', -shortage, PaymentMethod.cash,
            userId: u.id, refType: 'register_session', refId: id, note: 'عجز جرد الخزنة');
        _postJournal(
          sourceType: 'cash_shortage',
          sourceId: moveId,
          description: 'عجز فعلي في جرد الخزنة',
          lines: [
            {'accountCode': '6900', 'debitCents': shortage, 'creditCents': 0, 'description': 'عجز الخزنة'},
            {'accountCode': '1100', 'debitCents': 0, 'creditCents': shortage, 'description': 'نقص النقدية الفعلية'},
          ],
          userId: u.id,
        );
        _recordOutbox('cash.shortage', moveId, {'sessionId': id, 'amountCents': shortage});
      }
      final movedToSafe = counted - kept;
      if (movedToSafe > 0) {
        final moveId = _cashMove('cash_to_safe', -movedToSafe, PaymentMethod.cash,
            userId: u.id, refType: 'register_session', refId: id, note: 'تحويل النقدية المتبقية إلى الخزنة الآمنة');
        _postJournal(
          sourceType: 'cash_to_safe',
          sourceId: moveId,
          description: 'تحويل فائض درج نقطة البيع إلى النقدية المحفوظة',
          lines: [
            {'accountCode': '1110', 'debitCents': movedToSafe, 'creditCents': 0, 'description': 'نقدية محفوظة بالخزنة'},
            {'accountCode': '1100', 'debitCents': 0, 'creditCents': movedToSafe, 'description': 'تخفيض نقدية درج نقطة البيع'},
          ],
          userId: u.id,
        );
        _recordOutbox('cash.moved_to_safe', moveId, {'sessionId': id, 'amountCents': movedToSafe});
      }
      db.execute(
        'UPDATE register_sessions SET closed_by = ?, closed_at = ?, expected_cash_cents = ?, counted_cash_cents = ?, kept_cash_cents = ?, note = ? WHERE id = ? AND closed_at IS NULL',
        [u.id, nowIso(), expected, counted, kept, _optionalText(body, 'note'), id],
      );
      final response = <String, Object?>{'closed': _sessionSummary(id)};
      if (key != null) _rememberIdempotency('cash_close', key, body, response);
      return response;
    });
    if (!replayed) {
      final closed = result['closed'] as Map;
      final expected = closed['expectedCashCents'] as int;
      final difference = counted - expected;
      _audit(u.id, 'cash.close', 'cash', closed['id'] as String,
          'متوقع ${_money(expected)} • اتعد ${_money(counted)}${difference != 0 ? ' • فرق ${_money(difference)}' : ''}');
      _broadcast('cash');
    }
    return result;
  }

  Object? _cashSessions(Request req, AuthUser u) {
    final rows = db.select('SELECT id FROM register_sessions ORDER BY opened_at DESC LIMIT 60');
    return {'sessions': rows.map((r) => _sessionSummary(r['id'] as String)).toList()};
  }
}
