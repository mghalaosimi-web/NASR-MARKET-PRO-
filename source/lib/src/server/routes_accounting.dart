part of 'api_server.dart';

extension _AccountingRoutes on AbdulmalikErpServer {
  Object? _canonicalJsonValue(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return <String, Object?>{
        for (final key in keys) key: _canonicalJsonValue(value[key]),
      };
    }
    if (value is List) return value.map(_canonicalJsonValue).toList();
    return value;
  }

  String _idempotencyRequestJson(Map<String, dynamic> body) =>
      jsonEncode(_canonicalJsonValue(body));

  String? _validatedIdempotencyKey(Map<String, dynamic> body) {
    final raw = body['idempotencyKey'];
    if (raw == null) return null;
    if (raw is! String) throw ApiError(400, 'مفتاح منع التكرار غير صحيح');
    final key = raw.trim();
    if (key.length < 8 || key.length > 128) {
      throw ApiError(400, 'مفتاح منع التكرار يجب أن يكون بين 8 و128 حرفاً');
    }
    return key;
  }

  Map<String, Object?>? _idempotencyReplay(
    String scope,
    String key,
    Map<String, dynamic> body,
  ) {
    final existing = db.selectOne(
      'SELECT request_json, response_json FROM idempotency_requests WHERE scope = ? AND request_key = ?',
      [scope, key],
    );
    if (existing == null) return null;
    if (existing['request_json'] != _idempotencyRequestJson(body)) {
      throw ApiError(409, 'مفتاح منع التكرار مستخدم سابقاً لطلب مختلف');
    }
    final decoded = jsonDecode(existing['response_json'] as String);
    if (decoded is! Map) throw ApiError(500, 'تعذر قراءة نتيجة الطلب السابق');
    return Map<String, Object?>.from(decoded);
  }

  void _rememberIdempotency(
    String scope,
    String key,
    Map<String, dynamic> body,
    Map<String, Object?> response,
  ) {
    db.execute(
      'INSERT INTO idempotency_requests(scope, request_key, request_json, response_json, created_at) VALUES(?, ?, ?, ?, ?)',
      [scope, key, _idempotencyRequestJson(body), jsonEncode(response), nowIso()],
    );
  }

  void _registerAccountingRoutes(Router r) {
    r.get('/api/accounting/accounts', _authed(_listAccounts, only: {'owner'}));
    r.post('/api/accounting/accounts', _authed(_createAccount, only: {'owner'}));
    r.post('/api/accounting/opening-balances', _authed(_createOpeningBalance, only: {'owner'}));
    r.get('/api/accounting/journal', _authed(_listJournalEntries, only: {'owner'}));
    r.get('/api/accounting/journal/<id>', _authed(_getJournalEntry, only: {'owner'}));
    r.post('/api/accounting/journal/<id>/reverse', _authed(_reverseJournalEntry, only: {'owner'}));
    r.get('/api/accounting/trial-balance', _authed(_trialBalance, only: {'owner'}));
    r.get('/api/accounting/reconciliation', _authed(_accountingReconciliation, only: {'owner'}));
    r.get('/api/sync/outbox', _authed(_listSyncOutbox, only: {'owner'}));
  }

  void _recordOutbox(String eventType, String entityId, Map<String, Object?> payload) {
    final now = nowIso();
    db.execute(
      'INSERT INTO sync_outbox(id, event_type, entity_id, payload_json, status, attempts, created_at, updated_at) '
      "VALUES(?, ?, ?, ?, 'pending', 0, ?, ?) ON CONFLICT(event_type, entity_id) DO NOTHING",
      [_uuid.v4(), eventType, entityId, jsonEncode(payload), now, now],
    );
  }

  Object? _listSyncOutbox(Request req, AuthUser u) {
    final limit = (int.tryParse(req.url.queryParameters['limit'] ?? '100') ?? 100).clamp(1, 500);
    final rows = db.select(
      'SELECT id, event_type, entity_id, status, attempts, last_error, created_at, updated_at, synced_at '
      'FROM sync_outbox ORDER BY created_at DESC LIMIT ?',
      [limit],
    );
    return {'outbox': rows.map((row) => {
      'id': row['id'],
      'eventType': row['event_type'],
      'entityId': row['entity_id'],
      'status': row['status'],
      'attempts': row['attempts'],
      'lastError': row['last_error'],
      'createdAt': row['created_at'],
      'updatedAt': row['updated_at'],
      'syncedAt': row['synced_at'],
    }).toList()};
  }

  String _paymentAccount(PaymentMethod method) => method.name == 'cash' ? '1100' : '1200';

  /// Creates one balanced, immutable journal entry. Must be called inside the
  /// same SQLite transaction as the originating commercial document.
  String _postJournal({
    required String sourceType,
    required String sourceId,
    required String description,
    required List<Map<String, Object?>> lines,
    String? userId,
    String? entryDate,
  }) {
    final existing = db.selectOne(
      'SELECT id FROM journal_entries WHERE source_type = ? AND source_id = ?',
      [sourceType, sourceId],
    );
    if (existing != null) return existing['id'] as String;

    if (lines.length < 2) throw ApiError(500, 'القيد المحاسبي يحتاج إلى سطرين على الأقل');
    var debit = 0;
    var credit = 0;
    final prepared = <({String accountId, int debit, int credit, String? description})>[];
    for (final line in lines) {
      final code = line['accountCode'] as String?;
      final account = code == null ? null : db.selectOne('SELECT * FROM accounts WHERE code = ?', [code]);
      if (account == null || account['is_active'] != 1 || account['allow_posting'] != 1) {
        throw ApiError(500, 'حساب الترحيل غير موجود أو غير قابل للترحيل: $code');
      }
      final d = line['debitCents'] as int? ?? 0;
      final c = line['creditCents'] as int? ?? 0;
      if (d < 0 || c < 0 || (d > 0 && c > 0) || (d == 0 && c == 0)) {
        throw ApiError(500, 'سطر القيد المحاسبي يحتوي على مبالغ غير صحيحة');
      }
      debit += d;
      credit += c;
      prepared.add((
        accountId: account['id'] as String,
        debit: d,
        credit: c,
        description: line['description'] as String?,
      ));
    }
    if (debit <= 0 || debit != credit) {
      throw ApiError(500, 'القيد غير متوازن؛ المدين $debit والدائن $credit');
    }
    final now = nowIso();
    final entryId = _uuid.v4();
    final entryNo = (db.selectOne('SELECT COALESCE(MAX(entry_no), 0) + 1 AS n FROM journal_entries')!['n'] as int);
    db.execute(
      'INSERT INTO journal_entries(id, entry_no, entry_date, description, source_type, source_id, status, user_id, created_at) '
      "VALUES(?, ?, ?, ?, ?, ?, 'posted', ?, ?)",
      [entryId, entryNo, entryDate ?? now.substring(0, 10), description, sourceType, sourceId, userId, now],
    );
    for (var i = 0; i < prepared.length; i++) {
      final line = prepared[i];
      db.execute(
        'INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents) VALUES(?, ?, ?, ?, ?, ?, ?)',
        [_uuid.v4(), entryId, i + 1, line.accountId, line.description, line.debit, line.credit],
      );
    }
    return entryId;
  }

  Future<Object?> _createOpeningBalance(Request req, AuthUser u) async {
    final body = await _body(req);
    final key = _validatedIdempotencyKey(body);
    final rawDate = body['entryDate'];
    final entryDate = rawDate == null ? nowIso().substring(0, 10) : _validDate(rawDate);
    final description = _requiredText(body, 'description', 'وصف الرصيد الافتتاحي');
    final rawLines = body['lines'];
    if (rawLines is! List || rawLines.length < 2 || rawLines.length > 100) {
      throw ApiError(400, 'يجب إدخال سطرين إلى 100 سطر في القيد الافتتاحي');
    }
    const subledgerControlCodes = {'1100', '1110', '1200', '1300', '1400', '1500', '2100', '2300'};
    final seenAccounts = <String>{};
    final lines = <Map<String, Object?>>[];
    var debitTotal = 0;
    var creditTotal = 0;
    for (final raw in rawLines) {
      if (raw is! Map || raw['accountCode'] is! String) throw ApiError(400, 'بيانات أحد حسابات الرصيد الافتتاحي غير صحيحة');
      final code = (raw['accountCode'] as String).trim();
      if (!seenAccounts.add(code)) throw ApiError(400, 'لا تكرر الحساب نفسه في القيد الافتتاحي؛ اجمع رصيده في سطر واحد');
      if (subledgerControlCodes.contains(code)) {
        throw ApiError(409, 'الحساب $code مرتبط بدفتر فرعي؛ يجب استيراد رصيده عبر رصيد افتتاحي تفصيلي حتى لا ينفصل الأستاذ عن الدفتر الفرعي');
      }
      final account = db.selectOne('SELECT account_type, is_active, allow_posting FROM accounts WHERE code = ?', [code]);
      if (account == null || account['is_active'] != 1 || account['allow_posting'] != 1) {
        throw ApiError(400, 'حساب الرصيد الافتتاحي غير موجود أو غير قابل للترحيل: $code');
      }
      if (!const {'asset', 'liability', 'equity'}.contains(account['account_type'])) {
        throw ApiError(400, 'الأرصدة الافتتاحية تقبل حسابات الميزانية فقط، وليس حسابات الإيرادات والمصروفات');
      }
      final debit = _cents(raw['debitCents'] ?? 0, 'المدين');
      final credit = _cents(raw['creditCents'] ?? 0, 'الدائن');
      if ((debit == 0 && credit == 0) || (debit > 0 && credit > 0)) {
        throw ApiError(400, 'يجب أن يحتوي كل سطر على مدين أو دائن فقط');
      }
      lines.add({
        'accountCode': code,
        'debitCents': debit,
        'creditCents': credit,
        'description': raw['description'] is String ? (raw['description'] as String).trim() : description,
      });
      debitTotal += debit;
      creditTotal += credit;
    }
    if (debitTotal <= 0 || debitTotal != creditTotal) {
      throw ApiError(400, 'قيد الأرصدة الافتتاحية غير متوازن: المدين $debitTotal والدائن $creditTotal');
    }
    final sourceId = _uuid.v4();
    var replayed = false;
    final response = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('accounting_opening_balance', key, body);
        if (replay != null) { replayed = true; return replay; }
      }
      final priorOpening = db.selectOne(
        "SELECT id FROM journal_entries WHERE source_type = 'opening_balance' AND entry_date = ? AND status = 'posted' LIMIT 1",
        [entryDate],
      );
      if (priorOpening != null) throw ApiError(409, 'يوجد قيد أرصدة افتتاحية مرحّل لهذا التاريخ؛ اعكسه قبل إعادة الاستيراد');
      final entryId = _postJournal(
        sourceType: 'opening_balance',
        sourceId: sourceId,
        description: description,
        lines: lines,
        userId: u.id,
        entryDate: entryDate,
      );
      final result = <String, Object?>{
        'entryId': entryId,
        'entryDate': entryDate,
        'debitCents': debitTotal,
        'creditCents': creditTotal,
      };
      if (key != null) _rememberIdempotency('accounting_opening_balance', key, body, result);
      _recordOutbox('accounting.opening_balance', sourceId, result);
      return result;
    });
    if (!replayed) _audit(u.id, 'accounting.opening_balance', 'journal_entry', response['entryId'] as String, description);
    return response;
  }

  Object? _listAccounts(Request req, AuthUser u) {
    final rows = db.select(
      'SELECT a.*, p.code AS parent_code, p.name AS parent_name FROM accounts a '
      'LEFT JOIN accounts p ON p.id = a.parent_id ORDER BY a.code',
    );
    return {
      'accounts': rows.map((a) => {
        'id': a['id'],
        'code': a['code'],
        'name': a['name'],
        'parentId': a['parent_id'],
        'parentCode': a['parent_code'],
        'parentName': a['parent_name'],
        'accountType': a['account_type'],
        'normalBalance': a['normal_balance'],
        'isActive': a['is_active'] == 1,
        'allowPosting': a['allow_posting'] == 1,
      }).toList(),
    };
  }

  Future<Object?> _createAccount(Request req, AuthUser u) async {
    final body = await _body(req);
    final code = _requiredText(body, 'code', 'رمز الحساب');
    if (!RegExp(r'^[0-9]{3,12}$').hasMatch(code)) throw ApiError(400, 'رمز الحساب يجب أن يكون من 3 إلى 12 رقماً');
    final name = _requiredText(body, 'name', 'اسم الحساب');
    final type = body['accountType'];
    if (!const {'asset', 'liability', 'equity', 'revenue', 'contra_revenue', 'cogs', 'expense'}.contains(type)) {
      throw ApiError(400, 'نوع الحساب غير صحيح');
    }
    final normal = body['normalBalance'];
    if (normal != 'debit' && normal != 'credit') throw ApiError(400, 'الرصيد الطبيعي غير صحيح');
    final parentId = body['parentId'] as String?;
    if (parentId != null) {
      final parent = db.selectOne('SELECT * FROM accounts WHERE id = ?', [parentId]);
      if (parent == null || parent['allow_posting'] == 1 || parent['account_type'] != type) {
        throw ApiError(400, 'الحساب الأب غير صالح أو لا يتوافق نوعه مع الحساب الفرعي');
      }
    }
    final id = _uuid.v4();
    final now = nowIso();
    try {
      db.execute(
        'INSERT INTO accounts(id, code, name, parent_id, account_type, normal_balance, is_active, allow_posting, created_at, updated_at) '
        'VALUES(?, ?, ?, ?, ?, ?, 1, ?, ?, ?)',
        [id, code, name, parentId, type, normal, body['allowPosting'] == false ? 0 : 1, now, now],
      );
    } catch (_) {
      throw ApiError(409, 'رمز الحساب مستخدم بالفعل أو يوجد تعارض في الحساب الأب');
    }
    _audit(u.id, 'account.create', 'account', id, '$code $name');
    return {'account': db.selectOne('SELECT * FROM accounts WHERE id = ?', [id])};
  }

  Object? _listJournalEntries(Request req, AuthUser u) {
    final limit = (int.tryParse(req.url.queryParameters['limit'] ?? '100') ?? 100).clamp(1, 500);
    final rows = db.select(
      'SELECT e.*, COALESCE(SUM(l.debit_cents), 0) AS debit_cents, COALESCE(SUM(l.credit_cents), 0) AS credit_cents '
      'FROM journal_entries e LEFT JOIN journal_lines l ON l.entry_id = e.id '
      'GROUP BY e.id ORDER BY e.entry_no DESC LIMIT ?',
      [limit],
    );
    return {'entries': rows.map(_journalSummary).toList()};
  }

  Map<String, Object?> _journalSummary(Map<String, Object?> row) => {
        'id': row['id'],
        'entryNo': row['entry_no'],
        'date': row['entry_date'],
        'description': row['description'],
        'sourceType': row['source_type'],
        'sourceId': row['source_id'],
        'status': row['status'],
        'debitCents': row['debit_cents'],
        'creditCents': row['credit_cents'],
      };

  Object? _getJournalEntry(Request req, AuthUser u) {
    final id = req.params['id']!;
    final entry = db.selectOne('SELECT * FROM journal_entries WHERE id = ?', [id]);
    if (entry == null) throw ApiError(404, 'القيد غير موجود');
    final lines = db.select(
      'SELECT l.*, a.code AS account_code, a.name AS account_name FROM journal_lines l '
      'JOIN accounts a ON a.id = l.account_id WHERE l.entry_id = ? ORDER BY l.line_no',
      [id],
    );
    return {
      'entry': _journalSummary({
        ...entry,
        'debit_cents': lines.fold<int>(0, (s, l) => s + (l['debit_cents'] as int)),
        'credit_cents': lines.fold<int>(0, (s, l) => s + (l['credit_cents'] as int)),
      }),
      'lines': lines.map((l) => {
        'lineNo': l['line_no'],
        'accountCode': l['account_code'],
        'accountName': l['account_name'],
        'description': l['description'],
        'debitCents': l['debit_cents'],
        'creditCents': l['credit_cents'],
      }).toList(),
    };
  }

  Object? _trialBalance(Request req, AuthUser u) {
    final rows = db.select(
      'SELECT a.id, a.code, a.name, a.account_type, a.normal_balance, '
      'COALESCE(SUM(l.debit_cents), 0) AS debit_cents, COALESCE(SUM(l.credit_cents), 0) AS credit_cents '
      "FROM accounts a LEFT JOIN journal_entries e ON e.status = 'posted' "
      'LEFT JOIN journal_lines l ON l.entry_id = e.id AND l.account_id = a.id '
      'GROUP BY a.id ORDER BY a.code',
    );
    final debit = rows.fold<int>(0, (s, a) => s + (a['debit_cents'] as int));
    final credit = rows.fold<int>(0, (s, a) => s + (a['credit_cents'] as int));
    return {
      'accounts': rows.map((a) => {
        'code': a['code'],
        'name': a['name'],
        'accountType': a['account_type'],
        'normalBalance': a['normal_balance'],
        'debitCents': a['debit_cents'],
        'creditCents': a['credit_cents'],
        'balanceCents': (a['debit_cents'] as int) - (a['credit_cents'] as int),
      }).toList(),
      'totalDebitCents': debit,
      'totalCreditCents': credit,
      'balanced': debit == credit,
    };
  }

  Object? _accountingReconciliation(Request req, AuthUser u) {
    final trial = _trialBalance(req, u) as Map<String, Object?>;
    final accounts = (trial['accounts'] as List).whereType<Map>().toList();
    int glBalance(String code) {
      final matching = accounts.where((a) => a['code'] == code).toList();
      return matching.isEmpty ? 0 : matching.first['balanceCents'] as int;
    }
    final unbalanced = db.select(
      'SELECT e.id, e.entry_no, e.source_type, e.source_id, '
      'COALESCE(SUM(l.debit_cents), 0) AS debit_cents, COALESCE(SUM(l.credit_cents), 0) AS credit_cents '
      'FROM journal_entries e LEFT JOIN journal_lines l ON l.entry_id = e.id '
      'GROUP BY e.id HAVING debit_cents <> credit_cents ORDER BY e.entry_no DESC LIMIT 100',
    );
    final salesReceivables = db.selectOne(
      'SELECT COALESCE(SUM(total_cents - returned_cents - paid_cents), 0) AS balance FROM sales WHERE customer_id IS NOT NULL',
    )!['balance'] as int;
    final repairReceivables = db.selectOne(
      "SELECT COALESCE(SUM(MAX(0, COALESCE(t.final_cents, 0) - COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id AND p.created_at <= t.delivered_at), 0) - COALESCE((SELECT SUM(CASE WHEN p.amount_cents > 0 THEN p.amount_cents ELSE 0 END) FROM payments p WHERE p.ticket_id = t.id AND p.created_at > t.delivered_at), 0))), 0) AS balance FROM tickets t WHERE t.status = 'delivered' AND t.delivered_at IS NOT NULL",
    )!['balance'] as int;
    final customerSubledger = salesReceivables + repairReceivables;
    final supplierSubledger = db.select('SELECT id FROM suppliers').fold<int>(
      0, (sum, row) => sum + _supplierBalance(row['id'] as String),
    );
    final customerAdvancesSubledger = db.selectOne(
      "SELECT COALESCE(SUM(CASE WHEN t.status = 'delivered' AND t.delivered_at IS NOT NULL THEN MAX(0, COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id AND p.created_at <= t.delivered_at), 0) - COALESCE(t.final_cents, 0)) WHEN t.status <> 'delivered' THEN COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id), 0) ELSE 0 END), 0) AS balance FROM tickets t",
    )!['balance'] as int;
    final inventorySubledger = db.selectOne(
      'SELECT COALESCE(SUM((qty_milli * cost_cents + 500) / 1000), 0) AS value FROM products WHERE active = 1',
    )!['value'] as int;
    final latestSession = db.selectOne('SELECT * FROM register_sessions ORDER BY opened_at DESC LIMIT 1');
    var drawerSubledger = 0;
    if (latestSession != null) {
      if (latestSession['closed_at'] == null) {
        final movements = db.selectOne(
          "SELECT COALESCE(SUM(amount_cents), 0) AS amount FROM cash_moves WHERE session_id = ? AND method = 'cash'",
          [latestSession['id']],
        )!['amount'] as int;
        drawerSubledger = (latestSession['opening_cash_cents'] as int) + movements;
      } else {
        drawerSubledger = (latestSession['kept_cash_cents'] as int?) ??
            (latestSession['counted_cash_cents'] as int?) ??
            (latestSession['expected_cash_cents'] as int?) ??
            (latestSession['opening_cash_cents'] as int);
      }
    }
    final safeCashSubledger = db.selectOne(
      "SELECT COALESCE(SUM(CASE WHEN type = 'cash_to_safe' THEN -amount_cents WHEN type = 'cash_from_safe' THEN -amount_cents ELSE 0 END), 0) AS amount FROM cash_moves",
    )!['amount'] as int;
    final checks = <Map<String, Object?>>[
      {'name': 'cash_drawer', 'accountCode': '1100', 'generalLedgerCents': glBalance('1100'), 'subledgerCents': drawerSubledger},
      {'name': 'safe_cash', 'accountCode': '1110', 'generalLedgerCents': glBalance('1110'), 'subledgerCents': safeCashSubledger},
      {'name': 'customer_receivables', 'accountCode': '1400', 'generalLedgerCents': glBalance('1400'), 'subledgerCents': customerSubledger},
      {'name': 'supplier_payables', 'accountCode': '2100', 'generalLedgerCents': glBalance('2100'), 'subledgerCents': -supplierSubledger},
      {'name': 'customer_advances', 'accountCode': '2300', 'generalLedgerCents': -glBalance('2300'), 'subledgerCents': customerAdvancesSubledger},
      {'name': 'inventory_valuation', 'accountCode': '1300', 'generalLedgerCents': glBalance('1300'), 'subledgerCents': inventorySubledger},
    ].map((check) {
      final delta = (check['generalLedgerCents'] as int) - (check['subledgerCents'] as int);
      return {...check, 'differenceCents': delta, 'reconciled': delta == 0};
    }).toList();
    return {
      'trialBalanceBalanced': trial['balanced'],
      'unbalancedJournalEntries': unbalanced,
      'checks': checks,
      'reconciled': trial['balanced'] == true && unbalanced.isEmpty && checks.every((c) => c['reconciled'] == true),
      'limitations': [
        'تمت مقارنة درج نقطة البيع 1100 والنقدية المحفوظة 1110؛ حسابات البنوك والمحافظ غير النقدية تحتاج مصالحة منفصلة حسب وسيلة الدفع.',
        'تقييم المخزون هنا يستخدم متوسط تكلفة المنتج؛ يلزم اعتماد مصالحة تفصيلية حسب تكلفة الدفعة عند اختلاف تكاليف التشغيلات.',
        'الأرصدة الافتتاحية العامة لا تقبل حسابات العملاء والموردين والمخزون والصندوق؛ لهذه الحسابات يلزم استيراد دفاترها الفرعية تفصيلياً.',
      ],
    };
  }

  Future<Object?> _reverseJournalEntry(Request req, AuthUser u) async {
    final id = req.params['id']!;
    final body = await _body(req);
    final key = _validatedIdempotencyKey(body);
    var replayed = false;
    final result = db.transaction(() {
      if (key != null) {
        final replay = _idempotencyReplay('journal_reverse:$id', key, body);
        if (replay != null) { replayed = true; return replay; }
      }
      final entry = db.selectOne('SELECT * FROM journal_entries WHERE id = ?', [id]);
      if (entry == null) throw ApiError(404, 'القيد غير موجود');
      if (entry['source_type'] != 'opening_balance') {
        throw ApiError(409, 'لا يجوز عكس قيد العملية منفرداً؛ يجب إلغاء المستند الأصلي عبر مسار عكس تشغيلي يعيد المخزون والخزنة والذمم معاً');
      }
      final existingReversal = db.selectOne(
        "SELECT id FROM journal_entries WHERE source_type = 'reversal' AND source_id = ?",
        [id],
      );
      if (entry['status'] == 'reversed') {
        if (existingReversal == null) throw ApiError(409, 'القيد معلّم كمعكوس دون وجود قيد عكس مرتبط؛ يلزم فحص محاسبي');
        final response = <String, Object?>{'reversalEntryId': existingReversal['id'], 'idempotentReplay': true};
        if (key != null) _rememberIdempotency('journal_reverse:$id', key, body, response);
        return response;
      }
      final originalLines = db.select('SELECT * FROM journal_lines WHERE entry_id = ? ORDER BY line_no', [id]);
      final lines = originalLines.map((line) => {
        'accountCode': db.selectOne('SELECT code FROM accounts WHERE id = ?', [line['account_id']])!['code'],
        'debitCents': line['credit_cents'],
        'creditCents': line['debit_cents'],
        'description': 'عكس: ${line['description'] ?? entry['description']}',
      }).toList();
      final reversalId = _postJournal(
        sourceType: 'reversal',
        sourceId: id,
        description: 'عكس القيد الافتتاحي رقم ${entry['entry_no']}',
        lines: lines,
        userId: u.id,
      );
      db.execute("UPDATE journal_entries SET status = 'reversed' WHERE id = ?", [id]);
      final response = <String, Object?>{'reversalEntryId': reversalId, 'idempotentReplay': false};
      if (key != null) _rememberIdempotency('journal_reverse:$id', key, body, response);
      _recordOutbox('accounting.journal.reversed', reversalId, {'originalEntryId': id});
      return response;
    });
    if (!replayed && result['idempotentReplay'] != true) {
      _audit(u.id, 'journal.reverse', 'journal_entry', id, 'عكس قيد افتتاحي');
    }
    return result;
  }

}
