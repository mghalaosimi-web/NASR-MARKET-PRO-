part of 'api_server.dart';

/// Inventory-specific APIs. Quantities are represented in milli-base-units
/// to avoid floating-point drift; legacy integer quantities remain mirrored.
extension _InventoryRoutes on AbdulmalikErpServer {
  void _registerInventoryRoutes(Router r) {
    r.get('/api/warehouses', _authed(_listWarehouses, only: _cashStaff));
    r.get('/api/warehouses/<id>/stock', _authed(_warehouseStock, only: _cashStaff));
    r.get('/api/inventory/transfers', _authed(_listTransfers, only: {'owner'}));
    r.post('/api/inventory/transfers', _authed(_createTransfer, only: {'owner', 'reception'}));
    r.get('/api/inventory/reconciliation', _authed(_inventoryReconciliation, only: {'owner'}));
    r.get('/api/inventory/counts', _authed(_listCounts, only: {'owner'}));
    r.get('/api/inventory/counts/<id>', _authed(_countDetails, only: {'owner'}));
    r.post('/api/inventory/counts', _authed(_createCount, only: {'owner'}));
    r.post('/api/inventory/counts/<id>/items', _authed(_recordCountItems, only: {'owner'}));
    r.post('/api/inventory/counts/<id>/approve', _authed(_approveCount, only: {'owner'}));
    r.post('/api/warehouses', _authed(_createWarehouse, only: {'owner'}));
    r.get('/api/products/<id>/units', _authed(_listProductUnits, only: _cashStaff));
    r.post('/api/products/<id>/units', _authed(_createProductUnit, only: {'owner'}));
    r.patch('/api/products/<id>/units/<unitId>', _authed(_updateProductUnit, only: {'owner'}));
    r.get('/api/products/<id>/batches', _authed(_listProductBatches, only: _cashStaff));
    r.post('/api/products/<id>/batches', _authed(_receiveProductBatch, only: {'owner', 'reception'}));
    r.post('/api/products/<id>/batches/<batchId>/status', _authed(_changeBatchStatus, only: {'owner'}));
    r.post('/api/products/<id>/batches/<batchId>/dispose', _authed(_disposeBatch, only: {'owner'}));
    r.get('/api/inventory/expiry', _authed(_expiryOverview, only: {'owner', 'reception'}));
  }

  Map<String, Object?> _warehouseJson(Map<String, Object?> row) => {
        'id': row['id'],
        'name': row['name'],
        'code': row['code'],
        'isDefault': row['is_default'] == 1,
        'active': row['active'] == 1,
      };

  Object? _listWarehouses(Request req, AuthUser u) => {
        'warehouses': db.select('SELECT * FROM warehouses ORDER BY is_default DESC, name')
            .map(_warehouseJson).toList(),
      };

  Future<Object?> _createWarehouse(Request req, AuthUser u) async {
    final body = await _body(req);
    final name = _requiredText(body, 'name', 'اسم المستودع');
    final code = _requiredText(body, 'code', 'رمز المستودع').toUpperCase();
    if (!RegExp(r'^[A-Z0-9_-]{2,20}$').hasMatch(code)) {
      throw ApiError(400, 'رمز المستودع يجب أن يتكون من 2 إلى 20 حرفاً أو رقماً');
    }
    final id = _uuid.v4();
    final now = nowIso();
    db.transaction(() {
      try {
        db.execute(
          'INSERT INTO warehouses(id, name, code, is_default, active, created_at, updated_at) VALUES(?, ?, ?, 0, 1, ?, ?)',
          [id, name, code, now, now],
        );
      } catch (_) {
        throw ApiError(409, 'رمز المستودع مستخدم بالفعل');
      }
      _audit(u.id, 'warehouse.create', 'warehouse', id, '$name ($code)');
    });
    return {'warehouse': _warehouseJson(db.selectOne('SELECT * FROM warehouses WHERE id = ?', [id])!)};
  }

  Object? _inventoryReconciliation(Request req, AuthUser u) {
    final rows = db.select(
      'SELECT p.id, p.name, p.qty_milli, '
      'COALESCE((SELECT SUM(ws.qty_milli) FROM warehouse_stock ws WHERE ws.product_id = p.id), 0) AS warehouse_qty_milli, '
      'COALESCE((SELECT SUM(b.qty_milli) FROM product_batches b WHERE b.product_id = p.id), 0) AS batch_qty_milli, '
      '(SELECT COUNT(*) FROM product_batches b WHERE b.product_id = p.id) AS batch_count, '
      'COALESCE((SELECT SUM(sm.qty_change_milli) FROM stock_moves sm WHERE sm.product_id = p.id), 0) AS ledger_qty_milli '
      'FROM products p WHERE p.track_stock = 1 AND p.serialized = 0 ORDER BY p.name',
    );
    final discrepancies = <Map<String, Object?>>[];
    for (final row in rows) {
      final productQty = row['qty_milli'] as int;
      final warehouseQty = row['warehouse_qty_milli'] as int;
      final batchQty = row['batch_qty_milli'] as int;
      final batchCount = row['batch_count'] as int;
      final ledgerQty = row['ledger_qty_milli'] as int;
      final reasons = <String>[];
      if (productQty != warehouseQty) reasons.add('product_vs_warehouses');
      if (batchCount > 0 && batchQty != warehouseQty) reasons.add('batches_vs_warehouses');
      if (ledgerQty != productQty) reasons.add('ledger_vs_product');
      if (reasons.isNotEmpty) {
        discrepancies.add({
          'productId': row['id'],
          'productName': row['name'],
          'productQtyMilli': productQty,
          'warehouseQtyMilli': warehouseQty,
          'batchQtyMilli': batchQty,
          'ledgerQtyMilli': ledgerQty,
          'reasons': reasons,
        });
      }
    }
    return {
      'checkedProducts': rows.length,
      'discrepancyCount': discrepancies.length,
      'isConsistent': discrepancies.isEmpty,
      'discrepancies': discrepancies,
    };
  }

  Object? _listCounts(Request req, AuthUser u) {
    final rows = db.select(
      'SELECT c.*, w.name AS warehouse_name, COUNT(i.id) AS item_count, '
      'SUM(CASE WHEN i.actual_qty_milli IS NOT NULL THEN 1 ELSE 0 END) AS counted_items '
      'FROM inventory_counts c JOIN warehouses w ON w.id = c.warehouse_id '
      'LEFT JOIN inventory_count_items i ON i.count_id = c.id '
      'GROUP BY c.id ORDER BY c.count_no DESC LIMIT 100',
    );
    return {'counts': rows.map((row) => {
      'id': row['id'],
      'number': row['count_no'],
      'warehouseId': row['warehouse_id'],
      'warehouseName': row['warehouse_name'],
      'status': row['status'],
      'itemCount': row['item_count'],
      'countedItems': row['counted_items'],
      'note': row['note'],
      'createdAt': row['created_at'],
      'approvedAt': row['approved_at'],
    }).toList()};
  }

  Object? _countDetails(Request req, AuthUser u) {
    final id = req.params['id']!;
    final count = db.selectOne(
      'SELECT c.*, w.name AS warehouse_name FROM inventory_counts c '
      'JOIN warehouses w ON w.id = c.warehouse_id WHERE c.id = ?',
      [id],
    );
    if (count == null) throw ApiError(404, 'مستند الجرد غير موجود');
    final items = db.select(
      'SELECT i.*, p.name AS product_name, p.barcode AS product_barcode '
      'FROM inventory_count_items i JOIN products p ON p.id = i.product_id '
      'WHERE i.count_id = ? ORDER BY p.name',
      [id],
    );
    return {
      'count': {
        'id': count['id'], 'number': count['count_no'],
        'warehouseId': count['warehouse_id'], 'warehouseName': count['warehouse_name'],
        'status': count['status'], 'note': count['note'],
        'createdAt': count['created_at'], 'approvedAt': count['approved_at'],
      },
      'items': items.map((item) {
        final batchTracked = item['batch_tracked'] == 1;
        final batches = batchTracked
            ? db.select(
                'SELECT ci.batch_id, ci.expected_qty_milli, ci.actual_qty_milli, '
                'ci.difference_qty_milli, ci.cost_cents, b.batch_number, b.expiry_date, b.status '
                'FROM inventory_count_batch_items ci JOIN product_batches b ON b.id = ci.batch_id '
                'WHERE ci.count_id = ? AND ci.product_id = ? '
                'ORDER BY CASE WHEN b.expiry_date IS NULL THEN 1 ELSE 0 END, b.expiry_date, b.created_at',
                [id, item['product_id']],
              )
            : <Map<String, Object?>>[];
        return {
          'productId': item['product_id'], 'productName': item['product_name'],
          'barcode': item['product_barcode'], 'batchTracked': batchTracked,
          'expectedQtyMilli': item['expected_qty_milli'],
          'actualQtyMilli': item['actual_qty_milli'],
          'differenceQtyMilli': item['difference_qty_milli'],
          'batches': batches.map((batch) => {
            'batchId': batch['batch_id'], 'batchNumber': batch['batch_number'],
            'expiryDate': batch['expiry_date'], 'status': batch['status'],
            'expectedQtyMilli': batch['expected_qty_milli'],
            'actualQtyMilli': batch['actual_qty_milli'],
            'differenceQtyMilli': batch['difference_qty_milli'],
          }).toList(),
        };
      }).toList(),
    };
  }

