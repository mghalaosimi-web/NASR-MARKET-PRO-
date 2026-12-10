import 'package:sqlite3/sqlite3.dart';

/// قاعدة بيانات المحل. موجودة على كمبيوتر السيرفر بس.
///
/// كل تعديل على شكل الجداول بيتضاف كـ migration جديدة في آخر [_migrations]،
/// وماينفعش نعدّل migration قديمة لأنها ممكن تكون اتنفذت عند محلات بالفعل.
class AppDb {
  AppDb._(this.raw);

  final Database raw;

  /// Highest schema version supported by this application build.
  static int get currentSchemaVersion => _migrations.length;

  /// الجمل المجهزة بتتحفظ وتتعاد بدل ما SQLite يحللها من الأول مع كل طلب.
  final _statements = <String, PreparedStatement>{};
  static const _maxStatements = 300;

  PreparedStatement _prepared(String sql) {
    final cached = _statements.remove(sql);
    if (cached != null) return _statements[sql] = cached; // آخر واحدة اتستخدمت بتروح للآخر
    if (_statements.length >= _maxStatements) _statements.remove(_statements.keys.first)!.close();
    return _statements[sql] = raw.prepare(sql, persistent: true);
  }

  static AppDb open(String path) {
    final db = sqlite3.open(path);
    db.execute('PRAGMA journal_mode = WAL;');
    db.execute('PRAGMA foreign_keys = ON;');
    db.execute('PRAGMA busy_timeout = 5000;');
    db.execute('PRAGMA synchronous = NORMAL;');
    final supportedVersion = _migrations.length;
    if (db.userVersion > supportedVersion) {
      final foundVersion = db.userVersion;
      db.close();
      throw StateError(
        'Database schema v$foundVersion is newer than the supported schema v$supportedVersion. '
        'Upgrade NASR MARKET PRO before opening this database.',
      );
    }
    final appDb = AppDb._(db);
    appDb._migrate();
    return appDb;
  }

  void _migrate() {
    for (var v = raw.userVersion; v < _migrations.length; v++) {
      transaction(() {
        raw.execute(_migrations[v]);
        raw.userVersion = v + 1;
      });
    }
  }

  T transaction<T>(T Function() body) {
    raw.execute('BEGIN IMMEDIATE');
    try {
      final result = body();
      raw.execute('COMMIT');
      return result;
    } catch (_) {
      raw.execute('ROLLBACK');
      rethrow;
    }
  }

  List<Map<String, Object?>> select(String sql, [List<Object?> params = const []]) =>
      _prepared(sql).select(params).map((r) => Map<String, Object?>.from(r)).toList();

  Map<String, Object?>? selectOne(String sql, [List<Object?> params = const []]) {
    final rows = select(sql, params);
    return rows.isEmpty ? null : rows.first;
  }

  /// من غير باراميترز ممكن تبقى أكتر من جملة (زي الـ migrations)، فبتتنفذ على طول.
  void execute(String sql, [List<Object?> params = const []]) =>
      params.isEmpty ? raw.execute(sql) : _prepared(sql).execute(params);

  String? setting(String key) =>
      selectOne('SELECT value FROM settings WHERE key = ?', [key])?['value'] as String?;

  void setSetting(String key, String value) => execute(
        'INSERT INTO settings(key, value) VALUES(?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
        [key, value],
      );

  /// Database health check. Startup uses quick_check; restore drills request full checks.
  String integrity({bool full = false}) {
    try {
      final issues = <String>[];
      final pragma = full ? 'integrity_check' : 'quick_check';
      final rows = raw.select('PRAGMA $pragma;');
      final messages = rows.map((r) => '${r.values.first}').toList();
      if (messages.length != 1 || messages.first != 'ok') {
        issues.addAll(messages.take(5).map((message) => '$pragma: $message'));
      }
      if (full) {
        final foreignKeys = raw.select('PRAGMA foreign_key_check;');
        if (foreignKeys.isNotEmpty) {
          issues.add(
            'foreign_key_check: ${foreignKeys.take(5).map((row) => row.values.join('/')).join(', ')}',
          );
        }
      }
      return issues.isEmpty ? 'ok' : issues.join(' | ');
    } catch (e) {
      return '$e';
    }
  }

  /// صيانة بتتعمل كل ساعة: تحسين الفهارس، وتصغير ملف الـ WAL.
  void maintenance() {
    try {
      raw.execute('PRAGMA optimize;');
      raw.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}
  }

  void close() {
    for (final s in _statements.values) {
      s.close();
    }
    _statements.clear();
    raw.close();
  }
}

