# NASR MARKET PRO — Database Schema Inventory

**Baseline:** `main@5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Database engine:** SQLite  
**Schema source:** `source/lib/src/server/db.dart`

## Migration model

- Schema creation and upgrades are implemented in the centralized `db.dart` migration list.
- The migration list is append-only by project policy.
- The inspected source contains migration entries through v26 (27 list entries including the initial schema).
- Existing migration definitions are historical compatibility code. Never edit an old migration to represent a new schema.
- No migration was executed against a production database during this audit.
- Current schema version should be confirmed by opening a disposable copy and reading SQLite `user_version`; source list length alone is not proof of every deployed database's version.

## Tables directly observed in migration source

The following table names were found in the migration SQL. This is an initial source inventory, not yet a complete column/index/foreign-key catalog.

| Domain | Tables observed |
|---|---|
| Organization / access | `shop`, `branches`, `users`, `sessions`, `settings`, `audit_log` |
| Customers / legacy service | `customers`, `tickets`, `ticket_events`, `payments`, `messages`, `ticket_parts` |
| Catalog / stock | `products`, `stock_moves`, `units`, `warehouses`, `product_units`, `product_batches`, `warehouse_stock` |
| POS / cash | `register_sessions`, `sales`, `sale_items`, `cash_moves`, `customer_payments` |
| Procurement | `suppliers`, `purchases`, `purchase_items`, `supplier_payments`, `purchase_returns`, `purchase_return_items`, `supplier_refunds` |
| Wallets / services | `wallets`, `wallet_txns` |
| Files | `files` |
| Accounting | `accounts`, `journal_entries`, `journal_lines` |
| Integration / inventory control | `sync_outbox`, `inventory_transfers`, `inventory_transfer_items`, `inventory_counts`, `inventory_count_items` |
| Sales returns / idempotency | `sale_returns`, `sale_return_items`, `idempotency_requests` |

## Ownership is not yet enforced

The following is a provisional domain grouping only; final table ownership must be approved and recorded in Phase 2.

- Organization/access: shop, branches, users, sessions, settings, audit_log.
- Customers: customers, customer_payments.
- Catalog: products, units, product_units.
- Inventory: stock_moves, warehouses, product_batches, warehouse_stock, inventory_transfers, inventory_transfer_items, inventory_counts, inventory_count_items.
- Sales/POS: register_sessions, sales, sale_items, sale_returns, sale_return_items.
- Procurement/suppliers: suppliers, purchases, purchase_items, supplier_payments, purchase_returns, purchase_return_items, supplier_refunds.
- Cash: cash_moves.
- Wallet/service operations: wallets, wallet_txns.
- Accounting: accounts, journal_entries, journal_lines.
- Integration: sync_outbox, idempotency_requests.
- Legacy historical domain: tickets, ticket_events, payments, messages, ticket_parts. These must be preserved pending an explicit archival/data-retention decision.
- File metadata: files.

Some entities span domains (for example customer balances, cash movements, and journals). A domain owner must expose a contract rather than permit direct cross-module writes.

## Data integrity and financial sources of truth

Not yet fully proven from the selected source excerpts:
- Complete foreign-key inventory and whether enforcement is enabled on every connection.
- Unique constraints for all business identifiers and idempotency scopes.
- Exact source-of-truth rules for stock quantities, batch quantities, warehouse quantities, and valuation.
- Exact account/subledger reconciliation for all transaction types.
- Index coverage and query plans.
- Historical upgrade compatibility for every supported legacy schema.

These are required Phase 1 follow-up items. No assumptions should be treated as validated constraints.

## Mandatory safety constraints

- Never delete legacy tables or rows as part of UI/API removal.
- Never rewrite old migration SQL.
- New changes must use additive migrations with rollback/recovery design.
- Validate migrations on disposable copies of representative legacy databases.
- Never run migration or repair scripts against production without explicit owner approval.
- Backup restoration must be verified by data and financial reconciliation, not merely by successful archive extraction.

## Table inventory count

A source scan of the migration SQL found 45 distinct table declarations across the migration sequence. This includes legacy service/repair tables as well as current retail, inventory, procurement, cash, wallet, accounting, branch, and integration tables. The count is not evidence that a deployed database contains all 45 tables or that every foreign key/index is valid.



## Complete source-level catalog addendum — 2026-12-09

### Migration sequence

The `_migrations` constant in `source/lib/src/server/db.dart` contains 26 SQL migration entries, labeled v1 through v26. Descriptions as recorded in source:

| Version | Source comment |
|---|---|
| v1 | المحل، والفروع، والمستخدمين، والجلسات، والإعدادات، وسجل النشاط |
| v2 | العملاء، والأجهزة (الوصولات)، ومراحلها، والدفعات |
| v3 | الرسائل (واتساب اللي اتفتح، و SMS اللي في الطابور أو اتبعت) |
| v4 | موافقة العميل على تكلفة زيادة، ومعاد الاستلام، والمزامنة مع صفحة التتبع |
| v5 | نظام البيع: الأصناف، وحركة المخزون، والفواتير، والمرتجعات، والخزنة، وتحصيل الديون |
| v6 | الأجهزة بالـ IMEI (جديد ومستعمل)، والموردين والمشتريات، والمحافظ والخدمات |
| v7 | ضمان الصيانة ومرتجعاتها، وقطع الغيار المستخدمة في كل جهاز، وعمولات الفنيين، وتذكير العملاء |
| v8 | صور الأصناف والهواتف في المخزون |
| v9 | توحيد أرقام الهواتف السعودية المخزنة سابقاً بصيغة دولية أو محلية مختصرة. |
| v10 | أساس الوحدات المتعددة والدفعات والمستودعات مع ترحيل آمن للأرصدة القديمة. |
| v11 | دليل الحسابات ودفتر اليومية المزدوج غير القابل للتعديل. |
| v12 | توثيق كميات الأساس والدفعات التي استهلكها البيع والدفعات التي أعادها المرتجع. |
| v13 | فصل كمية الوحدة المباعة عن كمية الأساس المرتجعة لدعم البيع الكسري والتعبئة. |
| v14 | idempotency keys and durable local outbox for commercial operations. |
| v15 | حفظ كمية الأساس وتكلفة الأساس في كل بند شراء متعدد الوحدات. |
| v16 | مستندات تحويل المخزون بين المستودعات وسجل بنود التحويل. |
| v17 | مستندات الجرد الفعلي مع لقطة رصيد تمنع اعتماد عدّ قديم بعد حركة جديدة. |
| v18 | مستندات مرتجعات المشتريات وربط الكميات المرتجعة ببنود وفواتير الموردين. |
| v19 | فرض تفرد الباركود عبر جدول المنتجات ووحدات التعبئة على مستوى SQLite. |
| v20 | مستندات مرتجعات البيع وبنودها مع مفتاح منع التكرار. |
| v21 | ترحيل المرتجعات القديمة المسجلة في العدادات التجميعية إلى مستندات. |
| v22 | تسويات المبالغ التي يردها المورد فعلياً بعد مستند مرتجع الشراء. |
| v23 | سجل idempotency موحد لعمليات API المالية والمخزنية. |
| v24 | حساب مسحوبات المالك المقابل لحركات السحب اليدوي من الخزنة. |
| v25 | فصل النقدية المحفوظة خارج درج نقطة البيع عن رصيد الدرج اليومي. |
| v26 | حساب إيراد خدمات الصيانة وسلف العملاء لقيود دورة التذاكر. |

These are source migration labels. The actual deployed SQLite `user_version`, migration history on customer files, and effective schema were not read because no disposable database was opened. The list has 26 entries in the current source. Do not edit any historical entry.

### Tables and declared columns

The following catalog is parsed from the 45 `CREATE TABLE` declarations in the current source migration strings. It lists columns declared in each create statement; later `ALTER TABLE ADD COLUMN` changes are part of the migration history and must also be considered when determining the effective schema. Composite keys and checks are described in the original SQL; this list is not a live-database introspection.

| Table | Columns (name and declared type) | Inline foreign-key references |
|---|---|---|
| `shop` | id TEXT, name TEXT, phone TEXT, address TEXT, created_at TEXT | — |
| `branches` | id TEXT, name TEXT, phone TEXT, address TEXT, is_local INTEGER, created_at TEXT | — |
| `users` | id TEXT, branch_id TEXT, name TEXT, username TEXT, password_hash TEXT, role TEXT, active INTEGER, created_at TEXT, updated_at TEXT | branch_id → branches.id |
| `sessions` | token_hash TEXT, user_id TEXT, device_name TEXT, created_at TEXT, last_seen_at TEXT | user_id → users.id |
| `settings` | key TEXT, value TEXT | — |
| `audit_log` | id INTEGER, user_id TEXT, action TEXT, entity TEXT, entity_id TEXT, details TEXT, created_at TEXT | — |
| `customers` | id TEXT, name TEXT, phone TEXT, phone_norm TEXT, whatsapp TEXT, notes TEXT, created_at TEXT, updated_at TEXT | — |
| `tickets` | id TEXT, number INTEGER, branch_id TEXT, customer_id TEXT, device_type TEXT, brand TEXT, model TEXT, color TEXT, imei TEXT, problems TEXT, problem_desc TEXT, powers_on INTEGER, condition_flags TEXT, condition_notes TEXT, accessories TEXT, lock_type TEXT, lock_secret TEXT, estimated_cents INTEGER, final_cents INTEGER, due_at TEXT, technician_id TEXT, status TEXT, pickup_pin TEXT, public_token TEXT, created_by TEXT, created_at TEXT, updated_at TEXT, delivered_at TEXT, delivered_by TEXT | branch_id → branches.id; customer_id → customers.id; technician_id → users.id; created_by → users.id; delivered_by → users.id |
| `ticket_events` | id INTEGER, ticket_id TEXT, type TEXT, from_value TEXT, to_value TEXT, note TEXT, internal INTEGER, user_id TEXT, created_at TEXT | ticket_id → tickets.id; user_id → users.id |
| `payments` | id TEXT, ticket_id TEXT, amount_cents INTEGER, method TEXT, kind TEXT, note TEXT, user_id TEXT, created_at TEXT | ticket_id → tickets.id; user_id → users.id |
| `messages` | id TEXT, ticket_id TEXT, customer_id TEXT, phone TEXT, channel TEXT, event TEXT, body TEXT, status TEXT, error TEXT, claimed_by TEXT, claimed_at TEXT, user_id TEXT, created_at TEXT, sent_at TEXT | ticket_id → tickets.id; customer_id → customers.id; user_id → users.id |
| `products` | id TEXT, name TEXT, barcode TEXT, category TEXT, cost_cents INTEGER, price_cents INTEGER, qty INTEGER, low_stock INTEGER, track_stock INTEGER, serialized INTEGER, active INTEGER, notes TEXT, created_at TEXT, updated_at TEXT | — |
| `stock_moves` | id INTEGER, product_id TEXT, qty_change INTEGER, qty_after INTEGER, reason TEXT, ref_type TEXT, ref_id TEXT, note TEXT, user_id TEXT, created_at TEXT | product_id → products.id; user_id → users.id |
| `register_sessions` | id TEXT, branch_id TEXT, opened_by TEXT, opened_at TEXT, opening_cash_cents INTEGER, closed_by TEXT, closed_at TEXT, expected_cash_cents INTEGER, counted_cash_cents INTEGER, kept_cash_cents INTEGER, note TEXT | branch_id → branches.id; opened_by → users.id; closed_by → users.id |
| `sales` | id TEXT, number INTEGER, customer_id TEXT, session_id TEXT, subtotal_cents INTEGER, discount_cents INTEGER, total_cents INTEGER, paid_cents INTEGER, returned_cents INTEGER, note TEXT, user_id TEXT, created_at TEXT | customer_id → customers.id; session_id → register_sessions.id; user_id → users.id |
| `sale_items` | id TEXT, sale_id TEXT, product_id TEXT, name TEXT, qty INTEGER, unit_price_cents INTEGER, cost_cents INTEGER, returned_qty INTEGER | sale_id → sales.id; product_id → products.id |
| `cash_moves` | id TEXT, session_id TEXT, type TEXT, amount_cents INTEGER, method TEXT, category TEXT, ref_type TEXT, ref_id TEXT, note TEXT, user_id TEXT, created_at TEXT | session_id → register_sessions.id; user_id → users.id |
| `customer_payments` | id TEXT, customer_id TEXT, amount_cents INTEGER, method TEXT, note TEXT, user_id TEXT, created_at TEXT | customer_id → customers.id; user_id → users.id |
| `suppliers` | id TEXT, name TEXT, phone TEXT, notes TEXT, active INTEGER, created_at TEXT, updated_at TEXT | — |
| `purchases` | id TEXT, number INTEGER, supplier_id TEXT, total_cents INTEGER, paid_cents INTEGER, note TEXT, user_id TEXT, created_at TEXT | supplier_id → suppliers.id; user_id → users.id |
| `purchase_items` | id TEXT, purchase_id TEXT, product_id TEXT, name TEXT, qty INTEGER, unit_cost_cents INTEGER | purchase_id → purchases.id; product_id → products.id |
| `supplier_payments` | id TEXT, supplier_id TEXT, amount_cents INTEGER, method TEXT, note TEXT, user_id TEXT, created_at TEXT | supplier_id → suppliers.id; user_id → users.id |
| `units` | id TEXT, product_id TEXT, imei TEXT, imei2 TEXT, condition TEXT, color TEXT, storage TEXT, notes TEXT, cost_cents INTEGER, price_cents INTEGER, warranty_months INTEGER, status TEXT, source TEXT, purchase_id TEXT, supplier_id TEXT, seller_name TEXT, seller_phone TEXT, seller_national_id TEXT, seller_id_photo TEXT, sale_id TEXT, sold_at TEXT, created_by TEXT, created_at TEXT, updated_at TEXT | product_id → products.id; purchase_id → purchases.id; supplier_id → suppliers.id; sale_id → sales.id; created_by → users.id |
| `files` | id TEXT, kind TEXT, mime TEXT, size INTEGER, user_id TEXT, created_at TEXT | user_id → users.id |
| `wallets` | id TEXT, name TEXT, kind TEXT, phone TEXT, balance_cents INTEGER, active INTEGER, created_at TEXT | — |
| `wallet_txns` | id TEXT, wallet_id TEXT, type TEXT, amount_cents INTEGER, commission_cents INTEGER, balance_after INTEGER, customer_phone TEXT, note TEXT, user_id TEXT, created_at TEXT | wallet_id → wallets.id; user_id → users.id |
| `ticket_parts` | id TEXT, ticket_id TEXT, product_id TEXT, name TEXT, qty INTEGER, cost_cents INTEGER, price_cents INTEGER, user_id TEXT, created_at TEXT | ticket_id → tickets.id; product_id → products.id; user_id → users.id |
| `warehouses` | id TEXT, name TEXT, code TEXT, is_default INTEGER, active INTEGER, created_at TEXT, updated_at TEXT | — |
| `product_units` | id TEXT, product_id TEXT, name TEXT, dimension TEXT, factor_milli INTEGER, barcode TEXT, price_cents INTEGER, is_base INTEGER, active INTEGER, created_at TEXT, updated_at TEXT | product_id → products.id |
| `product_batches` | id TEXT, product_id TEXT, warehouse_id TEXT, batch_number TEXT, manufacture_date TEXT, expiry_date TEXT, received_qty_milli INTEGER, qty_milli INTEGER, cost_cents INTEGER, status TEXT, source_type TEXT, source_id TEXT, created_by TEXT, created_at TEXT, updated_at TEXT | product_id → products.id; warehouse_id → warehouses.id; created_by → users.id |
| `warehouse_stock` | warehouse_id TEXT, product_id TEXT, qty_milli INTEGER, updated_at TEXT | warehouse_id → warehouses.id; product_id → products.id |
| `accounts` | id TEXT, code TEXT, name TEXT, parent_id TEXT, account_type TEXT, normal_balance TEXT, is_active INTEGER, allow_posting INTEGER, created_at TEXT, updated_at TEXT | parent_id → accounts.id |
| `journal_entries` | id TEXT, entry_no INTEGER, entry_date TEXT, description TEXT, source_type TEXT, source_id TEXT, status TEXT, reversal_of TEXT, user_id TEXT, created_at TEXT | reversal_of → journal_entries.id; user_id → users.id |
| `journal_lines` | id TEXT, entry_id TEXT, line_no INTEGER, account_id TEXT, description TEXT, debit_cents INTEGER, credit_cents INTEGER | entry_id → journal_entries.id; account_id → accounts.id |
| `sync_outbox` | id TEXT, event_type TEXT, entity_id TEXT, payload_json TEXT, status TEXT, attempts INTEGER, last_error TEXT, created_at TEXT, updated_at TEXT, synced_at TEXT | — |
| `inventory_transfers` | id TEXT, transfer_no INTEGER, from_warehouse_id TEXT, to_warehouse_id TEXT, status TEXT, note TEXT, user_id TEXT, created_at TEXT | from_warehouse_id → warehouses.id; to_warehouse_id → warehouses.id; user_id → users.id |
| `inventory_transfer_items` | id TEXT, transfer_id TEXT, product_id TEXT, source_batch_id TEXT, destination_batch_id TEXT, quantity_milli INTEGER | transfer_id → inventory_transfers.id; product_id → products.id; source_batch_id → product_batches.id; destination_batch_id → product_batches.id |
| `inventory_counts` | id TEXT, count_no INTEGER, warehouse_id TEXT, status TEXT, note TEXT, created_by TEXT, approved_by TEXT, created_at TEXT, approved_at TEXT | warehouse_id → warehouses.id; created_by → users.id; approved_by → users.id |
| `inventory_count_items` | id TEXT, count_id TEXT, product_id TEXT, expected_qty_milli INTEGER, expected_updated_at TEXT, actual_qty_milli INTEGER, difference_qty_milli INTEGER, cost_cents INTEGER | count_id → inventory_counts.id; product_id → products.id |
| `purchase_returns` | id TEXT, return_no INTEGER, purchase_id TEXT, supplier_id TEXT, total_cents INTEGER, note TEXT, user_id TEXT, created_at TEXT, idempotency_key TEXT | purchase_id → purchases.id; supplier_id → suppliers.id; user_id → users.id |
| `purchase_return_items` | id TEXT, purchase_return_id TEXT, purchase_item_id TEXT, product_id TEXT, batch_id TEXT, quantity_milli INTEGER, base_quantity_milli INTEGER, unit_cost_cents INTEGER, base_unit_cost_cents INTEGER | purchase_return_id → purchase_returns.id; purchase_item_id → purchase_items.id; product_id → products.id; batch_id → product_batches.id |
| `sale_returns` | id TEXT, return_no INTEGER, sale_id TEXT, total_cents INTEGER, cash_back_cents INTEGER, payment_method TEXT, idempotency_key TEXT, note TEXT, user_id TEXT, created_at TEXT | sale_id → sales.id; user_id → users.id |
| `sale_return_items` | id TEXT, sale_return_id TEXT, sale_item_id TEXT, product_id TEXT, quantity_milli INTEGER, base_quantity_milli INTEGER, unit_price_cents INTEGER, cost_cents INTEGER, returned_batch_allocations TEXT | sale_return_id → sale_returns.id; sale_item_id → sale_items.id; product_id → products.id |
| `supplier_refunds` | id TEXT, supplier_id TEXT, purchase_return_id TEXT, amount_cents INTEGER, method TEXT, idempotency_key TEXT, note TEXT, user_id TEXT, created_at TEXT | supplier_id → suppliers.id; purchase_return_id → purchase_returns.id; user_id → users.id |
| `idempotency_requests` | scope TEXT, request_key TEXT, request_json TEXT, response_json TEXT, created_at TEXT | — |

### ERD — source-declared foreign keys

```mermaid
erDiagram
  shop {
    id TEXT
    name TEXT
    phone TEXT
    address TEXT
    created_at TEXT
  }
  branches {
    id TEXT
    name TEXT
    phone TEXT
    address TEXT
    is_local INTEGER
    created_at TEXT
  }
  users {
    id TEXT
    branch_id TEXT
    name TEXT
    username TEXT
    password_hash TEXT
    role TEXT
    active INTEGER
    created_at TEXT
    updated_at TEXT
  }
  sessions {
    token_hash TEXT
    user_id TEXT
    device_name TEXT
    created_at TEXT
    last_seen_at TEXT
  }
  settings {
    key TEXT
    value TEXT
  }
  audit_log {
    id INTEGER
    user_id TEXT
    action TEXT
    entity TEXT
    entity_id TEXT
    details TEXT
    created_at TEXT
  }
  customers {
    id TEXT
    name TEXT
    phone TEXT
    phone_norm TEXT
    whatsapp TEXT
    notes TEXT
    created_at TEXT
    updated_at TEXT
  }
  tickets {
    id TEXT
    number INTEGER
    branch_id TEXT
    customer_id TEXT
    device_type TEXT
    brand TEXT
    model TEXT
    color TEXT
    imei TEXT
    problems TEXT
    problem_desc TEXT
    powers_on INTEGER
    condition_flags TEXT
    condition_notes TEXT
    accessories TEXT
    lock_type TEXT
    lock_secret TEXT
    estimated_cents INTEGER
    final_cents INTEGER
    due_at TEXT
    technician_id TEXT
    status TEXT
    pickup_pin TEXT
    public_token TEXT
    created_by TEXT
    created_at TEXT
    updated_at TEXT
    delivered_at TEXT
    delivered_by TEXT
  }
  ticket_events {
    id INTEGER
    ticket_id TEXT
    type TEXT
    from_value TEXT
    to_value TEXT
    note TEXT
    internal INTEGER
    user_id TEXT
    created_at TEXT
  }
  payments {
    id TEXT
    ticket_id TEXT
    amount_cents INTEGER
    method TEXT
    kind TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  messages {
    id TEXT
    ticket_id TEXT
    customer_id TEXT
    phone TEXT
    channel TEXT
    event TEXT
    body TEXT
    status TEXT
    error TEXT
    claimed_by TEXT
    claimed_at TEXT
    user_id TEXT
    created_at TEXT
    sent_at TEXT
  }
  products {
    id TEXT
    name TEXT
    barcode TEXT
    category TEXT
    cost_cents INTEGER
    price_cents INTEGER
    qty INTEGER
    low_stock INTEGER
    track_stock INTEGER
    serialized INTEGER
    active INTEGER
    notes TEXT
    created_at TEXT
    updated_at TEXT
  }
  stock_moves {
    id INTEGER
    product_id TEXT
    qty_change INTEGER
    qty_after INTEGER
    reason TEXT
    ref_type TEXT
    ref_id TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  register_sessions {
    id TEXT
    branch_id TEXT
    opened_by TEXT
    opened_at TEXT
    opening_cash_cents INTEGER
    closed_by TEXT
    closed_at TEXT
    expected_cash_cents INTEGER
    counted_cash_cents INTEGER
    kept_cash_cents INTEGER
    note TEXT
  }
  sales {
    id TEXT
    number INTEGER
    customer_id TEXT
    session_id TEXT
    subtotal_cents INTEGER
    discount_cents INTEGER
    total_cents INTEGER
    paid_cents INTEGER
    returned_cents INTEGER
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  sale_items {
    id TEXT
    sale_id TEXT
    product_id TEXT
    name TEXT
    qty INTEGER
    unit_price_cents INTEGER
    cost_cents INTEGER
    returned_qty INTEGER
  }
  cash_moves {
    id TEXT
    session_id TEXT
    type TEXT
    amount_cents INTEGER
    method TEXT
    category TEXT
    ref_type TEXT
    ref_id TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  customer_payments {
    id TEXT
    customer_id TEXT
    amount_cents INTEGER
    method TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  suppliers {
    id TEXT
    name TEXT
    phone TEXT
    notes TEXT
    active INTEGER
    created_at TEXT
    updated_at TEXT
  }
  purchases {
    id TEXT
    number INTEGER
    supplier_id TEXT
    total_cents INTEGER
    paid_cents INTEGER
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  purchase_items {
    id TEXT
    purchase_id TEXT
    product_id TEXT
    name TEXT
    qty INTEGER
    unit_cost_cents INTEGER
  }
  supplier_payments {
    id TEXT
    supplier_id TEXT
    amount_cents INTEGER
    method TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  units {
    id TEXT
    product_id TEXT
    imei TEXT
    imei2 TEXT
    condition TEXT
    color TEXT
    storage TEXT
    notes TEXT
    cost_cents INTEGER
    price_cents INTEGER
    warranty_months INTEGER
    status TEXT
    source TEXT
    purchase_id TEXT
    supplier_id TEXT
    seller_name TEXT
    seller_phone TEXT
    seller_national_id TEXT
    seller_id_photo TEXT
    sale_id TEXT
    sold_at TEXT
    created_by TEXT
    created_at TEXT
    updated_at TEXT
  }
  files {
    id TEXT
    kind TEXT
    mime TEXT
    size INTEGER
    user_id TEXT
    created_at TEXT
  }
  wallets {
    id TEXT
    name TEXT
    kind TEXT
    phone TEXT
    balance_cents INTEGER
    active INTEGER
    created_at TEXT
  }
  wallet_txns {
    id TEXT
    wallet_id TEXT
    type TEXT
    amount_cents INTEGER
    commission_cents INTEGER
    balance_after INTEGER
    customer_phone TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  ticket_parts {
    id TEXT
    ticket_id TEXT
    product_id TEXT
    name TEXT
    qty INTEGER
    cost_cents INTEGER
    price_cents INTEGER
    user_id TEXT
    created_at TEXT
  }
  warehouses {
    id TEXT
    name TEXT
    code TEXT
    is_default INTEGER
    active INTEGER
    created_at TEXT
    updated_at TEXT
  }
  product_units {
    id TEXT
    product_id TEXT
    name TEXT
    dimension TEXT
    factor_milli INTEGER
    barcode TEXT
    price_cents INTEGER
    is_base INTEGER
    active INTEGER
    created_at TEXT
    updated_at TEXT
  }
  product_batches {
    id TEXT
    product_id TEXT
    warehouse_id TEXT
    batch_number TEXT
    manufacture_date TEXT
    expiry_date TEXT
    received_qty_milli INTEGER
    qty_milli INTEGER
    cost_cents INTEGER
    status TEXT
    source_type TEXT
    source_id TEXT
    created_by TEXT
    created_at TEXT
    updated_at TEXT
  }
  warehouse_stock {
    warehouse_id TEXT
    product_id TEXT
    qty_milli INTEGER
    updated_at TEXT
  }
  accounts {
    id TEXT
    code TEXT
    name TEXT
    parent_id TEXT
    account_type TEXT
    normal_balance TEXT
    is_active INTEGER
    allow_posting INTEGER
    created_at TEXT
    updated_at TEXT
  }
  journal_entries {
    id TEXT
    entry_no INTEGER
    entry_date TEXT
    description TEXT
    source_type TEXT
    source_id TEXT
    status TEXT
    reversal_of TEXT
    user_id TEXT
    created_at TEXT
  }
  journal_lines {
    id TEXT
    entry_id TEXT
    line_no INTEGER
    account_id TEXT
    description TEXT
    debit_cents INTEGER
    credit_cents INTEGER
  }
  sync_outbox {
    id TEXT
    event_type TEXT
    entity_id TEXT
    payload_json TEXT
    status TEXT
    attempts INTEGER
    last_error TEXT
    created_at TEXT
    updated_at TEXT
    synced_at TEXT
  }
  inventory_transfers {
    id TEXT
    transfer_no INTEGER
    from_warehouse_id TEXT
    to_warehouse_id TEXT
    status TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  inventory_transfer_items {
    id TEXT
    transfer_id TEXT
    product_id TEXT
    source_batch_id TEXT
    destination_batch_id TEXT
    quantity_milli INTEGER
  }
  inventory_counts {
    id TEXT
    count_no INTEGER
    warehouse_id TEXT
    status TEXT
    note TEXT
    created_by TEXT
    approved_by TEXT
    created_at TEXT
    approved_at TEXT
  }
  inventory_count_items {
    id TEXT
    count_id TEXT
    product_id TEXT
    expected_qty_milli INTEGER
    expected_updated_at TEXT
    actual_qty_milli INTEGER
    difference_qty_milli INTEGER
    cost_cents INTEGER
  }
  purchase_returns {
    id TEXT
    return_no INTEGER
    purchase_id TEXT
    supplier_id TEXT
    total_cents INTEGER
    note TEXT
    user_id TEXT
    created_at TEXT
    idempotency_key TEXT
  }
  purchase_return_items {
    id TEXT
    purchase_return_id TEXT
    purchase_item_id TEXT
    product_id TEXT
    batch_id TEXT
    quantity_milli INTEGER
    base_quantity_milli INTEGER
    unit_cost_cents INTEGER
    base_unit_cost_cents INTEGER
  }
  sale_returns {
    id TEXT
    return_no INTEGER
    sale_id TEXT
    total_cents INTEGER
    cash_back_cents INTEGER
    payment_method TEXT
    idempotency_key TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  sale_return_items {
    id TEXT
    sale_return_id TEXT
    sale_item_id TEXT
    product_id TEXT
    quantity_milli INTEGER
    base_quantity_milli INTEGER
    unit_price_cents INTEGER
    cost_cents INTEGER
    returned_batch_allocations TEXT
  }
  supplier_refunds {
    id TEXT
    supplier_id TEXT
    purchase_return_id TEXT
    amount_cents INTEGER
    method TEXT
    idempotency_key TEXT
    note TEXT
    user_id TEXT
    created_at TEXT
  }
  idempotency_requests {
    scope TEXT
    request_key TEXT
    request_json TEXT
    response_json TEXT
    created_at TEXT
  }
branches ||--o{ users : "branch_id"
users ||--o{ sessions : "user_id"
branches ||--o{ tickets : "branch_id"
customers ||--o{ tickets : "customer_id"
users ||--o{ tickets : "technician_id"
users ||--o{ tickets : "created_by"
users ||--o{ tickets : "delivered_by"
tickets ||--o{ ticket_events : "ticket_id"
users ||--o{ ticket_events : "user_id"
tickets ||--o{ payments : "ticket_id"
users ||--o{ payments : "user_id"
tickets ||--o{ messages : "ticket_id"
customers ||--o{ messages : "customer_id"
users ||--o{ messages : "user_id"
products ||--o{ stock_moves : "product_id"
users ||--o{ stock_moves : "user_id"
branches ||--o{ register_sessions : "branch_id"
users ||--o{ register_sessions : "opened_by"
users ||--o{ register_sessions : "closed_by"
customers ||--o{ sales : "customer_id"
register_sessions ||--o{ sales : "session_id"
users ||--o{ sales : "user_id"
sales ||--o{ sale_items : "sale_id"
products ||--o{ sale_items : "product_id"
register_sessions ||--o{ cash_moves : "session_id"
users ||--o{ cash_moves : "user_id"
customers ||--o{ customer_payments : "customer_id"
users ||--o{ customer_payments : "user_id"
suppliers ||--o{ purchases : "supplier_id"
users ||--o{ purchases : "user_id"
purchases ||--o{ purchase_items : "purchase_id"
products ||--o{ purchase_items : "product_id"
suppliers ||--o{ supplier_payments : "supplier_id"
users ||--o{ supplier_payments : "user_id"
products ||--o{ units : "product_id"
purchases ||--o{ units : "purchase_id"
suppliers ||--o{ units : "supplier_id"
sales ||--o{ units : "sale_id"
users ||--o{ units : "created_by"
users ||--o{ files : "user_id"
wallets ||--o{ wallet_txns : "wallet_id"
users ||--o{ wallet_txns : "user_id"
tickets ||--o{ ticket_parts : "ticket_id"
products ||--o{ ticket_parts : "product_id"
users ||--o{ ticket_parts : "user_id"
products ||--o{ product_units : "product_id"
products ||--o{ product_batches : "product_id"
warehouses ||--o{ product_batches : "warehouse_id"
users ||--o{ product_batches : "created_by"
warehouses ||--o{ warehouse_stock : "warehouse_id"
products ||--o{ warehouse_stock : "product_id"
accounts ||--o{ accounts : "parent_id"
journal_entries ||--o{ journal_entries : "reversal_of"
users ||--o{ journal_entries : "user_id"
journal_entries ||--o{ journal_lines : "entry_id"
accounts ||--o{ journal_lines : "account_id"
warehouses ||--o{ inventory_transfers : "from_warehouse_id"
warehouses ||--o{ inventory_transfers : "to_warehouse_id"
users ||--o{ inventory_transfers : "user_id"
inventory_transfers ||--o{ inventory_transfer_items : "transfer_id"
products ||--o{ inventory_transfer_items : "product_id"
product_batches ||--o{ inventory_transfer_items : "source_batch_id"
product_batches ||--o{ inventory_transfer_items : "destination_batch_id"
warehouses ||--o{ inventory_counts : "warehouse_id"
users ||--o{ inventory_counts : "created_by"
users ||--o{ inventory_counts : "approved_by"
inventory_counts ||--o{ inventory_count_items : "count_id"
products ||--o{ inventory_count_items : "product_id"
purchases ||--o{ purchase_returns : "purchase_id"
suppliers ||--o{ purchase_returns : "supplier_id"
users ||--o{ purchase_returns : "user_id"
purchase_returns ||--o{ purchase_return_items : "purchase_return_id"
purchase_items ||--o{ purchase_return_items : "purchase_item_id"
products ||--o{ purchase_return_items : "product_id"
product_batches ||--o{ purchase_return_items : "batch_id"
sales ||--o{ sale_returns : "sale_id"
users ||--o{ sale_returns : "user_id"
sale_returns ||--o{ sale_return_items : "sale_return_id"
sale_items ||--o{ sale_return_items : "sale_item_id"
products ||--o{ sale_return_items : "product_id"
suppliers ||--o{ supplier_refunds : "supplier_id"
purchase_returns ||--o{ supplier_refunds : "purchase_return_id"
users ||--o{ supplier_refunds : "user_id"
```

The ERD includes only relationships expressed by inline `REFERENCES` clauses in the parsed table declarations. Application-level relationships and cross-domain source references not backed by foreign keys are intentionally not drawn. The composite primary key of `warehouse_stock` and `idempotency_requests`, and other table-level constraints, must be read from the SQL definitions.

### Explicit indexes

61 explicit `CREATE INDEX` statements were found in the migration source (3 unique indexes).

| Index | Table | Columns | Unique |
|---|---|---|---|
| idx_sessions_user | sessions | user_id | No |
| idx_audit_created | audit_log | created_at | No |
| idx_customers_phone | customers | phone_norm | No |
| idx_customers_name | customers | name | No |
| idx_tickets_status | tickets | status | No |
| idx_tickets_customer | tickets | customer_id | No |
| idx_tickets_technician | tickets | technician_id | No |
| idx_tickets_created | tickets | created_at | No |
| idx_tickets_imei | tickets | imei | No |
| idx_events_ticket | ticket_events | ticket_id | No |
| idx_payments_ticket | payments | ticket_id | No |
| idx_payments_created | payments | created_at | No |
| idx_messages_ticket | messages | ticket_id | No |
| idx_messages_status | messages | status | No |
| idx_tickets_sync | tickets | sync_dirty | No |
| idx_tickets_pickup | tickets | pickup_at | No |
| idx_products_name | products | name | No |
| idx_products_category | products | category | No |
| idx_stock_moves_product | stock_moves | product_id | No |
| idx_sessions_open | register_sessions | closed_at | No |
| idx_sales_created | sales | created_at | No |
| idx_sales_customer | sales | customer_id | No |
| idx_sale_items_sale | sale_items | sale_id | No |
| idx_cash_moves_session | cash_moves | session_id | No |
| idx_cash_moves_ref | cash_moves | ref_type, ref_id | No |
| idx_customer_payments_customer | customer_payments | customer_id | No |
| idx_purchases_supplier | purchases | supplier_id | No |
| idx_purchase_items_purchase | purchase_items | purchase_id | No |
| idx_supplier_payments_supplier | supplier_payments | supplier_id | No |
| idx_units_imei | units | imei | No |
| idx_units_imei2 | units | imei2 | No |
| idx_units_product | units | product_id, status | No |
| idx_wallet_txns_wallet | wallet_txns | wallet_id, created_at | No |
| idx_tickets_warranty_of | tickets | warranty_of | No |
| idx_ticket_parts_ticket | ticket_parts | ticket_id | No |
| idx_product_units_one_base | product_units | product_id | Yes |
| idx_product_units_product | product_units | product_id, active | No |
| idx_product_batches_fefo | product_batches | product_id, warehouse_id, status, expiry_date, created_at | No |
| idx_product_batches_expiry | product_batches | expiry_date | No |
| idx_stock_moves_warehouse | stock_moves | warehouse_id, product_id, id | No |
| idx_warehouse_stock_product | warehouse_stock | product_id, warehouse_id | No |
| idx_accounts_parent | accounts | parent_id, code | No |
| idx_journal_entries_date | journal_entries | entry_date, entry_no | No |
| idx_journal_entries_source | journal_entries | source_type, source_id | No |
| idx_journal_lines_account | journal_lines | account_id, entry_id | No |
| idx_sales_idempotency | sales | idempotency_key | Yes |
| idx_purchases_idempotency | purchases | idempotency_key | Yes |
| idx_sync_outbox_pending | sync_outbox | status, created_at | No |
| idx_inventory_transfers_date | inventory_transfers | created_at, transfer_no | No |
| idx_transfer_items_transfer | inventory_transfer_items | transfer_id | No |
| idx_transfer_items_product | inventory_transfer_items | product_id | No |
| idx_inventory_counts_date | inventory_counts | created_at, count_no | No |
| idx_inventory_count_items_count | inventory_count_items | count_id | No |
| idx_purchase_returns_purchase | purchase_returns | purchase_id, return_no | No |
| idx_purchase_return_items_return | purchase_return_items | purchase_return_id | No |
| idx_sale_returns_sale | sale_returns | sale_id, return_no | No |
| idx_sale_return_items_return | sale_return_items | sale_return_id | No |
| idx_sale_return_items_sale_item | sale_return_items | sale_item_id | No |
| idx_supplier_refunds_supplier | supplier_refunds | supplier_id, created_at | No |
| idx_supplier_refunds_return | supplier_refunds | purchase_return_id, created_at | No |
| idx_idempotency_created | idempotency_requests | created_at | No |

### Integrity and transaction observations

- `PRAGMA foreign_keys = ON` is executed when `AppDb.open` opens a connection; verify every other connection factory similarly.
- `PRAGMA journal_mode=WAL`, `busy_timeout=5000` and `synchronous=NORMAL` are configured at open.
- Migration steps run transactionally and update `userVersion` after the migration SQL executes.
- General business transactions use `BEGIN IMMEDIATE`, then commit or rollback on exception.
- Money is predominantly stored as integer cents; quantity precision uses integer milli-units in the batch/warehouse structures. Legacy `products.qty` and `sale_items.qty` integer fields remain, so conversions and historical compatibility need explicit review.
- The schema has checks for nonnegative quantities/costs and unique/idempotency keys in several newer tables; do not infer complete negative-stock prevention or full idempotency from those isolated constraints.
- A unique FEFO-supporting index exists on `product_batches(product_id, warehouse_id, status, expiry_date, created_at)`; an index alone does not prove the sale/pick workflow selects FEFO correctly.
- Journal lines enforce positive one-sided debit/credit per line and unique line numbers; balancing a whole journal entry requires application logic or additional enforcement and tests.
- Several legacy tables (tickets, ticket_events, payments, messages, ticket_parts, units and legacy IMEI fields) remain in the schema. Preserve them and historical data.

### Remaining database verification

- Run `PRAGMA table_info`, `foreign_key_list`, `index_list`, `index_info`, `foreign_key_check` and `integrity_check` on fresh and upgraded disposable copies.
- Compare every migration version from supported historical baselines; prove additive migration behavior and rollback/recovery.
- Verify actual indexes and constraints after all `ALTER TABLE` operations.
- Trace stock quantities across product totals, warehouse totals, batch totals and stock movements.
- Verify sales, purchases, returns, supplier refunds, customer/supplier balances, cash and journal entries within atomic transactions.
- Inspect uniqueness, deletion/update actions and query plans; the current catalog is source-level only.