  Future<Object?> _createCount(Request req, AuthUser u) async {
    final body = await _body(req);
    final warehouseId = body['warehouseId'] as String?;
    if (warehouseId == null || db.selectOne('SELECT id FROM warehouses WHERE id = ? AND active = 1', [warehouseId]) == null) {
      throw ApiError(400, 'المستودع غير موجود أو موقوف');
    }
    final id = _uuid.v4();
    final now = nowIso();
    final number = db.transaction(() {
      final next = db.selectOne('SELECT COALESCE(MAX(count_no), 0) + 1 AS n FROM inventory_counts')!['n'] as int;
      db.execute(
        'INSERT INTO inventory_counts(id, count_no, warehouse_id, status, note, created_by, created_at) VALUES(?, ?, ?, ?, ?, ?, ?)',
        [id, next, warehouseId, 'draft', _optionalText(body, 'note'), u.id, now],
      );
      final products = db.select(
        'SELECT p.id, p.cost_cents, COALESCE(ws.qty_milli, 0) AS qty_milli, ws.updated_at '
        'FROM products p LEFT JOIN warehouse_stock ws ON ws.product_id = p.id AND ws.warehouse_id = ? '
        'WHERE p.active = 1 AND p.track_stock = 1 AND p.serialized = 0 ORDER BY p.name',
        [warehouseId],
      );
      for (final product in products) {
        final productId = product['id'] as String;
        final batchCount = db.selectOne('SELECT COUNT(*) AS n FROM product_batches WHERE product_id = ?', [productId])!['n'] as int;
        final batchTracked = batchCount > 0;
        db.execute(
          'INSERT INTO inventory_count_items(id, count_id, product_id, expected_qty_milli, expected_updated_at, cost_cents, batch_tracked) '
          'VALUES(?, ?, ?, ?, ?, ?, ?)',
          [_uuid.v4(), id, productId, product['qty_milli'], product['updated_at'], product['cost_cents'], batchTracked ? 1 : 0],
        );
        if (!batchTracked) continue;
        final batches = db.select(
          'SELECT id, qty_milli, updated_at, cost_cents FROM product_batches WHERE product_id = ? AND warehouse_id = ? ORDER BY id',
          [productId, warehouseId],
        );
        final batchTotal = batches.fold<int>(0, (sum, batch) => sum + (batch['qty_milli'] as int));
        if (batchTotal != product['qty_milli']) {
          throw ApiError(409, 'رصيد دفعات الصنف لا يطابق رصيد المستودع؛ عالج المصالحة قبل بدء الجرد');
        }
        for (final batch in batches) {
          db.execute(
            'INSERT INTO inventory_count_batch_items(id, count_id, product_id, batch_id, expected_qty_milli, expected_updated_at, cost_cents) '
            'VALUES(?, ?, ?, ?, ?, ?, ?)',
            [_uuid.v4(), id, productId, batch['id'], batch['qty_milli'], batch['updated_at'], batch['cost_cents']],
          );
        }
      }
      _audit(u.id, 'inventory.count.create', 'inventory_count', id, 'جرد رقم $next');
      return next;
    });
    return {'count': {'id': id, 'number': number, 'warehouseId': warehouseId, 'status': 'draft'}};
  }

  Future<Object?> _recordCountItems(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final count = db.selectOne('SELECT * FROM inventory_counts WHERE id = ?', [id]);
    if (count == null) throw ApiError(404, 'مستند الجرد غير موجود');
    if (count['status'] != 'draft') throw ApiError(409, 'لا يمكن تعديل جرد معتمد');
    final body = await _body(req);
    final items = body['items'];
    if (items is! List || items.isEmpty) throw ApiError(400, 'أدخل كميات الجرد الفعلية');
    final seenProducts = <String>{};
    db.transaction(() {
      // Re-check inside the write transaction: approval may have completed after the
      // initial read above. Never allow edits to an already-approved count.
      final currentCount = db.selectOne('SELECT status FROM inventory_counts WHERE id = ?', [id]);
      if (currentCount == null) throw ApiError(404, 'مستند الجرد غير موجود');
      if (currentCount['status'] != 'draft') throw ApiError(409, 'لا يمكن تعديل جرد معتمد');
      for (final raw in items) {
        if (raw is! Map || raw['productId'] is! String) throw ApiError(400, 'بيانات صنف الجرد غير صحيحة');
        final productId = raw['productId'] as String;
        if (!seenProducts.add(productId)) throw ApiError(400, 'لا تكرر الصنف في مستند الجرد');
        final existing = db.selectOne(
          'SELECT id, batch_tracked FROM inventory_count_items WHERE count_id = ? AND product_id = ?',
          [id, productId],
        );
        if (existing == null) throw ApiError(400, 'الصنف غير مدرج في مستند الجرد');
        int actualQtyMilli;
        if (existing['batch_tracked'] == 1) {
          final rawBatches = raw['batches'];
          if (rawBatches is! List) throw ApiError(400, 'أدخل الكمية الفعلية لكل دفعة على حدة');
          final expectedBatches = db.select(
            'SELECT batch_id FROM inventory_count_batch_items WHERE count_id = ? AND product_id = ?',
            [id, productId],
          );
          final expectedIds = expectedBatches.map((row) => row['batch_id'] as String).toSet();
          final seenBatches = <String>{};
          actualQtyMilli = 0;
          for (final batchRaw in rawBatches) {
            if (batchRaw is! Map || batchRaw['batchId'] is! String ||
                batchRaw['actualQtyMilli'] is! int || (batchRaw['actualQtyMilli'] as int) < 0) {
              throw ApiError(400, 'بيانات جرد الدفعة غير صحيحة');
            }
            final batchId = batchRaw['batchId'] as String;
            final batchActual = batchRaw['actualQtyMilli'] as int;
            if (!expectedIds.contains(batchId) || !seenBatches.add(batchId)) {
              throw ApiError(400, 'الدفعة غير مدرجة في مستند الجرد أو مكررة');
            }
            db.execute(
              'UPDATE inventory_count_batch_items SET actual_qty_milli = ?, difference_qty_milli = ? - expected_qty_milli '
              'WHERE count_id = ? AND product_id = ? AND batch_id = ?',
              [batchActual, batchActual, id, productId, batchId],
            );
            actualQtyMilli += batchActual;
          }
          if (seenBatches.length != expectedIds.length) throw ApiError(400, 'يجب إدخال الكمية الفعلية لجميع دفعات الصنف');
          if (raw['actualQtyMilli'] != null && raw['actualQtyMilli'] != actualQtyMilli) {
            throw ApiError(400, 'إجمالي الصنف لا يساوي مجموع كميات دفعاته');
          }
        } else {
          if (raw['actualQtyMilli'] is! int || (raw['actualQtyMilli'] as int) < 0) {
            throw ApiError(400, 'الكمية الفعلية للصنف غير صحيحة');
          }
          actualQtyMilli = raw['actualQtyMilli'] as int;
        }
        db.execute(
          'UPDATE inventory_count_items SET actual_qty_milli = ?, difference_qty_milli = ? - expected_qty_milli '
          'WHERE count_id = ? AND product_id = ?',
          [actualQtyMilli, actualQtyMilli, id, productId],
        );
      }
    });
    return {'countId': id, 'updatedItems': items.length};
  }