const _migrations = <String>[
  // v1: المحل، والفروع، والمستخدمين، والجلسات، والإعدادات، وسجل النشاط
  '''
  CREATE TABLE shop (
    id          TEXT PRIMARY KEY,
    name        TEXT NOT NULL,
    phone       TEXT,
    address     TEXT,
    created_at  TEXT NOT NULL
  );

  CREATE TABLE branches (
    id          TEXT PRIMARY KEY,
    name        TEXT NOT NULL,
    phone       TEXT,
    address     TEXT,
    is_local    INTEGER NOT NULL DEFAULT 0,
    created_at  TEXT NOT NULL
  );

  CREATE TABLE users (
    id             TEXT PRIMARY KEY,
    branch_id      TEXT REFERENCES branches(id),
    name           TEXT NOT NULL,
    username       TEXT NOT NULL UNIQUE,
    password_hash  TEXT NOT NULL,
    role           TEXT NOT NULL CHECK (role IN ('owner', 'reception', 'technician')),
    active         INTEGER NOT NULL DEFAULT 1,
    created_at     TEXT NOT NULL,
    updated_at     TEXT NOT NULL
  );

  CREATE TABLE sessions (
    token_hash    TEXT PRIMARY KEY,
    user_id       TEXT NOT NULL REFERENCES users(id),
    device_name   TEXT,
    created_at    TEXT NOT NULL,
    last_seen_at  TEXT NOT NULL
  );
  CREATE INDEX idx_sessions_user ON sessions(user_id);

  CREATE TABLE settings (
    key    TEXT PRIMARY KEY,
    value  TEXT NOT NULL
  );

  CREATE TABLE audit_log (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id     TEXT,
    action      TEXT NOT NULL,
    entity      TEXT,
    entity_id   TEXT,
    details     TEXT,
    created_at  TEXT NOT NULL
  );
  CREATE INDEX idx_audit_created ON audit_log(created_at);
  ''',

  // v2: العملاء، والأجهزة (الوصولات)، ومراحلها، والدفعات
  // النقود كلها بالقروش (INTEGER) لتجنب أخطاء الكسور.
  '''
  CREATE TABLE customers (
    id          TEXT PRIMARY KEY,
    name        TEXT NOT NULL,
    phone       TEXT NOT NULL,
    phone_norm  TEXT NOT NULL,
    whatsapp    TEXT,
    notes       TEXT,
    created_at  TEXT NOT NULL,
    updated_at  TEXT NOT NULL
  );
  CREATE INDEX idx_customers_phone ON customers(phone_norm);
  CREATE INDEX idx_customers_name ON customers(name);

  CREATE TABLE tickets (
    id                  TEXT PRIMARY KEY,
    number              INTEGER NOT NULL UNIQUE,
    branch_id           TEXT REFERENCES branches(id),
    customer_id         TEXT NOT NULL REFERENCES customers(id),
    device_type         TEXT NOT NULL DEFAULT 'phone',
    brand               TEXT NOT NULL,
    model               TEXT NOT NULL,
    color               TEXT,
    imei                TEXT,
    problems            TEXT NOT NULL DEFAULT '[]',
    problem_desc        TEXT,
    powers_on           INTEGER,
    condition_flags     TEXT NOT NULL DEFAULT '[]',
    condition_notes     TEXT,
    accessories         TEXT NOT NULL DEFAULT '[]',
    lock_type           TEXT NOT NULL DEFAULT 'none',
    lock_secret         TEXT,
    estimated_cents     INTEGER NOT NULL DEFAULT 0,
    final_cents         INTEGER,
    due_at              TEXT,
    technician_id       TEXT REFERENCES users(id),
    status              TEXT NOT NULL,
    pickup_pin          TEXT NOT NULL,
    public_token        TEXT NOT NULL UNIQUE,
    created_by          TEXT REFERENCES users(id),
    created_at          TEXT NOT NULL,
    updated_at          TEXT NOT NULL,
    delivered_at        TEXT,
    delivered_by        TEXT REFERENCES users(id)
  );
  CREATE INDEX idx_tickets_status ON tickets(status);
  CREATE INDEX idx_tickets_customer ON tickets(customer_id);
  CREATE INDEX idx_tickets_technician ON tickets(technician_id);
  CREATE INDEX idx_tickets_created ON tickets(created_at);
  CREATE INDEX idx_tickets_imei ON tickets(imei);

  CREATE TABLE ticket_events (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    ticket_id   TEXT NOT NULL REFERENCES tickets(id),
    type        TEXT NOT NULL,
    from_value  TEXT,
    to_value    TEXT,
    note        TEXT,
    internal    INTEGER NOT NULL DEFAULT 1,
    user_id     TEXT REFERENCES users(id),
    created_at  TEXT NOT NULL
  );
  CREATE INDEX idx_events_ticket ON ticket_events(ticket_id);

  CREATE TABLE payments (
    id            TEXT PRIMARY KEY,
    ticket_id     TEXT NOT NULL REFERENCES tickets(id),
    amount_cents  INTEGER NOT NULL,
    method        TEXT NOT NULL,
    kind          TEXT NOT NULL,
    note          TEXT,
    user_id       TEXT REFERENCES users(id),
    created_at    TEXT NOT NULL
  );
  CREATE INDEX idx_payments_ticket ON payments(ticket_id);
  CREATE INDEX idx_payments_created ON payments(created_at);
  ''',

  // v3: الرسائل (واتساب اللي اتفتح، و SMS اللي في الطابور أو اتبعت)
  '''
  CREATE TABLE messages (
    id           TEXT PRIMARY KEY,
    ticket_id    TEXT REFERENCES tickets(id),
    customer_id  TEXT REFERENCES customers(id),
    phone        TEXT NOT NULL,
    channel      TEXT NOT NULL,
    event        TEXT NOT NULL,
    body         TEXT NOT NULL,
    status       TEXT NOT NULL,
    error        TEXT,
    claimed_by   TEXT,
    claimed_at   TEXT,
    user_id      TEXT REFERENCES users(id),
    created_at   TEXT NOT NULL,
    sent_at      TEXT
  );
  CREATE INDEX idx_messages_ticket ON messages(ticket_id);
  CREATE INDEX idx_messages_status ON messages(status);
  ''',

  // v4: موافقة العميل على تكلفة زيادة، ومعاد الاستلام، والمزامنة مع صفحة التتبع
  '''
  ALTER TABLE tickets ADD COLUMN approval_state TEXT;
  ALTER TABLE tickets ADD COLUMN approval_cents INTEGER;
  ALTER TABLE tickets ADD COLUMN approval_note TEXT;
  ALTER TABLE tickets ADD COLUMN approval_at TEXT;
  ALTER TABLE tickets ADD COLUMN pickup_at TEXT;
  ALTER TABLE tickets ADD COLUMN sync_dirty INTEGER NOT NULL DEFAULT 1;
  CREATE INDEX idx_tickets_sync ON tickets(sync_dirty);
  CREATE INDEX idx_tickets_pickup ON tickets(pickup_at);
  -- أي تعديل على الجهاز بيعلّمه إنه محتاج يتبعت لصفحة التتبع مرة أخرى
  CREATE TRIGGER trg_tickets_dirty AFTER UPDATE ON tickets
  WHEN NEW.sync_dirty = 0 AND OLD.sync_dirty = 0
  BEGIN
    UPDATE tickets SET sync_dirty = 1 WHERE id = NEW.id;
  END;
  ''',

  // v5: نظام البيع: الأصناف، وحركة المخزون، والفواتير، والمرتجعات، والخزنة، وتحصيل الديون
  '''
  CREATE TABLE products (
    id            TEXT PRIMARY KEY,
    name          TEXT NOT NULL,
    barcode       TEXT UNIQUE,
    category      TEXT,
    cost_cents    INTEGER NOT NULL DEFAULT 0,
    price_cents   INTEGER NOT NULL DEFAULT 0,
    qty           INTEGER NOT NULL DEFAULT 0,
    low_stock     INTEGER NOT NULL DEFAULT 0,
    track_stock   INTEGER NOT NULL DEFAULT 1,
    serialized    INTEGER NOT NULL DEFAULT 0,
    active        INTEGER NOT NULL DEFAULT 1,
    notes         TEXT,
    created_at    TEXT NOT NULL,
    updated_at    TEXT NOT NULL
  );
  CREATE INDEX idx_products_name ON products(name);
  CREATE INDEX idx_products_category ON products(category);

  CREATE TABLE stock_moves (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id   TEXT NOT NULL REFERENCES products(id),
    qty_change   INTEGER NOT NULL,
    qty_after    INTEGER NOT NULL,
    reason       TEXT NOT NULL,
    ref_type     TEXT,
    ref_id       TEXT,
    note         TEXT,
    user_id      TEXT REFERENCES users(id),
    created_at   TEXT NOT NULL
  );
  CREATE INDEX idx_stock_moves_product ON stock_moves(product_id);

  CREATE TABLE register_sessions (
    id                   TEXT PRIMARY KEY,
    branch_id            TEXT REFERENCES branches(id),
    opened_by            TEXT REFERENCES users(id),
    opened_at            TEXT NOT NULL,
    opening_cash_cents   INTEGER NOT NULL DEFAULT 0,
    closed_by            TEXT REFERENCES users(id),
    closed_at            TEXT,
    expected_cash_cents  INTEGER,
    counted_cash_cents   INTEGER,
    kept_cash_cents      INTEGER,
    note                 TEXT
  );
  CREATE INDEX idx_sessions_open ON register_sessions(closed_at);

  CREATE TABLE sales (
    id              TEXT PRIMARY KEY,
    number          INTEGER NOT NULL UNIQUE,
    customer_id     TEXT REFERENCES customers(id),
    session_id      TEXT REFERENCES register_sessions(id),
    subtotal_cents  INTEGER NOT NULL,
    discount_cents  INTEGER NOT NULL DEFAULT 0,
    total_cents     INTEGER NOT NULL,
    paid_cents      INTEGER NOT NULL DEFAULT 0,
    returned_cents  INTEGER NOT NULL DEFAULT 0,
    note            TEXT,
    user_id         TEXT REFERENCES users(id),
    created_at      TEXT NOT NULL
  );
  CREATE INDEX idx_sales_created ON sales(created_at);
  CREATE INDEX idx_sales_customer ON sales(customer_id);

  CREATE TABLE sale_items (
    id                TEXT PRIMARY KEY,
    sale_id           TEXT NOT NULL REFERENCES sales(id),
    product_id        TEXT REFERENCES products(id),
    name              TEXT NOT NULL,
    qty               INTEGER NOT NULL,
    unit_price_cents  INTEGER NOT NULL,
    cost_cents        INTEGER NOT NULL DEFAULT 0,
    returned_qty      INTEGER NOT NULL DEFAULT 0
  );
  CREATE INDEX idx_sale_items_sale ON sale_items(sale_id);

  -- كل فلوس داخلة أو خارجة من الخزنة (بيع، صيانة، مصروف، تحصيل دين، مرتجع...)
  CREATE TABLE cash_moves (
    id            TEXT PRIMARY KEY,
    session_id    TEXT NOT NULL REFERENCES register_sessions(id),
    type          TEXT NOT NULL,
    amount_cents  INTEGER NOT NULL,
    method        TEXT NOT NULL,
    category      TEXT,
    ref_type      TEXT,
    ref_id        TEXT,
    note          TEXT,
    user_id       TEXT REFERENCES users(id),
    created_at    TEXT NOT NULL
  );
  CREATE INDEX idx_cash_moves_session ON cash_moves(session_id);
  CREATE INDEX idx_cash_moves_ref ON cash_moves(ref_type, ref_id);

  CREATE TABLE customer_payments (
    id            TEXT PRIMARY KEY,
    customer_id   TEXT NOT NULL REFERENCES customers(id),
    amount_cents  INTEGER NOT NULL,
    method        TEXT NOT NULL,
    note          TEXT,
    user_id       TEXT REFERENCES users(id),
    created_at    TEXT NOT NULL
  );
  CREATE INDEX idx_customer_payments_customer ON customer_payments(customer_id);
  ''',

  // v6: الأجهزة بالـ IMEI (جديد ومستعمل)، والموردين والمشتريات، والمحافظ والخدمات
  '''
  ALTER TABLE products ADD COLUMN warranty_months INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE sale_items ADD COLUMN unit_id TEXT;

  CREATE TABLE suppliers (
    id          TEXT PRIMARY KEY,
    name        TEXT NOT NULL,
    phone       TEXT,
    notes       TEXT,
    active      INTEGER NOT NULL DEFAULT 1,
    created_at  TEXT NOT NULL,
    updated_at  TEXT NOT NULL
  );

  CREATE TABLE purchases (
    id           TEXT PRIMARY KEY,
    number       INTEGER NOT NULL UNIQUE,
    supplier_id  TEXT REFERENCES suppliers(id),
    total_cents  INTEGER NOT NULL,
    paid_cents   INTEGER NOT NULL DEFAULT 0,
    note         TEXT,
    user_id      TEXT REFERENCES users(id),
    created_at   TEXT NOT NULL
  );
  CREATE INDEX idx_purchases_supplier ON purchases(supplier_id);

  CREATE TABLE purchase_items (
    id               TEXT PRIMARY KEY,
    purchase_id      TEXT NOT NULL REFERENCES purchases(id),
    product_id       TEXT NOT NULL REFERENCES products(id),
    name             TEXT NOT NULL,
    qty              INTEGER NOT NULL,
    unit_cost_cents  INTEGER NOT NULL
  );
  CREATE INDEX idx_purchase_items_purchase ON purchase_items(purchase_id);

  CREATE TABLE supplier_payments (
    id            TEXT PRIMARY KEY,
    supplier_id   TEXT NOT NULL REFERENCES suppliers(id),
    amount_cents  INTEGER NOT NULL,
    method        TEXT NOT NULL,
    note          TEXT,
    user_id       TEXT REFERENCES users(id),
    created_at    TEXT NOT NULL
  );
  CREATE INDEX idx_supplier_payments_supplier ON supplier_payments(supplier_id);

  -- كل جهاز لوحده (هاتف محمول جديد أو مستعمل) بالـ IMEI بتاعه، من الشرا لحد البيع
  CREATE TABLE units (
    id                  TEXT PRIMARY KEY,
    product_id          TEXT NOT NULL REFERENCES products(id),
    imei                TEXT NOT NULL,
    imei2               TEXT,
    condition           TEXT NOT NULL DEFAULT 'new',
    color               TEXT,
    storage             TEXT,
    notes               TEXT,
    cost_cents          INTEGER NOT NULL DEFAULT 0,
    price_cents         INTEGER,
    warranty_months     INTEGER,
    status              TEXT NOT NULL DEFAULT 'in_stock',
    source              TEXT NOT NULL,
    purchase_id         TEXT REFERENCES purchases(id),
    supplier_id         TEXT REFERENCES suppliers(id),
    seller_name         TEXT,
    seller_phone        TEXT,
    seller_national_id  TEXT,
    seller_id_photo     TEXT,
    sale_id             TEXT REFERENCES sales(id),
    sold_at             TEXT,
    created_by          TEXT REFERENCES users(id),
    created_at          TEXT NOT NULL,
    updated_at          TEXT NOT NULL
  );
  CREATE INDEX idx_units_imei ON units(imei);
  CREATE INDEX idx_units_imei2 ON units(imei2);
  CREATE INDEX idx_units_product ON units(product_id, status);

  CREATE TABLE files (
    id          TEXT PRIMARY KEY,
    kind        TEXT NOT NULL,
    mime        TEXT NOT NULL,
    size        INTEGER NOT NULL,
    user_id     TEXT REFERENCES users(id),
    created_at  TEXT NOT NULL
  );

  CREATE TABLE wallets (
    id             TEXT PRIMARY KEY,
    name           TEXT NOT NULL,
    kind           TEXT NOT NULL,
    phone          TEXT,
    balance_cents  INTEGER NOT NULL DEFAULT 0,
    active         INTEGER NOT NULL DEFAULT 1,
    created_at     TEXT NOT NULL
  );

  CREATE TABLE wallet_txns (
    id                TEXT PRIMARY KEY,
    wallet_id         TEXT NOT NULL REFERENCES wallets(id),
    type              TEXT NOT NULL,
    amount_cents      INTEGER NOT NULL,
    commission_cents  INTEGER NOT NULL DEFAULT 0,
    balance_after     INTEGER NOT NULL,
    customer_phone    TEXT,
    note              TEXT,
    user_id           TEXT REFERENCES users(id),
    created_at        TEXT NOT NULL
  );
  CREATE INDEX idx_wallet_txns_wallet ON wallet_txns(wallet_id, created_at);
  ''',

  // v7: ضمان الصيانة ومرتجعاتها، وقطع الغيار المستخدمة في كل جهاز، وعمولات الفنيين، وتذكير العملاء
  '''
  ALTER TABLE tickets ADD COLUMN warranty_days INTEGER;
  ALTER TABLE tickets ADD COLUMN warranty_until TEXT;
  ALTER TABLE tickets ADD COLUMN warranty_of TEXT REFERENCES tickets(id);
  ALTER TABLE tickets ADD COLUMN ready_at TEXT;
  ALTER TABLE tickets ADD COLUMN reminders_sent INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE tickets ADD COLUMN last_reminder_at TEXT;
  CREATE INDEX idx_tickets_warranty_of ON tickets(warranty_of);

  ALTER TABLE users ADD COLUMN commission_type TEXT NOT NULL DEFAULT 'none';
  ALTER TABLE users ADD COLUMN commission_value INTEGER NOT NULL DEFAULT 0;

  CREATE TABLE ticket_parts (
    id           TEXT PRIMARY KEY,
    ticket_id    TEXT NOT NULL REFERENCES tickets(id),
    product_id   TEXT REFERENCES products(id),
    name         TEXT NOT NULL,
    qty          INTEGER NOT NULL,
    cost_cents   INTEGER NOT NULL DEFAULT 0,
    price_cents  INTEGER NOT NULL DEFAULT 0,
    user_id      TEXT REFERENCES users(id),
    created_at   TEXT NOT NULL
  );
  CREATE INDEX idx_ticket_parts_ticket ON ticket_parts(ticket_id);

  -- الأجهزة اللي جاهزة من قبل التحديث: بنعتبر آخر تعديل هو وقت ما بقت جاهزة
  UPDATE tickets SET ready_at = updated_at WHERE status IN ('ready', 'cancelled', 'unrepairable');
  ''',

  // v8: صور الأصناف والهواتف في المخزون
  '''
  ALTER TABLE products ADD COLUMN image_file_id TEXT REFERENCES files(id);
  ''',

  // v9: توحيد أرقام الهواتف السعودية المخزنة سابقاً بصيغة دولية أو محلية مختصرة.
  '''
  UPDATE customers
  SET phone_norm = CASE
    WHEN length(phone_norm) = 14 AND substr(phone_norm, 1, 5) = '00966'
      THEN '0' || substr(phone_norm, 6)
    WHEN length(phone_norm) = 12 AND substr(phone_norm, 1, 3) = '966'
      THEN '0' || substr(phone_norm, 4)
    WHEN length(phone_norm) = 9 AND substr(phone_norm, 1, 1) = '5'
      THEN '0' || phone_norm
    ELSE phone_norm
  END
  WHERE (length(phone_norm) = 14 AND substr(phone_norm, 1, 5) = '00966')
     OR (length(phone_norm) = 12 AND substr(phone_norm, 1, 3) = '966')
     OR (length(phone_norm) = 9 AND substr(phone_norm, 1, 1) = '5');
  ''',

  // v10: أساس الوحدات المتعددة والدفعات والمستودعات مع ترحيل آمن للأرصدة القديمة.
  '''
  ALTER TABLE products ADD COLUMN qty_milli INTEGER NOT NULL DEFAULT 0;
  UPDATE products SET qty_milli = qty * 1000;

  ALTER TABLE stock_moves ADD COLUMN qty_change_milli INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE stock_moves ADD COLUMN qty_after_milli INTEGER NOT NULL DEFAULT 0;
  UPDATE stock_moves
  SET qty_change_milli = qty_change * 1000,
      qty_after_milli = qty_after * 1000;

  ALTER TABLE sale_items ADD COLUMN qty_milli INTEGER NOT NULL DEFAULT 0;
  UPDATE sale_items SET qty_milli = qty * 1000;
  ALTER TABLE purchase_items ADD COLUMN qty_milli INTEGER NOT NULL DEFAULT 0;
  UPDATE purchase_items SET qty_milli = qty * 1000;

  CREATE TABLE warehouses (
    id           TEXT PRIMARY KEY,
    name         TEXT NOT NULL,
    code         TEXT NOT NULL UNIQUE,
    is_default   INTEGER NOT NULL DEFAULT 0 CHECK (is_default IN (0, 1)),
    active       INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
    created_at   TEXT NOT NULL,
    updated_at   TEXT NOT NULL
  );
  INSERT INTO warehouses(id, name, code, is_default, active, created_at, updated_at)
  VALUES('default-warehouse', 'المستودع الرئيسي', 'MAIN', 1, 1, datetime('now'), datetime('now'));

  CREATE TABLE product_units (
    id              TEXT PRIMARY KEY,
    product_id      TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    name            TEXT NOT NULL,
    dimension       TEXT NOT NULL CHECK (dimension IN ('count', 'mass', 'volume', 'length')),
    factor_milli    INTEGER NOT NULL CHECK (factor_milli > 0),
    barcode         TEXT UNIQUE,
    price_cents     INTEGER CHECK (price_cents IS NULL OR price_cents >= 0),
    is_base         INTEGER NOT NULL DEFAULT 0 CHECK (is_base IN (0, 1)),
    active          INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
    created_at      TEXT NOT NULL,
    updated_at      TEXT NOT NULL,
    UNIQUE(product_id, name)
  );
  CREATE UNIQUE INDEX idx_product_units_one_base
    ON product_units(product_id) WHERE is_base = 1;
  CREATE INDEX idx_product_units_product ON product_units(product_id, active);

  CREATE TABLE product_batches (
    id              TEXT PRIMARY KEY,
    product_id      TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    warehouse_id    TEXT NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,
    batch_number    TEXT NOT NULL,
    manufacture_date TEXT,
    expiry_date     TEXT,
    received_qty_milli INTEGER NOT NULL CHECK (received_qty_milli >= 0),
    qty_milli       INTEGER NOT NULL CHECK (qty_milli >= 0),
    cost_cents      INTEGER NOT NULL CHECK (cost_cents >= 0),
    status          TEXT NOT NULL DEFAULT 'active'
                    CHECK (status IN ('active', 'quarantined', 'damaged', 'expired', 'closed')),
    source_type     TEXT,
    source_id       TEXT,
    created_by      TEXT REFERENCES users(id),
    created_at      TEXT NOT NULL,
    updated_at      TEXT NOT NULL,
    UNIQUE(product_id, warehouse_id, batch_number)
  );
  CREATE INDEX idx_product_batches_fefo
    ON product_batches(product_id, warehouse_id, status, expiry_date, created_at);
  CREATE INDEX idx_product_batches_expiry
    ON product_batches(expiry_date) WHERE status = 'active';

  CREATE TABLE warehouse_stock (
    warehouse_id    TEXT NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,
    product_id      TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    qty_milli       INTEGER NOT NULL DEFAULT 0,
    updated_at      TEXT NOT NULL,
    PRIMARY KEY(warehouse_id, product_id)
  );
  INSERT INTO warehouse_stock(warehouse_id, product_id, qty_milli, updated_at)
  SELECT 'default-warehouse', id, qty_milli, updated_at FROM products;

  ALTER TABLE stock_moves ADD COLUMN warehouse_id TEXT REFERENCES warehouses(id);
  ALTER TABLE stock_moves ADD COLUMN batch_id TEXT REFERENCES product_batches(id);
  ALTER TABLE stock_moves ADD COLUMN unit_id TEXT REFERENCES product_units(id);
  UPDATE stock_moves SET warehouse_id = 'default-warehouse';

  ALTER TABLE sale_items ADD COLUMN product_unit_id TEXT REFERENCES product_units(id);
  ALTER TABLE sale_items ADD COLUMN batch_allocations TEXT NOT NULL DEFAULT '[]';
  ALTER TABLE purchase_items ADD COLUMN product_unit_id TEXT REFERENCES product_units(id);
  ALTER TABLE purchase_items ADD COLUMN batch_id TEXT REFERENCES product_batches(id);

  CREATE INDEX idx_stock_moves_warehouse ON stock_moves(warehouse_id, product_id, id);
  CREATE INDEX idx_warehouse_stock_product ON warehouse_stock(product_id, warehouse_id);
  ''',

  // v11: دليل الحسابات ودفتر اليومية المزدوج غير القابل للتعديل.
  '''
  CREATE TABLE accounts (
    id              TEXT PRIMARY KEY,
    code            TEXT NOT NULL UNIQUE,
    name            TEXT NOT NULL,
    parent_id       TEXT REFERENCES accounts(id) ON DELETE RESTRICT,
    account_type    TEXT NOT NULL CHECK (account_type IN ('asset', 'liability', 'equity', 'revenue', 'contra_revenue', 'cogs', 'expense')),
    normal_balance  TEXT NOT NULL CHECK (normal_balance IN ('debit', 'credit')),
    is_active       INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
    allow_posting   INTEGER NOT NULL DEFAULT 1 CHECK (allow_posting IN (0, 1)),
    created_at      TEXT NOT NULL,
    updated_at      TEXT NOT NULL
  );
  CREATE INDEX idx_accounts_parent ON accounts(parent_id, code);

  CREATE TABLE journal_entries (
    id              TEXT PRIMARY KEY,
    entry_no        INTEGER NOT NULL UNIQUE,
    entry_date      TEXT NOT NULL,
    description     TEXT NOT NULL,
    source_type     TEXT NOT NULL,
    source_id       TEXT NOT NULL,
    status          TEXT NOT NULL DEFAULT 'posted' CHECK (status IN ('posted', 'reversed')),
    reversal_of     TEXT REFERENCES journal_entries(id),
    user_id         TEXT REFERENCES users(id),
    created_at      TEXT NOT NULL,
    UNIQUE(source_type, source_id)
  );
  CREATE INDEX idx_journal_entries_date ON journal_entries(entry_date, entry_no);
  CREATE INDEX idx_journal_entries_source ON journal_entries(source_type, source_id);

  CREATE TABLE journal_lines (
    id              TEXT PRIMARY KEY,
    entry_id        TEXT NOT NULL REFERENCES journal_entries(id) ON DELETE RESTRICT,
    line_no         INTEGER NOT NULL,
    account_id      TEXT NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
    description     TEXT,
    debit_cents     INTEGER NOT NULL DEFAULT 0 CHECK (debit_cents >= 0),
    credit_cents    INTEGER NOT NULL DEFAULT 0 CHECK (credit_cents >= 0),
    CHECK ((debit_cents > 0 AND credit_cents = 0) OR (credit_cents > 0 AND debit_cents = 0)),
    UNIQUE(entry_id, line_no)
  );
  CREATE INDEX idx_journal_lines_account ON journal_lines(account_id, entry_id);

  INSERT INTO accounts(id, code, name, parent_id, account_type, normal_balance, allow_posting, created_at, updated_at) VALUES
    ('acc-1000', '1000', 'الأصول', NULL, 'asset', 'debit', 0, datetime('now'), datetime('now')),
    ('acc-1100', '1100', 'الصندوق', 'acc-1000', 'asset', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-1200', '1200', 'البنوك', 'acc-1000', 'asset', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-1300', '1300', 'المخزون', 'acc-1000', 'asset', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-1400', '1400', 'العملاء', 'acc-1000', 'asset', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-1500', '1500', 'موردون مدفوع لهم مقدماً', 'acc-1000', 'asset', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-1600', '1600', 'الأصول الثابتة', 'acc-1000', 'asset', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-2000', '2000', 'الالتزامات', NULL, 'liability', 'credit', 0, datetime('now'), datetime('now')),
    ('acc-2100', '2100', 'الموردون', 'acc-2000', 'liability', 'credit', 1, datetime('now'), datetime('now')),
    ('acc-2200', '2200', 'مصروفات مستحقة', 'acc-2000', 'liability', 'credit', 1, datetime('now'), datetime('now')),
    ('acc-3000', '3000', 'حقوق الملكية', NULL, 'equity', 'credit', 0, datetime('now'), datetime('now')),
    ('acc-3100', '3100', 'رأس المال', 'acc-3000', 'equity', 'credit', 1, datetime('now'), datetime('now')),
    ('acc-3200', '3200', 'الأرباح المحتجزة', 'acc-3000', 'equity', 'credit', 1, datetime('now'), datetime('now')),
    ('acc-3300', '3300', 'نتيجة الفترة', 'acc-3000', 'equity', 'credit', 1, datetime('now'), datetime('now')),
    ('acc-4000', '4000', 'الإيرادات', NULL, 'revenue', 'credit', 0, datetime('now'), datetime('now')),
    ('acc-4100', '4100', 'مبيعات التجزئة', 'acc-4000', 'revenue', 'credit', 1, datetime('now'), datetime('now')),
    ('acc-4200', '4200', 'إيرادات أخرى', 'acc-4000', 'revenue', 'credit', 1, datetime('now'), datetime('now')),
    ('acc-4300', '4300', 'مردودات المبيعات', 'acc-4000', 'contra_revenue', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-5000', '5000', 'تكلفة المبيعات', NULL, 'cogs', 'debit', 0, datetime('now'), datetime('now')),
    ('acc-5100', '5100', 'تكلفة البضاعة المباعة', 'acc-5000', 'cogs', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-6000', '6000', 'المصروفات', NULL, 'expense', 'debit', 0, datetime('now'), datetime('now')),
    ('acc-6100', '6100', 'الإيجار', 'acc-6000', 'expense', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-6200', '6200', 'الرواتب', 'acc-6000', 'expense', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-6300', '6300', 'الكهرباء', 'acc-6000', 'expense', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-6400', '6400', 'النقل', 'acc-6000', 'expense', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-6500', '6500', 'الصيانة', 'acc-6000', 'expense', 'debit', 1, datetime('now'), datetime('now')),
    ('acc-6900', '6900', 'مصروفات تشغيلية أخرى', 'acc-6000', 'expense', 'debit', 1, datetime('now'), datetime('now'));
  ''',

  // v12: توثيق كميات الأساس والدفعات التي استهلكها البيع والدفعات التي أعادها المرتجع.
  '''
  ALTER TABLE sale_items ADD COLUMN base_qty_milli INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE sale_items ADD COLUMN returned_qty_milli INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE sale_items ADD COLUMN returned_batch_allocations TEXT NOT NULL DEFAULT '[]';
  UPDATE sale_items
  SET base_qty_milli = qty * 1000,
      returned_qty_milli = returned_qty * 1000;
  ''',

  // v13: فصل كمية الوحدة المباعة عن كمية الأساس المرتجعة لدعم البيع الكسري والتعبئة.
  '''
  ALTER TABLE sale_items ADD COLUMN returned_base_qty_milli INTEGER NOT NULL DEFAULT 0;
  UPDATE sale_items SET returned_base_qty_milli = returned_qty * 1000;
  ''',

  // v14: idempotency keys and durable local outbox for commercial operations.
  '''
  ALTER TABLE sales ADD COLUMN idempotency_key TEXT;
  CREATE UNIQUE INDEX idx_sales_idempotency ON sales(idempotency_key) WHERE idempotency_key IS NOT NULL;
  ALTER TABLE purchases ADD COLUMN idempotency_key TEXT;
  CREATE UNIQUE INDEX idx_purchases_idempotency ON purchases(idempotency_key) WHERE idempotency_key IS NOT NULL;

  CREATE TABLE sync_outbox (
    id              TEXT PRIMARY KEY,
    event_type      TEXT NOT NULL,
    entity_id       TEXT NOT NULL,
    payload_json    TEXT NOT NULL,
    status          TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'processing', 'synced', 'failed')),
    attempts        INTEGER NOT NULL DEFAULT 0,
    last_error      TEXT,
    created_at      TEXT NOT NULL,
    updated_at      TEXT NOT NULL,
    synced_at       TEXT,
    UNIQUE(event_type, entity_id)
  );
  CREATE INDEX idx_sync_outbox_pending ON sync_outbox(status, created_at);
  ''',

  // v15: حفظ كمية الأساس وتكلفة الأساس في كل بند شراء متعدد الوحدات.
  '''
  ALTER TABLE purchase_items ADD COLUMN base_qty_milli INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE purchase_items ADD COLUMN base_unit_cost_cents INTEGER NOT NULL DEFAULT 0;
  UPDATE purchase_items
  SET base_qty_milli = qty * 1000,
      base_unit_cost_cents = unit_cost_cents;
  ''',

  // v16: مستندات تحويل المخزون بين المستودعات وسجل بنود التحويل.
  '''
  CREATE TABLE inventory_transfers (
    id                  TEXT PRIMARY KEY,
    transfer_no         INTEGER NOT NULL UNIQUE,
    from_warehouse_id   TEXT NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,
    to_warehouse_id     TEXT NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,
    status              TEXT NOT NULL DEFAULT 'posted' CHECK (status IN ('posted', 'reversed')),
    note                TEXT,
    user_id             TEXT REFERENCES users(id),
    created_at          TEXT NOT NULL,
    CHECK (from_warehouse_id <> to_warehouse_id)
  );
  CREATE INDEX idx_inventory_transfers_date ON inventory_transfers(created_at, transfer_no);

  CREATE TABLE inventory_transfer_items (
    id                  TEXT PRIMARY KEY,
    transfer_id         TEXT NOT NULL REFERENCES inventory_transfers(id) ON DELETE RESTRICT,
    product_id          TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    source_batch_id     TEXT REFERENCES product_batches(id) ON DELETE RESTRICT,
    destination_batch_id TEXT REFERENCES product_batches(id) ON DELETE RESTRICT,
    quantity_milli      INTEGER NOT NULL CHECK (quantity_milli > 0)
  );
  CREATE INDEX idx_transfer_items_transfer ON inventory_transfer_items(transfer_id);
  CREATE INDEX idx_transfer_items_product ON inventory_transfer_items(product_id);
  ''',

  // v17: مستندات الجرد الفعلي مع لقطة رصيد تمنع اعتماد عدّ قديم بعد حركة جديدة.
  '''
  CREATE TABLE inventory_counts (
    id              TEXT PRIMARY KEY,
    count_no        INTEGER NOT NULL UNIQUE,
    warehouse_id    TEXT NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,
    status          TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'approved', 'cancelled')),
    note            TEXT,
    created_by      TEXT REFERENCES users(id),
    approved_by     TEXT REFERENCES users(id),
    created_at      TEXT NOT NULL,
    approved_at     TEXT
  );
  CREATE INDEX idx_inventory_counts_date ON inventory_counts(created_at, count_no);

  CREATE TABLE inventory_count_items (
    id                  TEXT PRIMARY KEY,
    count_id            TEXT NOT NULL REFERENCES inventory_counts(id) ON DELETE RESTRICT,
    product_id          TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    expected_qty_milli  INTEGER NOT NULL,
    expected_updated_at TEXT,
    actual_qty_milli    INTEGER CHECK (actual_qty_milli IS NULL OR actual_qty_milli >= 0),
    difference_qty_milli INTEGER,
    cost_cents          INTEGER NOT NULL DEFAULT 0,
    UNIQUE(count_id, product_id)
  );
  CREATE INDEX idx_inventory_count_items_count ON inventory_count_items(count_id);
  ''',

  // v18: مستندات مرتجعات المشتريات وربط الكميات المرتجعة ببنود وفواتير الموردين.
  '''
  ALTER TABLE purchase_items ADD COLUMN returned_qty_milli INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE purchase_items ADD COLUMN returned_base_qty_milli INTEGER NOT NULL DEFAULT 0;

  CREATE TABLE purchase_returns (
    id              TEXT PRIMARY KEY,
    return_no       INTEGER NOT NULL UNIQUE,
    purchase_id     TEXT NOT NULL REFERENCES purchases(id) ON DELETE RESTRICT,
    supplier_id     TEXT REFERENCES suppliers(id) ON DELETE RESTRICT,
    total_cents     INTEGER NOT NULL CHECK (total_cents >= 0),
    note            TEXT,
    user_id         TEXT REFERENCES users(id),
    created_at      TEXT NOT NULL,
    idempotency_key TEXT UNIQUE
  );
  CREATE INDEX idx_purchase_returns_purchase ON purchase_returns(purchase_id, return_no);

  CREATE TABLE purchase_return_items (
    id                      TEXT PRIMARY KEY,
    purchase_return_id      TEXT NOT NULL REFERENCES purchase_returns(id) ON DELETE RESTRICT,
    purchase_item_id        TEXT NOT NULL REFERENCES purchase_items(id) ON DELETE RESTRICT,
    product_id              TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    batch_id                TEXT REFERENCES product_batches(id) ON DELETE RESTRICT,
    quantity_milli          INTEGER NOT NULL CHECK (quantity_milli > 0),
    base_quantity_milli     INTEGER NOT NULL CHECK (base_quantity_milli > 0),
    unit_cost_cents         INTEGER NOT NULL CHECK (unit_cost_cents >= 0),
    base_unit_cost_cents    INTEGER NOT NULL CHECK (base_unit_cost_cents >= 0)
  );
  CREATE INDEX idx_purchase_return_items_return ON purchase_return_items(purchase_return_id);
  ''',

  // v19: فرض تفرد الباركود عبر جدول المنتجات ووحدات التعبئة على مستوى SQLite.
  '''
  CREATE TRIGGER trg_products_barcode_unique_units_insert
  BEFORE INSERT ON products
  WHEN NEW.barcode IS NOT NULL AND EXISTS (SELECT 1 FROM product_units WHERE barcode = NEW.barcode)
  BEGIN SELECT RAISE(ABORT, 'barcode already assigned to a product unit'); END;

  CREATE TRIGGER trg_products_barcode_unique_units_update
  BEFORE UPDATE OF barcode ON products
  WHEN NEW.barcode IS NOT NULL AND EXISTS (SELECT 1 FROM product_units WHERE barcode = NEW.barcode)
  BEGIN SELECT RAISE(ABORT, 'barcode already assigned to a product unit'); END;

  CREATE TRIGGER trg_product_units_barcode_unique_products_insert
  BEFORE INSERT ON product_units
  WHEN NEW.barcode IS NOT NULL AND EXISTS (SELECT 1 FROM products WHERE barcode = NEW.barcode)
  BEGIN SELECT RAISE(ABORT, 'barcode already assigned to a product'); END;

  CREATE TRIGGER trg_product_units_barcode_unique_products_update
  BEFORE UPDATE OF barcode ON product_units
  WHEN NEW.barcode IS NOT NULL AND EXISTS (SELECT 1 FROM products WHERE barcode = NEW.barcode)
  BEGIN SELECT RAISE(ABORT, 'barcode already assigned to a product'); END;
  ''',


  // v20: مستندات مرتجعات البيع وبنودها مع مفتاح منع التكرار.
  '''
  CREATE TABLE sale_returns (
    id                TEXT PRIMARY KEY,
    return_no         INTEGER NOT NULL UNIQUE,
    sale_id           TEXT NOT NULL REFERENCES sales(id) ON DELETE RESTRICT,
    total_cents       INTEGER NOT NULL CHECK (total_cents >= 0),
    cash_back_cents   INTEGER NOT NULL DEFAULT 0 CHECK (cash_back_cents >= 0),
    payment_method    TEXT NOT NULL,
    idempotency_key   TEXT UNIQUE,
    note              TEXT,
    user_id           TEXT REFERENCES users(id),
    created_at        TEXT NOT NULL
  );
  CREATE INDEX idx_sale_returns_sale ON sale_returns(sale_id, return_no);

  CREATE TABLE sale_return_items (
    id                         TEXT PRIMARY KEY,
    sale_return_id             TEXT NOT NULL REFERENCES sale_returns(id) ON DELETE RESTRICT,
    sale_item_id               TEXT NOT NULL REFERENCES sale_items(id) ON DELETE RESTRICT,
    product_id                 TEXT REFERENCES products(id) ON DELETE RESTRICT,
    quantity_milli             INTEGER NOT NULL CHECK (quantity_milli > 0),
    base_quantity_milli        INTEGER NOT NULL CHECK (base_quantity_milli >= 0),
    unit_price_cents           INTEGER NOT NULL CHECK (unit_price_cents >= 0),
    cost_cents                 INTEGER NOT NULL CHECK (cost_cents >= 0),
    returned_batch_allocations TEXT NOT NULL DEFAULT '[]'
  );
  CREATE INDEX idx_sale_return_items_return ON sale_return_items(sale_return_id);
  CREATE INDEX idx_sale_return_items_sale_item ON sale_return_items(sale_item_id);
  ''',


  // v21: ترحيل المرتجعات القديمة المسجلة في العدادات التجميعية إلى مستندات.
  // لا نخترع تاريخ المرتجع أو وسيلة الدفع؛ وقت الإنشاء هو وقت الترحيل،
  // ووسيلة الدفع تبقى legacy_unknown حتى لا تُنسب حركة نقدية إلى وسيلة خاطئة.
  '''
  WITH legacy AS (
    SELECT
      s.id AS sale_id,
      MAX(0, s.returned_cents - COALESCE((
        SELECT SUM(sr.total_cents) FROM sale_returns sr WHERE sr.sale_id = s.id
      ), 0)) AS remaining_value,
      MAX(0, COALESCE((
        SELECT SUM(CASE WHEN cm.amount_cents < 0 THEN -cm.amount_cents ELSE cm.amount_cents END)
        FROM cash_moves cm
        WHERE cm.type = 'sale_refund' AND cm.ref_type = 'sale' AND cm.ref_id = s.id
      ), 0) - COALESCE((
        SELECT SUM(sr.cash_back_cents) FROM sale_returns sr WHERE sr.sale_id = s.id
      ), 0)) AS remaining_cash_back
    FROM sales s
    WHERE s.returned_cents > COALESCE((
      SELECT SUM(sr.total_cents) FROM sale_returns sr WHERE sr.sale_id = s.id
    ), 0)
       OR EXISTS (
         SELECT 1 FROM sale_items si
         WHERE si.sale_id = s.id
           AND COALESCE(si.returned_qty_milli, si.returned_qty * 1000) >
             COALESCE((SELECT SUM(sri.quantity_milli) FROM sale_return_items sri WHERE sri.sale_item_id = si.id), 0)
       )
  ),
  numbered AS (
    SELECT legacy.*, ROW_NUMBER() OVER (ORDER BY sale_id) AS rn
    FROM legacy
  )
  INSERT INTO sale_returns(
    id, return_no, sale_id, total_cents, cash_back_cents, payment_method,
    idempotency_key, note, user_id, created_at
  )
  SELECT
    'legacy-pre-v20-' || sale_id,
    (SELECT COALESCE(MAX(return_no), 0) FROM sale_returns) + rn,
    sale_id,
    remaining_value,
    remaining_cash_back,
    'legacy_unknown',
    NULL,
    'ترحيل آلي من عدادات المرتجعات القديمة قبل v20؛ لا تتوفر تفاصيل تاريخ المرتجع أو وسيلة الاسترداد الأصلية.',
    NULL,
    datetime('now')
  FROM numbered;

  INSERT INTO sale_return_items(
    id, sale_return_id, sale_item_id, product_id, quantity_milli,
    base_quantity_milli, unit_price_cents, cost_cents, returned_batch_allocations
  )
  SELECT
    'legacy-pre-v20-item-' || si.id,
    sr.id,
    si.id,
    si.product_id,
    MAX(0, COALESCE(si.returned_qty_milli, si.returned_qty * 1000) -
      COALESCE((SELECT SUM(sri.quantity_milli) FROM sale_return_items sri WHERE sri.sale_item_id = si.id), 0)),
    MAX(0, (CASE WHEN COALESCE(si.returned_base_qty_milli, 0) > 0
      THEN si.returned_base_qty_milli
      ELSE COALESCE(si.returned_qty_milli, si.returned_qty * 1000)
    END) - COALESCE((SELECT SUM(sri.base_quantity_milli) FROM sale_return_items sri WHERE sri.sale_item_id = si.id), 0)),
    si.unit_price_cents,
    si.cost_cents,
    COALESCE(si.returned_batch_allocations, '[]')
  FROM sale_items si
  JOIN sale_returns sr ON sr.id = 'legacy-pre-v20-' || si.sale_id
  WHERE COALESCE(si.returned_qty_milli, si.returned_qty * 1000) >
    COALESCE((SELECT SUM(sri.quantity_milli) FROM sale_return_items sri WHERE sri.sale_item_id = si.id), 0);
  ''',

  // v22: تسويات المبالغ التي يردها المورد فعلياً بعد مستند مرتجع الشراء.
  '''
  CREATE TABLE supplier_refunds (
    id                  TEXT PRIMARY KEY,
    supplier_id         TEXT NOT NULL REFERENCES suppliers(id) ON DELETE RESTRICT,
    purchase_return_id  TEXT NOT NULL REFERENCES purchase_returns(id) ON DELETE RESTRICT,
    amount_cents        INTEGER NOT NULL CHECK (amount_cents > 0),
    method              TEXT NOT NULL,
    idempotency_key     TEXT UNIQUE,
    note                TEXT,
    user_id             TEXT REFERENCES users(id),
    created_at          TEXT NOT NULL
  );
  CREATE INDEX idx_supplier_refunds_supplier ON supplier_refunds(supplier_id, created_at);
  CREATE INDEX idx_supplier_refunds_return ON supplier_refunds(purchase_return_id, created_at);
  ''',

  // v23: سجل idempotency موحد لعمليات API المالية والمخزنية.
  // يُحفظ مع المستند داخل المعاملة نفسها؛ نفس المفتاح مع payload مختلف يُرفض.
  '''
  CREATE TABLE idempotency_requests (
    scope           TEXT NOT NULL,
    request_key     TEXT NOT NULL,
    request_json    TEXT NOT NULL,
    response_json   TEXT NOT NULL,
    created_at      TEXT NOT NULL,
    PRIMARY KEY(scope, request_key)
  );
  CREATE INDEX idx_idempotency_created ON idempotency_requests(created_at);
  ''',


  // v24: حساب مسحوبات المالك المقابل لحركات السحب اليدوي من الخزنة.
  '''
  INSERT INTO accounts(id, code, name, parent_id, account_type, normal_balance, is_active, allow_posting, created_at, updated_at)
  VALUES('acc-3400', '3400', 'مسحوبات المالك', 'acc-3000', 'equity', 'debit', 1, 1, datetime('now'), datetime('now'));
  ''',


  // v25: فصل النقدية المحفوظة خارج درج نقطة البيع عن رصيد الدرج اليومي.
  '''
  INSERT INTO accounts(id, code, name, parent_id, account_type, normal_balance, is_active, allow_posting, created_at, updated_at)
  VALUES('acc-1110', '1110', 'نقدية محفوظة بالخزنة', 'acc-1000', 'asset', 'debit', 1, 1, datetime('now'), datetime('now'));

  -- Existing closed sessions previously carried cash out of the drawer without
  -- an explicit asset-to-asset transfer. Reclassify the counted-minus-kept
  -- amount so the historical drawer and safe subledgers agree with the GL.
  WITH transfers AS (
    SELECT r.id AS session_id,
      'legacy-cash-safe-' || r.id AS move_id,
      MAX(0, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0) - COALESCE(r.kept_cash_cents, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0))) AS amount_cents,
      r.closed_at AS moved_at,
      r.closed_by AS user_id
    FROM register_sessions r
    WHERE r.closed_at IS NOT NULL
      AND COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0) > COALESCE(r.kept_cash_cents, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0))
      AND NOT EXISTS (
        SELECT 1 FROM cash_moves cm
        WHERE cm.type = 'cash_to_safe' AND cm.ref_type = 'register_session' AND cm.ref_id = r.id
      )
  )
  INSERT INTO cash_moves(id, session_id, type, amount_cents, method, category, ref_type, ref_id, note, user_id, created_at)
  SELECT move_id, session_id, 'cash_to_safe', -amount_cents, 'cash', NULL, 'register_session', session_id,
    'ترحيل نقدية تاريخية من الدرج إلى الخزنة الآمنة', user_id, moved_at
  FROM transfers WHERE amount_cents > 0;

  WITH transfers AS (
    SELECT r.id AS session_id,
      'legacy-cash-safe-' || r.id AS entry_id,
      MAX(0, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0) - COALESCE(r.kept_cash_cents, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0))) AS amount_cents,
      r.closed_at AS moved_at,
      r.closed_by AS user_id,
      ROW_NUMBER() OVER (ORDER BY r.closed_at, r.id) AS rn
    FROM register_sessions r
    WHERE r.closed_at IS NOT NULL
      AND COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0) > COALESCE(r.kept_cash_cents, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0))
      AND EXISTS (
        SELECT 1 FROM cash_moves cm
        WHERE cm.type = 'cash_to_safe' AND cm.ref_type = 'register_session' AND cm.ref_id = r.id
          AND cm.id = 'legacy-cash-safe-' || r.id
      )
  )
  INSERT INTO journal_entries(id, entry_no, entry_date, description, source_type, source_id, status, user_id, created_at)
  SELECT entry_id, (SELECT COALESCE(MAX(entry_no), 0) FROM journal_entries) + rn,
    substr(moved_at, 1, 10), 'ترحيل نقدية محفوظة تاريخية من الوردية ' || session_id,
    'cash_to_safe', entry_id, 'posted', user_id, moved_at
  FROM transfers WHERE amount_cents > 0
    AND NOT EXISTS (SELECT 1 FROM journal_entries e WHERE e.source_type = 'cash_to_safe' AND e.source_id = entry_id);

  INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents)
  SELECT 'legacy-cash-safe-debit-' || r.id, 'legacy-cash-safe-' || r.id, 1, 'acc-1110',
    'نقدية محفوظة بالخزنة', MAX(0, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0) - COALESCE(r.kept_cash_cents, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0))), 0
  FROM register_sessions r
  WHERE r.closed_at IS NOT NULL
    AND EXISTS (SELECT 1 FROM journal_entries e WHERE e.id = 'legacy-cash-safe-' || r.id AND e.source_type = 'cash_to_safe')
    AND NOT EXISTS (SELECT 1 FROM journal_lines l WHERE l.id = 'legacy-cash-safe-debit-' || r.id);

  INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents)
  SELECT 'legacy-cash-safe-credit-' || r.id, 'legacy-cash-safe-' || r.id, 2, 'acc-1100',
    'تخفيض نقدية درج نقطة البيع', 0, MAX(0, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0) - COALESCE(r.kept_cash_cents, COALESCE(r.counted_cash_cents, r.expected_cash_cents, 0)))
  FROM register_sessions r
  WHERE r.closed_at IS NOT NULL
    AND EXISTS (SELECT 1 FROM journal_entries e WHERE e.id = 'legacy-cash-safe-' || r.id AND e.source_type = 'cash_to_safe')
    AND NOT EXISTS (SELECT 1 FROM journal_lines l WHERE l.id = 'legacy-cash-safe-credit-' || r.id);
  ''',


  // v26: حساب إيراد خدمات الصيانة وسلف العملاء لقيود دورة التذاكر.
  '''
  INSERT INTO accounts(id, code, name, parent_id, account_type, normal_balance, is_active, allow_posting, created_at, updated_at)
  VALUES('acc-2300', '2300', 'دفعات مقدمة من العملاء', 'acc-2000', 'liability', 'credit', 1, 1, datetime('now'), datetime('now'));
  INSERT INTO accounts(id, code, name, parent_id, account_type, normal_balance, is_active, allow_posting, created_at, updated_at)
  VALUES('acc-4400', '4400', 'إيرادات خدمات الصيانة', 'acc-4000', 'revenue', 'credit', 1, 1, datetime('now'), datetime('now'));

  -- Backfill historical repair payment/refund events into the double-entry ledger.
  WITH pending AS (
    SELECT
      'legacy-repair-payment-' || p.id AS entry_id,
      CASE WHEN p.amount_cents < 0 THEN 'repair_refund' ELSE 'repair_payment' END AS source_type,
      p.id AS source_id,
      substr(p.created_at, 1, 10) AS entry_date,
      'ترحيل دفعة صيانة تاريخية للتذكرة ' || p.ticket_id AS description,
      p.user_id AS user_id
    FROM payments p
    JOIN tickets t ON t.id = p.ticket_id
    WHERE p.amount_cents <> 0
      AND NOT EXISTS (
        SELECT 1 FROM journal_entries e
        WHERE e.source_type IN ('repair_payment', 'repair_refund') AND e.source_id = p.id
      )
    UNION ALL
    SELECT
      'legacy-repair-delivery-' || t.id,
      'repair_delivery',
      t.id,
      substr(t.delivered_at, 1, 10),
      'ترحيل إيراد صيانة تاريخي للتذكرة ' || t.id,
      t.delivered_by
    FROM tickets t
    WHERE t.status = 'delivered' AND t.delivered_at IS NOT NULL AND COALESCE(t.final_cents, 0) > 0
      AND NOT EXISTS (
        SELECT 1 FROM journal_entries e WHERE e.source_type = 'repair_delivery' AND e.source_id = t.id
      )
  ),
  numbered AS (
    SELECT pending.*, ROW_NUMBER() OVER (ORDER BY entry_date, entry_id) AS rn FROM pending
  )
  INSERT INTO journal_entries(id, entry_no, entry_date, description, source_type, source_id, status, user_id, created_at)
  SELECT entry_id, (SELECT COALESCE(MAX(entry_no), 0) FROM journal_entries) + rn,
    entry_date, description, source_type, source_id, 'posted', user_id, datetime('now')
  FROM numbered;

  INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents)
  SELECT
    'legacy-repair-payment-debit-' || p.id,
    'legacy-repair-payment-' || p.id,
    1,
    CASE WHEN p.amount_cents > 0 THEN
      CASE WHEN p.method = 'cash' THEN 'acc-1100' ELSE 'acc-1200' END
    ELSE
      CASE WHEN t.status = 'delivered' AND t.delivered_at IS NOT NULL AND p.created_at > t.delivered_at THEN 'acc-4300' ELSE 'acc-2300' END
    END,
    'مدين دفعة صيانة تاريخية',
    ABS(p.amount_cents),
    0
  FROM payments p
  JOIN tickets t ON t.id = p.ticket_id
  WHERE p.amount_cents <> 0
    AND EXISTS (SELECT 1 FROM journal_entries e WHERE e.id = 'legacy-repair-payment-' || p.id)
    AND NOT EXISTS (SELECT 1 FROM journal_lines l WHERE l.id = 'legacy-repair-payment-debit-' || p.id);

  INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents)
  SELECT
    'legacy-repair-payment-credit-' || p.id,
    'legacy-repair-payment-' || p.id,
    2,
    CASE WHEN p.amount_cents > 0 THEN
      CASE WHEN t.status = 'delivered' AND t.delivered_at IS NOT NULL AND p.created_at > t.delivered_at THEN 'acc-1400' ELSE 'acc-2300' END
    ELSE
      CASE WHEN p.method = 'cash' THEN 'acc-1100' ELSE 'acc-1200' END
    END,
    'دائن دفعة صيانة تاريخية',
    0,
    ABS(p.amount_cents)
  FROM payments p
  JOIN tickets t ON t.id = p.ticket_id
  WHERE p.amount_cents <> 0
    AND EXISTS (SELECT 1 FROM journal_entries e WHERE e.id = 'legacy-repair-payment-' || p.id)
    AND NOT EXISTS (SELECT 1 FROM journal_lines l WHERE l.id = 'legacy-repair-payment-credit-' || p.id);

  INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents)
  SELECT
    'legacy-repair-delivery-advance-' || t.id,
    'legacy-repair-delivery-' || t.id,
    1,
    'acc-2300',
    'تسوية دفعات العميل المقدمة',
    MIN(MAX(COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id AND p.created_at <= t.delivered_at), 0), 0), t.final_cents),
    0
  FROM tickets t
  WHERE t.status = 'delivered' AND t.delivered_at IS NOT NULL AND COALESCE(t.final_cents, 0) > 0
    AND EXISTS (SELECT 1 FROM journal_entries e WHERE e.id = 'legacy-repair-delivery-' || t.id)
    AND MIN(MAX(COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id AND p.created_at <= t.delivered_at), 0), 0), t.final_cents) > 0;

  INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents)
  SELECT
    'legacy-repair-delivery-receivable-' || t.id,
    'legacy-repair-delivery-' || t.id,
    CASE WHEN MIN(MAX(COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id AND p.created_at <= t.delivered_at), 0), 0), t.final_cents) > 0 THEN 2 ELSE 1 END,
    'acc-1400',
    'المتبقي على العميل عند التسليم',
    t.final_cents - MIN(MAX(COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id AND p.created_at <= t.delivered_at), 0), 0), t.final_cents),
    0
  FROM tickets t
  WHERE t.status = 'delivered' AND t.delivered_at IS NOT NULL AND COALESCE(t.final_cents, 0) > 0
    AND EXISTS (SELECT 1 FROM journal_entries e WHERE e.id = 'legacy-repair-delivery-' || t.id)
    AND t.final_cents - MIN(MAX(COALESCE((SELECT SUM(p.amount_cents) FROM payments p WHERE p.ticket_id = t.id AND p.created_at <= t.delivered_at), 0), 0), t.final_cents) > 0;

  INSERT INTO journal_lines(id, entry_id, line_no, account_id, description, debit_cents, credit_cents)
  SELECT
    'legacy-repair-delivery-revenue-' || t.id,
    'legacy-repair-delivery-' || t.id,
    3,
    'acc-4400',
    'إيراد خدمات الصيانة',
    0,
    t.final_cents
  FROM tickets t
  WHERE t.status = 'delivered' AND t.delivered_at IS NOT NULL AND COALESCE(t.final_cents, 0) > 0
    AND EXISTS (SELECT 1 FROM journal_entries e WHERE e.id = 'legacy-repair-delivery-' || t.id)
    AND NOT EXISTS (SELECT 1 FROM journal_lines l WHERE l.id = 'legacy-repair-delivery-revenue-' || t.id);
  ''',

  // v27: دعم الجرد الفعلي على مستوى دفعات المنتج دون المساس بمستندات الجرد التاريخية.
  '''
  ALTER TABLE inventory_count_items
    ADD COLUMN batch_tracked INTEGER NOT NULL DEFAULT 0 CHECK (batch_tracked IN (0, 1));

  CREATE TABLE inventory_count_batch_items (
    id                    TEXT PRIMARY KEY,
    count_id              TEXT NOT NULL,
    product_id            TEXT NOT NULL,
    batch_id              TEXT NOT NULL REFERENCES product_batches(id) ON DELETE RESTRICT,
    expected_qty_milli    INTEGER NOT NULL CHECK (expected_qty_milli >= 0),
    expected_updated_at   TEXT NOT NULL,
    actual_qty_milli      INTEGER CHECK (actual_qty_milli IS NULL OR actual_qty_milli >= 0),
    difference_qty_milli  INTEGER,
    cost_cents            INTEGER NOT NULL DEFAULT 0 CHECK (cost_cents >= 0),
    UNIQUE(count_id, batch_id),
    FOREIGN KEY(count_id, product_id)
      REFERENCES inventory_count_items(count_id, product_id) ON DELETE RESTRICT
  );
  CREATE INDEX idx_inventory_count_batch_items_count
    ON inventory_count_batch_items(count_id, product_id);
  CREATE INDEX idx_inventory_count_batch_items_batch
    ON inventory_count_batch_items(batch_id);

  CREATE TRIGGER trg_inventory_count_batch_matches_snapshot_insert
  BEFORE INSERT ON inventory_count_batch_items
  WHEN NOT EXISTS (
    SELECT 1 FROM product_batches b
    JOIN inventory_counts c ON c.id = NEW.count_id
    WHERE b.id = NEW.batch_id
      AND b.product_id = NEW.product_id
      AND b.warehouse_id = c.warehouse_id
  )
  BEGIN SELECT RAISE(ABORT, 'count batch must match product and warehouse'); END;

  CREATE TRIGGER trg_inventory_count_batch_matches_snapshot_update
  BEFORE UPDATE OF count_id, product_id, batch_id ON inventory_count_batch_items
  WHEN NOT EXISTS (
    SELECT 1 FROM product_batches b
    JOIN inventory_counts c ON c.id = NEW.count_id
    WHERE b.id = NEW.batch_id
      AND b.product_id = NEW.product_id
      AND b.warehouse_id = c.warehouse_id
  )
  BEGIN SELECT RAISE(ABORT, 'count batch must match product and warehouse'); END;
  ''',

];