  Future<Object?> _approveCount(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final body = await _body(req);
    final key = _validatedIdempotencyKey(body);
    final now = nowIso();
    var replayed = false;
    final response = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('inventory_count_approve:$id', key, body);
        if (replay != null) { replayed = true; return replay; }
      }
      final count = db.selectOne('SELECT * FROM inventory_counts WHERE id = ?', [id]);
      if (count == null) throw ApiError(404, 'مستند الجرد غير موجود');
      if (count['status'] != 'draft') throw ApiError(409, 'مستند الجرد ليس في حالة مسودة');
      final lines = db.select(
        'SELECT i.*, p.name AS product_name, p.qty_milli AS global_qty_milli '
        'FROM inventory_count_items i JOIN products p ON p.id = i.product_id WHERE i.count_id = ?',
        [id],
      );
      if (lines.isEmpty || lines.any((line) => line['actual_qty_milli'] == null)) {
        throw ApiError(409, 'يجب إدخال الكمية الفعلية لجميع أصناف الجرد قبل الاعتماد');
      }
      var positiveValueMilliCents = 0;
      var negativeValueMilliCents = 0;
      for (final line in lines) {
        final productId = line['product_id'] as String;
        final current = db.selectOne(
          'SELECT qty_milli, updated_at FROM warehouse_stock WHERE warehouse_id = ? AND product_id = ?',
          [count['warehouse_id'], productId],
        );
        final currentQty = (current?['qty_milli'] as int?) ?? 0;
        final currentUpdated = current?['updated_at'] as String?;
        if (currentQty != line['expected_qty_milli'] || currentUpdated != line['expected_updated_at']) {
          throw ApiError(409, 'تغير مخزون الصنف ${line['product_name']} بعد بدء الجرد؛ ألغِ الجرد وابدأ جرداً جديداً');
        }
        final actual = line['actual_qty_milli'] as int;
        final globalQty = line['global_qty_milli'] as int;
        final delta = actual - currentQty;
        final newGlobal = globalQty + delta;
        if (newGlobal < 0) throw ApiError(409, 'نتيجة الجرد تجعل رصيد الصنف سالباً');

        if (line['batch_tracked'] == 1) {
          final batchLines = db.select(
            'SELECT * FROM inventory_count_batch_items WHERE count_id = ? AND product_id = ? ORDER BY batch_id',
            [id, productId],
          );
          if (batchLines.any((batchLine) => batchLine['actual_qty_milli'] == null)) {
            throw ApiError(409, 'يجب إدخال الكمية الفعلية لجميع دفعات الصنف قبل الاعتماد');
          }
          final batchActualTotal = batchLines.fold<int>(0, (sum, batchLine) => sum + (batchLine['actual_qty_milli'] as int));
          if (batchActualTotal != actual) throw ApiError(409, 'إجمالي الجرد لا يساوي مجموع الدفعات');

          var runningGlobal = globalQty;
          for (final batchLine in batchLines) {
            final batchId = batchLine['batch_id'] as String;
            final currentBatch = db.selectOne(
              'SELECT qty_milli, updated_at, warehouse_id FROM product_batches WHERE id = ? AND product_id = ?',
              [batchId, productId],
            );
            if (currentBatch == null || currentBatch['warehouse_id'] != count['warehouse_id'] ||
                currentBatch['qty_milli'] != batchLine['expected_qty_milli'] ||
                currentBatch['updated_at'] != batchLine['expected_updated_at']) {
              throw ApiError(409, 'تغيرت إحدى دفعات الصنف بعد بدء الجرد؛ ألغِ الجرد وابدأ جرداً جديداً');
            }
            final batchActual = batchLine['actual_qty_milli'] as int;
            final batchDelta = batchActual - (currentBatch['qty_milli'] as int);
            if (batchDelta == 0) continue;
            db.execute('UPDATE product_batches SET qty_milli = ?, updated_at = ? WHERE id = ?', [batchActual, now, batchId]);
            runningGlobal += batchDelta;
            db.execute(
              'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
              'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
              [productId, batchDelta ~/ 1000, runningGlobal ~/ 1000, batchDelta, runningGlobal,
               count['warehouse_id'], batchId, 'count', 'inventory_count', id,
               'اعتماد جرد الدفعة رقم ${count['count_no']}', u.id, now],
            );
            final valueMilliCents = batchDelta.abs() * (batchLine['cost_cents'] as int);
            if (batchDelta > 0) {
              positiveValueMilliCents += valueMilliCents;
            } else {
              negativeValueMilliCents += valueMilliCents;
            }
          }
          if (runningGlobal != newGlobal) throw ApiError(409, 'تعذر مطابقة إجمالي دفعات الصنف مع رصيد الصنف');
        } else if (delta != 0) {
          db.execute(
            'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, reason, ref_type, ref_id, note, user_id, created_at) '
            'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [productId, delta ~/ 1000, newGlobal ~/ 1000, delta, newGlobal, count['warehouse_id'],
             'count', 'inventory_count', id, 'اعتماد الجرد رقم ${count['count_no']}', u.id, now],
          );
          final valueMilliCents = delta.abs() * (line['cost_cents'] as int);
          if (delta > 0) {
            positiveValueMilliCents += valueMilliCents;
          } else {
            negativeValueMilliCents += valueMilliCents;
          }
        }
        if (delta != 0) {
          db.execute(
            'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?) '
            'ON CONFLICT(warehouse_id, product_id) DO UPDATE SET qty_milli = excluded.qty_milli, updated_at = excluded.updated_at',
            [count['warehouse_id'], productId, actual, now],
          );
          db.execute('UPDATE products SET qty_milli = ?, qty = ?, updated_at = ? WHERE id = ?', [newGlobal, newGlobal ~/ 1000, now, productId]);
        }
      }
      final positiveValue = (positiveValueMilliCents + 500) ~/ 1000;
      final negativeValue = (negativeValueMilliCents + 500) ~/ 1000;
      final journalLines = <Map<String, Object?>>[
        if (positiveValue > 0) {'accountCode': '1300', 'debitCents': positiveValue, 'creditCents': 0, 'description': 'زيادة المخزون حسب الجرد'},
        if (positiveValue > 0) {'accountCode': '4200', 'debitCents': 0, 'creditCents': positiveValue, 'description': 'فروقات جرد موجبة'},
        if (negativeValue > 0) {'accountCode': '6900', 'debitCents': negativeValue, 'creditCents': 0, 'description': 'عجز الجرد'},
        if (negativeValue > 0) {'accountCode': '1300', 'debitCents': 0, 'creditCents': negativeValue, 'description': 'تخفيض المخزون حسب الجرد'},
      ];
      if (journalLines.isNotEmpty) {
        _postJournal(sourceType: 'inventory_count', sourceId: id, description: 'اعتماد جرد رقم ${count['count_no']}', lines: journalLines, userId: u.id);
      }
      db.execute("UPDATE inventory_counts SET status = 'approved', approved_by = ?, approved_at = ? WHERE id = ?", [u.id, now, id]);
      _recordOutbox('inventory.count.approved', id, {
        'warehouseId': count['warehouse_id'],
        'positiveAdjustmentCents': positiveValue,
        'negativeAdjustmentCents': negativeValue,
        'items': [
          for (final line in lines)
            {
              'productId': line['product_id'],
              'expectedQtyMilli': line['expected_qty_milli'],
              'actualQtyMilli': line['actual_qty_milli'],
              if (line['batch_tracked'] == 1)
                'batches': db.select(
                  'SELECT batch_id, expected_qty_milli, actual_qty_milli FROM inventory_count_batch_items WHERE count_id = ? AND product_id = ? ORDER BY batch_id',
                  [id, line['product_id']],
                ).map((batchLine) => {
                  'batchId': batchLine['batch_id'],
                  'expectedQtyMilli': batchLine['expected_qty_milli'],
                  'actualQtyMilli': batchLine['actual_qty_milli'],
                }).toList(),
            },
        ],
      });
      final result = <String, Object?>{'count': {
        'positiveAdjustmentCents': positiveValue,
        'negativeAdjustmentCents': negativeValue,
        'lineCount': lines.length,
      }};
      if (key != null) _rememberIdempotency('inventory_count_approve:$id', key, body, result);
      if (!replayed) _audit(u.id, 'inventory.count.approve', 'inventory_count', id, 'اعتماد الجرد');
      return result;
    });
    if (!replayed) {
      _broadcast('products');
      _broadcast('stock');
    }
    return response;
  }

  Object? _warehouseStock(Request req, AuthUser u) {
    final warehouseId = req.params['id']!;
    if (db.selectOne('SELECT id FROM warehouses WHERE id = ?', [warehouseId]) == null) {
      throw ApiError(404, 'المستودع غير موجود');
    }
    final rows = db.select(
      'SELECT ws.product_id, ws.qty_milli, p.name, p.barcode, p.cost_cents, p.price_cents '
      'FROM warehouse_stock ws JOIN products p ON p.id = ws.product_id '
      'WHERE ws.warehouse_id = ? ORDER BY p.name',
      [warehouseId],
    );
    return {
      'warehouseId': warehouseId,
      'items': rows.map((row) => {
        'productId': row['product_id'],
        'name': row['name'],
        'barcode': row['barcode'],
        'quantityMilli': row['qty_milli'],
        'costValueCents': ((row['qty_milli'] as int) * (row['cost_cents'] as int) + 500) ~/ 1000,
        'priceCents': row['price_cents'],
      }).toList(),
    };
  }

  Object? _listTransfers(Request req, AuthUser u) {
    final rows = db.select(
      'SELECT t.*, f.name AS from_name, d.name AS to_name, COUNT(i.id) AS line_count '
      'FROM inventory_transfers t JOIN warehouses f ON f.id = t.from_warehouse_id '
      'JOIN warehouses d ON d.id = t.to_warehouse_id LEFT JOIN inventory_transfer_items i ON i.transfer_id = t.id '
      'GROUP BY t.id ORDER BY t.transfer_no DESC LIMIT 100',
    );
    return {'transfers': rows.map((row) => {
      'id': row['id'],
      'number': row['transfer_no'],
      'fromWarehouseId': row['from_warehouse_id'],
      'fromWarehouseName': row['from_name'],
      'toWarehouseId': row['to_warehouse_id'],
      'toWarehouseName': row['to_name'],
      'status': row['status'],
      'note': row['note'],
      'lineCount': row['line_count'],
      'createdAt': row['created_at'],
    }).toList()};
  }

  Future<Object?> _createTransfer(Request req, AuthUser u) async {
    final body = await _body(req);
    final fromId = body['fromWarehouseId'] as String?;
    final toId = body['toWarehouseId'] as String?;
    if (fromId == null || toId == null || fromId == toId) throw ApiError(400, 'اختر مستودعين مختلفين للتحويل');
    for (final id in [fromId, toId]) {
      if (db.selectOne('SELECT id FROM warehouses WHERE id = ? AND active = 1', [id]) == null) {
        throw ApiError(400, 'أحد المستودعين غير موجود أو موقوف');
      }
    }
    final rawItems = body['items'];
    if (rawItems is! List || rawItems.isEmpty) throw ApiError(400, 'أضف صنفاً واحداً على الأقل للتحويل');
    final items = <({String productId, int quantityMilli})>[];
    for (final raw in rawItems) {
      if (raw is! Map || raw['productId'] is! String || raw['quantityMilli'] is! int || (raw['quantityMilli'] as int) <= 0) {
        throw ApiError(400, 'بيانات أحد أصناف التحويل غير صحيحة');
      }
      items.add((productId: raw['productId'] as String, quantityMilli: raw['quantityMilli'] as int));
    }
    final key = _validatedIdempotencyKey(body);
    final transferId = _uuid.v4();
    final now = nowIso();
    var replayed = false;
    final response = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('inventory_transfer', key, body);
        if (replay != null) { replayed = true; return replay; }
      }
      final number = (db.selectOne('SELECT COALESCE(MAX(transfer_no), 0) + 1 AS n FROM inventory_transfers')!['n'] as int);
      db.execute(
        'INSERT INTO inventory_transfers(id, transfer_no, from_warehouse_id, to_warehouse_id, status, note, user_id, created_at) '
        "VALUES(?, ?, ?, ?, 'posted', ?, ?, ?)",
        [transferId, number, fromId, toId, _optionalText(body, 'note'), u.id, now],
      );
      for (final item in items) {
        final product = db.selectOne('SELECT id, qty_milli, name, track_stock FROM products WHERE id = ? AND active = 1', [item.productId]);
        if (product == null) throw ApiError(404, 'أحد أصناف التحويل غير موجود');
        if (product['track_stock'] != 1) throw ApiError(409, 'لا يمكن تحويل صنف لا يتتبع المخزون');
        final globalQty = product['qty_milli'] as int;
        final sourceBalanceAtStart = db.selectOne(
          'SELECT qty_milli FROM warehouse_stock WHERE warehouse_id = ? AND product_id = ?',
          [fromId, item.productId],
        );
        if (sourceBalanceAtStart == null || (sourceBalanceAtStart['qty_milli'] as int) < item.quantityMilli) {
          throw ApiError(409, 'رصيد المستودع المصدر لا يكفي للصنف ${product['name']}');
        }
        final batchCount = db.selectOne('SELECT COUNT(*) AS n FROM product_batches WHERE product_id = ?', [item.productId])!['n'] as int;
        var remaining = item.quantityMilli;
        if (batchCount > 0) {
          final today = DateTime.now().toIso8601String().substring(0, 10);
          final batches = db.select(
            "SELECT * FROM product_batches WHERE product_id = ? AND warehouse_id = ? AND status = 'active' AND qty_milli > 0 "
            'AND (expiry_date IS NULL OR expiry_date >= ?) '
            'ORDER BY CASE WHEN expiry_date IS NULL THEN 1 ELSE 0 END, expiry_date, created_at, id',
            [item.productId, fromId, today],
          );
          final available = batches.fold<int>(0, (sum, batch) => sum + (batch['qty_milli'] as int));
          if (available < remaining) throw ApiError(409, 'رصيد الدفعات السارية في المستودع المصدر لا يكفي للصنف ${product['name']}');
          for (final source in batches) {
            if (remaining == 0) break;
            final sourceQty = source['qty_milli'] as int;
            final take = sourceQty < remaining ? sourceQty : remaining;
            final destination = db.selectOne(
              'SELECT * FROM product_batches WHERE product_id = ? AND warehouse_id = ? AND batch_number = ?',
              [item.productId, toId, source['batch_number']],
            );
            String destinationBatchId;
            if (destination == null) {
              destinationBatchId = _uuid.v4();
              db.execute(
                'INSERT INTO product_batches(id, product_id, warehouse_id, batch_number, manufacture_date, expiry_date, received_qty_milli, qty_milli, cost_cents, status, source_type, source_id, created_by, created_at, updated_at) '
                "VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, 'active', 'transfer', ?, ?, ?, ?)",
                [destinationBatchId, item.productId, toId, source['batch_number'], source['manufacture_date'], source['expiry_date'], take, take, source['cost_cents'], transferId, u.id, now, now],
              );
            } else {
              final canReopenClosed = destination['status'] == 'closed' && destination['qty_milli'] == 0;
              if ((destination['status'] != 'active' && !canReopenClosed) ||
                  destination['manufacture_date'] != source['manufacture_date'] ||
                  destination['expiry_date'] != source['expiry_date'] ||
                  destination['cost_cents'] != source['cost_cents']) {
                throw ApiError(409, 'دفعة الوجهة موقوفة أو بياناتها لا تطابق بيانات دفعة المصدر');
              }
              destinationBatchId = destination['id'] as String;
              db.execute(
                "UPDATE product_batches SET qty_milli = qty_milli + ?, received_qty_milli = received_qty_milli + ?, status = 'active', updated_at = ? WHERE id = ?",
                [take, take, now, destinationBatchId],
              );
            }
            final sourceRemaining = sourceQty - take;
            db.execute(
              'UPDATE product_batches SET qty_milli = ?, status = ?, updated_at = ? WHERE id = ?',
              [sourceRemaining, sourceRemaining == 0 ? 'closed' : 'active', now, source['id']],
            );
            db.execute(
              'INSERT INTO inventory_transfer_items(id, transfer_id, product_id, source_batch_id, destination_batch_id, quantity_milli) VALUES(?, ?, ?, ?, ?, ?)',
              [_uuid.v4(), transferId, item.productId, source['id'], destinationBatchId, take],
            );
            // Keep the stock ledger traceable at lot level on both sides of a transfer.
            // The product-wide quantity does not change, so both rows retain globalQty.
            db.execute(
              'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
              'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
              [item.productId, -(take ~/ 1000), globalQty ~/ 1000, -take, globalQty, fromId,
               source['id'], 'transfer_out', 'transfer', transferId, _optionalText(body, 'note'), u.id, now],
            );
            db.execute(
              'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
              'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
              [item.productId, take ~/ 1000, globalQty ~/ 1000, take, globalQty, toId,
               destinationBatchId, 'transfer_in', 'transfer', transferId, _optionalText(body, 'note'), u.id, now],
            );
            remaining -= take;
          }
        } else {
          final sourceBalance = db.selectOne(
            'SELECT qty_milli FROM warehouse_stock WHERE warehouse_id = ? AND product_id = ?',
            [fromId, item.productId],
          );
          if (sourceBalance == null || (sourceBalance['qty_milli'] as int) < remaining) {
            throw ApiError(409, 'رصيد المستودع المصدر لا يكفي للصنف ${product['name']}');
          }
          db.execute(
            'UPDATE warehouse_stock SET qty_milli = qty_milli - ?, updated_at = ? WHERE warehouse_id = ? AND product_id = ?',
            [remaining, now, fromId, item.productId],
          );
          db.execute(
            'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?) '
            'ON CONFLICT(warehouse_id, product_id) DO UPDATE SET qty_milli = warehouse_stock.qty_milli + excluded.qty_milli, updated_at = excluded.updated_at',
            [toId, item.productId, remaining, now],
          );
          db.execute(
            'INSERT INTO inventory_transfer_items(id, transfer_id, product_id, quantity_milli) VALUES(?, ?, ?, ?)',
            [_uuid.v4(), transferId, item.productId, remaining],
          );
        }
        if (batchCount > 0) {
          db.execute(
            'UPDATE warehouse_stock SET qty_milli = qty_milli - ?, updated_at = ? WHERE warehouse_id = ? AND product_id = ?',
            [item.quantityMilli, now, fromId, item.productId],
          );
          db.execute(
            'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?) '
            'ON CONFLICT(warehouse_id, product_id) DO UPDATE SET qty_milli = warehouse_stock.qty_milli + excluded.qty_milli, updated_at = excluded.updated_at',
            [toId, item.productId, item.quantityMilli, now],
          );
        }
        if (batchCount == 0) {
          db.execute(
            'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, reason, ref_type, ref_id, note, user_id, created_at) '
            'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [item.productId, -(item.quantityMilli ~/ 1000), globalQty ~/ 1000, -item.quantityMilli, globalQty, fromId, 'transfer_out', 'transfer', transferId, _optionalText(body, 'note'), u.id, now],
          );
          db.execute(
            'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, reason, ref_type, ref_id, note, user_id, created_at) '
            'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [item.productId, item.quantityMilli ~/ 1000, globalQty ~/ 1000, item.quantityMilli, globalQty, toId, 'transfer_in', 'transfer', transferId, _optionalText(body, 'note'), u.id, now],
          );
        }
      }
      _recordOutbox('inventory.transfer.created', transferId, {
        'fromWarehouseId': fromId,
        'toWarehouseId': toId,
        'items': [for (final item in items) {'productId': item.productId, 'quantityMilli': item.quantityMilli}],
      });
      final result = <String, Object?>{'transfer': {'id': transferId, 'number': number, 'fromWarehouseId': fromId, 'toWarehouseId': toId, 'status': 'posted'}};
      if (key != null) _rememberIdempotency('inventory_transfer', key, body, result);
      if (!replayed) _audit(u.id, 'inventory.transfer', 'inventory_transfer', transferId, 'تحويل مخزون');
      return result;
    });
    if (!replayed) {
      _broadcast('stock');
      _broadcast('products');
    }
    return response;
  }

  Map<String, Object?> _productUnitJson(Map<String, Object?> row) => {
        'id': row['id'],
        'productId': row['product_id'],
        'name': row['name'],
        'dimension': row['dimension'],
        'factorMilli': row['factor_milli'],
        'barcode': row['barcode'],
        'priceCents': row['price_cents'],
        'isBase': row['is_base'] == 1,
        'active': row['active'] == 1,
      };

  Object? _listProductUnits(Request req, AuthUser u) {
    final productId = req.params['id']!;
    if (db.selectOne('SELECT id FROM products WHERE id = ?', [productId]) == null) {
      throw ApiError(404, 'الصنف غير موجود');
    }
    return {
      'units': db.select(
        'SELECT * FROM product_units WHERE product_id = ? ORDER BY is_base DESC, factor_milli, name',
        [productId],
      ).map(_productUnitJson).toList(),
    };
  }

  Future<Object?> _createProductUnit(Request req, AuthUser u) async {
    final productId = req.params['id']!;
    if (db.selectOne('SELECT id FROM products WHERE id = ?', [productId]) == null) {
      throw ApiError(404, 'الصنف غير موجود');
    }
    final body = await _body(req);
    final name = _requiredText(body, 'name', 'اسم الوحدة');
    final dimension = body['dimension'];
    if (!const {'count', 'mass', 'volume', 'length'}.contains(dimension)) {
      throw ApiError(400, 'نوع الوحدة غير صحيح');
    }
    final existingBase = db.selectOne('SELECT * FROM product_units WHERE product_id = ? AND is_base = 1', [productId]);
    final isBase = body['isBase'] == true || existingBase == null;
    if (isBase && existingBase != null) throw ApiError(409, 'للصنف وحدة أساس واحدة فقط');
    if (!isBase && existingBase['dimension'] != dimension) {
      throw ApiError(400, 'لا يمكن تحويل وحدات بأبعاد مختلفة؛ الكتلة لا تتحول إلى حجم دون كثافة معرفة');
    }
    final factorMilli = isBase ? 1000 : body['factorMilli'];
    if (factorMilli is! int || factorMilli <= 0 || factorMilli > 1000000000000) {
      throw ApiError(400, 'معامل التحويل يجب أن يكون عدداً صحيحاً موجباً ضمن الحد المسموح');
    }
    final barcode = _optionalText(body, 'barcode');
    final price = body['priceCents'] == null ? null : _cents(body['priceCents'], 'سعر الوحدة');
    final id = _uuid.v4();
    final now = nowIso();
    try {
      db.transaction(() {
        if (barcode != null) {
          final productBarcode = db.selectOne('SELECT id FROM products WHERE barcode = ? LIMIT 1', [barcode]);
          final unitBarcode = db.selectOne('SELECT id FROM product_units WHERE barcode = ? LIMIT 1', [barcode]);
          if (productBarcode != null || unitBarcode != null) {
            throw ApiError(409, 'الباركود مستخدم بالفعل لصنف أو وحدة تعبئة أخرى');
          }
        }
        db.execute(
          'INSERT INTO product_units(id, product_id, name, dimension, factor_milli, barcode, price_cents, is_base, active, created_at, updated_at) '
          'VALUES(?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?)',
          [id, productId, name, dimension, factorMilli, barcode, price, isBase ? 1 : 0, now, now],
        );
        _audit(u.id, 'product.unit.create', 'product', productId, '$name × $factorMilli/1000');
      });
    } catch (error) {
      if (error is ApiError) rethrow;
      throw ApiError(409, 'اسم الوحدة أو باركودها مستخدم بالفعل، أو يوجد تعارض مع وحدة الأساس');
    }
    return {'unit': _productUnitJson(db.selectOne('SELECT * FROM product_units WHERE id = ?', [id])!)};
  }

  Future<Object?> _updateProductUnit(Request req, AuthUser u) async {
    final productId = req.params['id']!;
    final unitId = req.params['unitId']!;
    final row = db.selectOne('SELECT * FROM product_units WHERE id = ? AND product_id = ?', [unitId, productId]);
    if (row == null) throw ApiError(404, 'وحدة التعبئة غير موجودة');
    if (row['is_base'] == 1) throw ApiError(400, 'لا يمكن تعطيل أو تغيير وحدة الأساس');
    final body = await _body(req);
    final sets = <String, Object?>{};
    if (body.containsKey('name')) sets['name'] = _requiredText(body, 'name', 'اسم الوحدة');
    if (body.containsKey('barcode')) sets['barcode'] = _optionalText(body, 'barcode');
    if (body.containsKey('priceCents')) sets['price_cents'] = body['priceCents'] == null ? null : _cents(body['priceCents'], 'سعر الوحدة');
    if (body.containsKey('active')) sets['active'] = body['active'] == false ? 0 : 1;
    if (body.containsKey('factorMilli')) {
      final factor = body['factorMilli'];
      if (factor is! int || factor <= 0 || factor > 1000000000000) {
        throw ApiError(400, 'معامل التحويل غير صحيح');
      }
      sets['factor_milli'] = factor;
    }
    if (sets.isNotEmpty) {
      sets['updated_at'] = nowIso();
      try {
        db.transaction(() {
          if (sets.containsKey('barcode') && sets['barcode'] != null) {
            final barcode = sets['barcode'] as String;
            final productBarcode = db.selectOne(
              'SELECT id FROM products WHERE barcode = ? LIMIT 1',
              [barcode],
            );
            final otherUnitBarcode = db.selectOne(
              'SELECT id FROM product_units WHERE barcode = ? AND id <> ? LIMIT 1',
              [barcode, unitId],
            );
            if (productBarcode != null || otherUnitBarcode != null) {
              throw ApiError(409, 'الباركود مستخدم بالفعل لصنف أو وحدة تعبئة أخرى');
            }
          }
          if (sets.containsKey('factor_milli')) {
            final current = db.selectOne(
              'SELECT factor_milli FROM product_units WHERE id = ? AND product_id = ?',
              [unitId, productId],
            );
            if (current == null) throw ApiError(404, 'وحدة التعبئة غير موجودة');
            final used = db.selectOne(
              'SELECT 1 AS used FROM sale_items WHERE product_unit_id = ? '
              'UNION ALL SELECT 1 FROM purchase_items WHERE product_unit_id = ? LIMIT 1',
              [unitId, unitId],
            );
            if (used != null && sets['factor_milli'] != current['factor_milli']) {
              throw ApiError(409, 'لا يمكن تغيير معامل وحدة مستخدمة في فواتير سابقة؛ أنشئ وحدة جديدة');
            }
          }
          db.execute('UPDATE product_units SET ${sets.keys.map((k) => '$k = ?').join(', ')} WHERE id = ?', [...sets.values, unitId]);
          _audit(u.id, 'product.unit.update', 'product', productId, 'تعديل وحدة ${row['name']}');
        });
      } catch (error) {
        if (error is ApiError) rethrow;
        throw ApiError(409, 'اسم الوحدة أو باركودها مستخدم بالفعل');
      }
    }
    if (sets.isEmpty) _audit(u.id, 'product.unit.update', 'product', productId, 'تعديل وحدة ${row['name']}');
    return {'unit': _productUnitJson(db.selectOne('SELECT * FROM product_units WHERE id = ?', [unitId])!)};
  }

  Map<String, Object?> _batchJson(Map<String, Object?> row) => {
        'id': row['id'],
        'productId': row['product_id'],
        'warehouseId': row['warehouse_id'],
        'batchNumber': row['batch_number'],
        'manufactureDate': row['manufacture_date'],
        'expiryDate': row['expiry_date'],
        'receivedQtyMilli': row['received_qty_milli'],
        'qtyMilli': row['qty_milli'],
        'costCents': row['cost_cents'],
        'status': row['status'],
        'sourceType': row['source_type'],
        'sourceId': row['source_id'],
      };

  Object? _listProductBatches(Request req, AuthUser u) {
    final productId = req.params['id']!;
    if (db.selectOne('SELECT id FROM products WHERE id = ?', [productId]) == null) {
      throw ApiError(404, 'الصنف غير موجود');
    }
    final rows = db.select(
      'SELECT * FROM product_batches WHERE product_id = ? ORDER BY '
      'CASE WHEN expiry_date IS NULL THEN 1 ELSE 0 END, expiry_date, created_at',
      [productId],
    );
    return {'batches': rows.map(_batchJson).toList()};
  }

  Future<Object?> _receiveProductBatch(Request req, AuthUser u) async {
    final productId = req.params['id']!;
    final body = await _body(req);
    final key = _validatedIdempotencyKey(body);
    final idempotencyBody = <String, dynamic>{...body, '_productId': productId};
    if (key != null) {
      final replay = _idempotencyReplay('batch_receive', key, idempotencyBody);
      if (replay != null) return replay;
    }
    final product = db.selectOne('SELECT * FROM products WHERE id = ?', [productId]);
    if (product == null) throw ApiError(404, 'الصنف غير موجود');
    if (product['serialized'] == 1) throw ApiError(400, 'الأجهزة ذات IMEI لا تستقبل كدفعات');
    if (product['track_stock'] != 1) {
      throw ApiError(409, 'لا يمكن استلام دفعات لصنف لا يتتبع المخزون');
    }
    final batchNumber = _requiredText(body, 'batchNumber', 'رقم التشغيلة');
    final qtyMilli = body['quantityMilli'];
    if (qtyMilli is! int || qtyMilli <= 0 || qtyMilli > 1000000000000) {
      throw ApiError(400, 'كمية الدفعة يجب أن تكون عدداً صحيحاً موجباً بوحدة الألف');
    }
    final cost = _cents(body['costCents'], 'تكلفة وحدة الأساس');
    final warehouseId = body['warehouseId'] as String? ?? 'default-warehouse';
    if (db.selectOne('SELECT id FROM warehouses WHERE id = ? AND active = 1', [warehouseId]) == null) {
      throw ApiError(400, 'المستودع غير موجود أو موقوف');
    }
    String? validDate(Object? raw, String label) {
      if (raw == null || raw == '') return null;
      if (raw is! String) throw ApiError(400, '$label غير صحيح');
      final parsed = DateTime.tryParse(raw);
      if (raw.length != 10 || raw[4] != '-' || raw[7] != '-' || parsed == null || parsed.toIso8601String().substring(0, 10) != raw) {
        throw ApiError(400, '$label يجب أن يكون بصيغة YYYY-MM-DD');
      }
      return raw;
    }
    final manufacture = validDate(body['manufactureDate'], 'تاريخ الإنتاج');
    final expiry = validDate(body['expiryDate'], 'تاريخ الانتهاء');
    if (manufacture != null && expiry != null && expiry.compareTo(manufacture) < 0) {
      throw ApiError(400, 'تاريخ الانتهاء يسبق تاريخ الإنتاج');
    }
    final id = _uuid.v4();
    final now = nowIso();
    var replayed = false;
    late Map<String, Object?> response;
    try {
      response = db.transaction(() {
        if (key != null) {
          final replay = _idempotencyReplay('batch_receive', key, idempotencyBody);
          if (replay != null) { replayed = true; return replay; }
        }
        final currentProduct = db.selectOne(
          'SELECT active, serialized, track_stock FROM products WHERE id = ?',
          [productId],
        );
        if (currentProduct == null || currentProduct['active'] != 1) {
          throw ApiError(409, 'الصنف لم يعد متاحاً لاستلام دفعات');
        }
        if (currentProduct['serialized'] == 1 || currentProduct['track_stock'] != 1) {
          throw ApiError(409, 'تغير إعداد الصنف؛ لا يمكن استلام دفعة له');
        }
        db.execute(
          'INSERT INTO product_batches(id, product_id, warehouse_id, batch_number, manufacture_date, expiry_date, received_qty_milli, qty_milli, cost_cents, status, source_type, created_by, created_at, updated_at) '
          "VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, 'active', 'manual_receipt', ?, ?, ?)",
          [id, productId, warehouseId, batchNumber, manufacture, expiry, qtyMilli, qtyMilli, cost, u.id, now, now],
        );
        final current = db.selectOne('SELECT qty_milli, cost_cents FROM products WHERE id = ?', [productId]);
        if (current == null) throw ApiError(404, 'الصنف لم يعد موجوداً');
        final currentMilli = current['qty_milli'] as int;
        final newMilli = currentMilli + qtyMilli;
        final oldCost = current['cost_cents'] as int;
        final weightedCost = newMilli <= 0 ? cost : ((currentMilli * oldCost + qtyMilli * cost + newMilli ~/ 2) ~/ newMilli);
        db.execute('UPDATE products SET qty_milli = ?, qty = ?, cost_cents = ?, updated_at = ? WHERE id = ?',
            [newMilli, newMilli ~/ 1000, weightedCost, now, productId]);
        db.execute(
          'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?) '
          'ON CONFLICT(warehouse_id, product_id) DO UPDATE SET qty_milli = qty_milli + excluded.qty_milli, updated_at = excluded.updated_at',
          [warehouseId, productId, qtyMilli, now],
        );
        db.execute(
          'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
          'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [productId, qtyMilli ~/ 1000, newMilli ~/ 1000, qtyMilli, newMilli, warehouseId, id, 'purchase', 'batch', id, 'استلام تشغيلة $batchNumber', u.id, now],
        );
        final receiptValue = (qtyMilli * cost + 500) ~/ 1000;
        if (receiptValue > 0) {
          _postJournal(
            sourceType: 'batch_receipt',
            sourceId: id,
            description: 'استلام دفعة $batchNumber',
            lines: [
              {'accountCode': '1300', 'debitCents': receiptValue, 'creditCents': 0, 'description': 'إضافة دفعة إلى المخزون'},
              {'accountCode': '4200', 'debitCents': 0, 'creditCents': receiptValue, 'description': 'تسوية مخزون واردة'},
            ],
            userId: u.id,
          );
        }
        _recordOutbox('inventory.batch.received', id, {
          'productId': productId, 'warehouseId': warehouseId, 'batchNumber': batchNumber,
          'quantityMilli': qtyMilli, 'costCents': cost, 'expiryDate': expiry,
        });
        final result = <String, Object?>{'batch': _batchJson(db.selectOne('SELECT * FROM product_batches WHERE id = ?', [id])!)};
        if (key != null) _rememberIdempotency('batch_receive', key, idempotencyBody, result);
        if (!replayed) _audit(u.id, 'product.batch.receive', 'product', productId, '$batchNumber: $qtyMilli');
        return result;
      });
    } on ApiError {
      rethrow;
    } catch (_) {
      throw ApiError(409, 'رقم التشغيلة موجود مسبقاً لهذا الصنف في المستودع');
    }
    if (!replayed) {
      _broadcast('products');
      _broadcast('stock');
    }
    return response;
  }

  Future<Object?> _changeBatchStatus(Request req, AuthUser u) async {
    final productId = req.params['id']!;
    final batchId = req.params['batchId']!;
    final body = await _body(req);
    final status = body['status'];
    if (!const {'active', 'quarantined', 'damaged', 'expired', 'closed'}.contains(status)) {
      throw ApiError(400, 'حالة الدفعة غير صحيحة');
    }
    late Map<String, Object?> updatedBatch;
    db.transaction(() {
      final row = db.selectOne(
        'SELECT * FROM product_batches WHERE id = ? AND product_id = ?',
        [batchId, productId],
      );
      if (row == null) throw ApiError(404, 'الدفعة غير موجودة');
      if (const {'damaged', 'expired', 'closed'}.contains(status) &&
          (row['qty_milli'] as int) > 0) {
        throw ApiError(409, 'لا يمكن إيقاف دفعة تحتوي على رصيد؛ سجّل تسوية أو إتلافاً موثقاً أولاً');
      }
      db.execute(
        'UPDATE product_batches SET status = ?, updated_at = ? WHERE id = ?',
        [status, nowIso(), batchId],
      );
      updatedBatch = db.selectOne('SELECT * FROM product_batches WHERE id = ?', [batchId])!;
      _audit(u.id, 'product.batch.status', 'product', productId, '$batchId => $status');
    });
    _broadcast('stock');
    return {'batch': _batchJson(updatedBatch)};
  }

  Future<Object?> _disposeBatch(Request req, AuthUser u) async {
    final productId = req.params['id']!;
    final batchId = req.params['batchId']!;
    final body = await _body(req);
    final key = _validatedIdempotencyKey(body);
    final idempotencyBody = <String, dynamic>{...body, '_productId': productId, '_batchId': batchId};
    if (key != null) {
      final replay = _idempotencyReplay('batch_dispose', key, idempotencyBody);
      if (replay != null) return replay;
    }
    final quantityMilli = body['quantityMilli'];
    if (quantityMilli is! int || quantityMilli <= 0) throw ApiError(400, 'كمية الإتلاف غير صحيحة');
    final reason = body['reason'];
    if (!const {'damage', 'loss', 'expiry'}.contains(reason)) throw ApiError(400, 'سبب التسوية غير صحيح');
    final note = _optionalText(body, 'note');
    final now = nowIso();
    final journalSourceId = _uuid.v4();
    var replayed = false;
    final response = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('batch_dispose', key, idempotencyBody);
        if (replay != null) { replayed = true; return replay; }
      }
      final batch = db.selectOne(
        'SELECT * FROM product_batches WHERE id = ? AND product_id = ?',
        [batchId, productId],
      );
      if (batch == null) throw ApiError(404, 'الدفعة غير موجودة');
      if (batch['status'] == 'damaged' || batch['status'] == 'expired' || batch['status'] == 'closed') {
        throw ApiError(409, 'الدفعة موقوفة ولا تقبل تسوية إضافية');
      }
      final available = batch['qty_milli'] as int;
      if (quantityMilli > available) throw ApiError(409, 'كمية التسوية تتجاوز رصيد الدفعة');
      final product = db.selectOne('SELECT qty_milli, track_stock FROM products WHERE id = ?', [productId])!;
      if (product['track_stock'] != 1) throw ApiError(409, 'لا يمكن تسوية دفعة لصنف لا يتتبع المخزون');
      final productQty = product['qty_milli'] as int;
      if (quantityMilli > productQty) throw ApiError(409, 'رصيد المنتج أقل من رصيد الدفعة؛ أوقف التسوية وراجع المخزون');
      final warehouseId = batch['warehouse_id'] as String;
      final warehouse = db.selectOne(
        'SELECT qty_milli FROM warehouse_stock WHERE warehouse_id = ? AND product_id = ?',
        [warehouseId, productId],
      );
      if (warehouse == null || (warehouse['qty_milli'] as int) < quantityMilli) {
        throw ApiError(409, 'رصيد المستودع لا يطابق رصيد الدفعة');
      }
      final remainingBatch = available - quantityMilli;
      final remainingProduct = productQty - quantityMilli;
      db.execute(
        'UPDATE product_batches SET qty_milli = ?, status = ?, updated_at = ? WHERE id = ?',
        [remainingBatch, remainingBatch == 0 && reason == 'expiry' ? 'expired' : (remainingBatch == 0 && reason == 'damage' ? 'damaged' : batch['status']), now, batchId],
      );
      db.execute(
        'UPDATE products SET qty_milli = ?, qty = ?, updated_at = ? WHERE id = ?',
        [remainingProduct, remainingProduct ~/ 1000, now, productId],
      );
      db.execute(
        'UPDATE warehouse_stock SET qty_milli = qty_milli - ?, updated_at = ? WHERE warehouse_id = ? AND product_id = ?',
        [quantityMilli, now, warehouseId, productId],
      );
      db.execute(
        'INSERT INTO stock_moves(product_id, qty_change, qty_after, qty_change_milli, qty_after_milli, warehouse_id, batch_id, reason, ref_type, ref_id, note, user_id, created_at) '
        'VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [productId, -(quantityMilli ~/ 1000), remainingProduct ~/ 1000, -quantityMilli, remainingProduct, warehouseId, batchId, reason, 'batch_disposal', journalSourceId, note, u.id, now],
      );
      final disposedCost = (quantityMilli * (batch['cost_cents'] as int) + 500) ~/ 1000;
      if (disposedCost > 0) {
        _postJournal(
          sourceType: 'inventory_disposal',
          sourceId: journalSourceId,
          description: 'تسوية مخزون دفعة $batchId',
          lines: [
            {'accountCode': '6900', 'debitCents': disposedCost, 'creditCents': 0, 'description': 'تالف/فاقد مخزون'},
            {'accountCode': '1300', 'debitCents': 0, 'creditCents': disposedCost, 'description': 'استبعاد من المخزون'},
          ],
          userId: u.id,
        );
      }
      _recordOutbox('inventory.batch.disposed', journalSourceId, {
        'productId': productId, 'batchId': batchId, 'quantityMilli': quantityMilli,
        'reason': reason, 'costCents': disposedCost, 'note': note,
      });
      final result = <String, Object?>{
        'disposedCostCents': disposedCost,
        'batch': _batchJson(db.selectOne('SELECT * FROM product_batches WHERE id = ?', [batchId])!),
      };
      if (key != null) _rememberIdempotency('batch_dispose', key, idempotencyBody, result);
      if (!replayed) _audit(u.id, 'product.batch.dispose', 'product', productId, '$batchId • $reason • $quantityMilli');
      return result;
    });
    if (!replayed) {
      _broadcast('products');
      _broadcast('stock');
    }
    return response;
  }

  Object? _expiryOverview(Request req, AuthUser u) {
    final days = ((int.tryParse(req.url.queryParameters['days'] ?? '30') ?? 30).clamp(1, 365)).toInt();
    final cutoff = DateTime.now().add(Duration(days: days)).toIso8601String().substring(0, 10);
    final rows = db.select(
      'SELECT b.*, p.name AS product_name FROM product_batches b JOIN products p ON p.id = b.product_id '
      "WHERE b.status = 'active' AND b.qty_milli > 0 AND b.expiry_date IS NOT NULL AND b.expiry_date <= ? "
      'ORDER BY b.expiry_date, p.name',
      [cutoff],
    );
    return {
      'days': days,
      'batches': rows.map((row) => {..._batchJson(row), 'productName': row['product_name']}).toList(),
    };
  }

  /// Allocate the sold base quantity using FEFO. An empty batch list means
  /// this is a legacy, non-batch-tracked product.
  List<Map<String, Object?>> _consumeProductBatches(String productId, int baseQtyMilli) {
    final count = db.selectOne('SELECT COUNT(*) AS n FROM product_batches WHERE product_id = ?', [productId])!['n'] as int;
    if (count == 0) return const [];
    final product = db.selectOne('SELECT track_stock FROM products WHERE id = ?', [productId]);
    if (product == null || product['track_stock'] != 1) {
      throw ApiError(409, 'الصنف المرتبط بدفعات لا يتتبع المخزون؛ أوقف البيع وراجع إعداد الصنف');
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    // POS has no warehouse selector yet, so sales are fulfilled only from
    // the main warehouse, matching the legacy non-batch stock movement path.
    final batches = db.select(
      "SELECT * FROM product_batches WHERE product_id = ? AND warehouse_id = 'default-warehouse' AND status = 'active' AND qty_milli > 0 "
      'AND (expiry_date IS NULL OR expiry_date >= ?) '
      'ORDER BY CASE WHEN expiry_date IS NULL THEN 1 ELSE 0 END, expiry_date, created_at, id',
      [productId, today],
    );
    final available = batches.fold<int>(0, (sum, batch) => sum + (batch['qty_milli'] as int));
    if (available < baseQtyMilli) {
      throw ApiError(409, 'الكمية المتاحة في الدفعات السارية لا تكفي للبيع؛ راجع الصلاحية ورصيد التشغيلات');
    }
    var remaining = baseQtyMilli;
    final allocations = <Map<String, Object?>>[];
    final now = nowIso();
    for (final batch in batches) {
      if (remaining == 0) break;
      final current = batch['qty_milli'] as int;
      final take = current < remaining ? current : remaining;
      db.execute(
        'UPDATE product_batches SET qty_milli = qty_milli - ?, updated_at = ? WHERE id = ? AND qty_milli >= ?',
        [take, now, batch['id'], take],
      );
      final warehouseBalance = db.selectOne(
        'SELECT qty_milli FROM warehouse_stock WHERE warehouse_id = ? AND product_id = ?',
        [batch['warehouse_id'], productId],
      );
      if (warehouseBalance == null || (warehouseBalance['qty_milli'] as int) < take) {
        throw ApiError(409, 'رصيد المستودع لا يطابق رصيد الدفعة؛ أوقف البيع وراجع التسوية');
      }
      db.execute(
        'UPDATE warehouse_stock SET qty_milli = qty_milli - ?, updated_at = ? WHERE warehouse_id = ? AND product_id = ?',
        [take, now, batch['warehouse_id'], productId],
      );
      allocations.add({'batchId': batch['id'], 'warehouseId': batch['warehouse_id'], 'quantityMilli': take});
      remaining -= take;
    }
    if (remaining != 0) throw ApiError(409, 'تغير رصيد الدفعات أثناء البيع؛ أعد المحاولة');
    return allocations;
  }

  /// Restore returned quantities to their original batches, never to a newer
  /// lot. Returns are quarantined if the source batch is no longer active.
  String _restoreProductBatches(Map<String, Object?> saleItem, int returnBaseQtyMilli) {
    final raw = saleItem['batch_allocations'] as String? ?? '[]';
    final original = (jsonDecode(raw) as List).whereType<Map>().toList();
    if (original.isEmpty) return saleItem['returned_batch_allocations'] as String? ?? '[]';
    final returnedRaw = saleItem['returned_batch_allocations'] as String? ?? '[]';
    final returnedRows = (jsonDecode(returnedRaw) as List).whereType<Map>().toList();
    final returnedByBatch = <String, int>{
      for (final row in returnedRows) row['batchId'] as String: row['quantityMilli'] as int,
    };
    var remaining = returnBaseQtyMilli;
    final updated = <Map<String, Object?>>[
      for (final row in returnedRows)
        {'batchId': row['batchId'], 'warehouseId': row['warehouseId'], 'quantityMilli': row['quantityMilli']},
    ];
    final now = nowIso();
    for (final allocation in original) {
      if (remaining == 0) break;
      final batchId = allocation['batchId'] as String;
      final soldFromBatch = allocation['quantityMilli'] as int;
      final alreadyReturned = returnedByBatch[batchId] ?? 0;
      final canReturn = soldFromBatch - alreadyReturned;
      if (canReturn <= 0) continue;
      final take = canReturn < remaining ? canReturn : remaining;
      final batch = db.selectOne('SELECT status, warehouse_id FROM product_batches WHERE id = ?', [batchId]);
      if (batch == null) throw ApiError(409, 'دفعة البيع الأصلية غير موجودة؛ لا يمكن إتمام المرتجع بأمان');
      // Returned goods from a non-active lot must never become saleable automatically.
      // Quarantine also makes the returned quantity available for explicit inspection/disposal.
      final restoredStatus = batch['status'] == 'active' ? 'active' : 'quarantined';
      db.execute(
        'UPDATE product_batches SET qty_milli = qty_milli + ?, status = ?, updated_at = ? WHERE id = ?',
        [take, restoredStatus, now, batchId],
      );
      db.execute(
        'INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at) VALUES(?, ?, ?, ?) '
        'ON CONFLICT(warehouse_id, product_id) DO UPDATE SET qty_milli = qty_milli + excluded.qty_milli, updated_at = excluded.updated_at',
        [batch['warehouse_id'], saleItem['product_id'], take, now],
      );
      final index = updated.indexWhere((row) => row['batchId'] == batchId);
      if (index >= 0) {
        updated[index] = {'batchId': batchId, 'warehouseId': batch['warehouse_id'], 'quantityMilli': (updated[index]['quantityMilli'] as int) + take};
      } else {
        updated.add({'batchId': batchId, 'warehouseId': batch['warehouse_id'], 'quantityMilli': take});
      }
      returnedByBatch[batchId] = alreadyReturned + take;
      remaining -= take;
    }
    if (remaining != 0) throw ApiError(409, 'كمية المرتجع تتجاوز الكمية المسجلة على دفعات الفاتورة');
    return jsonEncode(updated);
  }

}
