# NASR MARKET PRO — Database Audit (Phase 2)

**Audit date:** 2026-12-08  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Base:** `main` at `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Audit branch:** `audit/database-phase-2-2026-12-08`  
**Scope:** static source/document review only; no database was opened or migrated.

> This is a source-derived inventory, not a live schema dump. The Phase 1 architecture deliverables were not independently located/verified during this run, so the Phase 2 prerequisite is not proven. No migration was added.

## 1. Executive decision

**Phase 2: NOT ACCEPTED / evidence incomplete.**

Verified from source:
- SQLite access and migration runner are implemented in `source/lib/src/server/db.dart`.
- Migrations are an ordered Dart list and `PRAGMA user_version` is advanced one version per transaction.
- Current project audit documentation reports 27 list entries, versions 1–26 (latest v26); this must be reconciled against an executable migration-count assertion before being treated as a machine-verified fact.
- The schema retains legacy repair/ticket, phone/IMEI, unit/warranty and payment data structures. No destructive removal is authorized or proposed.
- Automated tests exist for migration compatibility and backup/restore paths, including a v19 legacy return conversion and v25 repair-ledger backfill test.

Not verified in this run:
- No Dart/Flutter test execution, SQLite CLI execution, disposable database migration, full restore drill, foreign-key check, or row/balance reconciliation was run.
- No live or production database was accessed.
- No phase-1 architecture artifact was confirmed.

## 2. Database lifecycle and migration mechanism

Source: `source/lib/src/server/db.dart`.

On open, `AppDb.open(path)` sets:
- `journal_mode=WAL`
- `foreign_keys=ON`
- `busy_timeout=5000`
- `synchronous=NORMAL`

Then `_migrate()` loops from `raw.userVersion` while it is below `_migrations.length`. Each migration string and its user_version increment execute inside `BEGIN IMMEDIATE` / `COMMIT`; errors trigger `ROLLBACK`.

Observations and risks:
1. The migration source is embedded in application code, not stored as separately named SQL migration files. This makes review and historical diffing harder.
2. There is no visible guard in the reviewed method for a database whose `user_version` is greater than the application's migration list length. A downgrade/older binary could silently skip migration work rather than fail closed. Add an explicit compatibility guard in a future approved code change.
3. Migration identity is positional. Reordering or editing existing list entries would corrupt version semantics. Preserve every historical entry byte-for-byte; only append new versions after a reviewed requirement.
4. `integrity()` runs `PRAGMA quick_check`, not the stronger full `integrity_check`, and does not run `foreign_key_check`. Do not use this helper alone as restore acceptance evidence.
5. `synchronous=NORMAL` is a performance/durability trade-off that should be assessed with the backup and power-loss threat model; this audit does not change it.

## 3. Logical ER overview (source-derived)

```mermaid
erDiagram
  BRANCHES ||--o{ USERS : scopes
  USERS ||--o{ SESSIONS : owns
  BRANCHES ||--o{ TICKETS : legacy_branch
  CUSTOMERS ||--o{ TICKETS : legacy_service
  TICKETS ||--o{ TICKET_EVENTS : history
  TICKETS ||--o{ PAYMENTS : legacy_payments
  PRODUCTS ||--o{ SALE_ITEMS : sold_as
  SALES ||--o{ SALE_ITEMS : contains
  PRODUCTS ||--o{ PURCHASE_ITEMS : received_as
  PURCHASES ||--o{ PURCHASE_ITEMS : contains
  SUPPLIERS ||--o{ PURCHASES : supplies
  PRODUCTS ||--o{ UNITS : serialized_units
  SALES ||--o{ UNITS : sells
  WALLETS ||--o{ WALLET_TXNS : ledger
  REGISTER_SESSIONS ||--o{ CASH_MOVES : cash_activity
  SALES ||--o{ SALE_RETURNS : returned_by
  SALE_RETURNS ||--o{ SALE_RETURN_ITEMS : lines
  ACCOUNTS ||--o{ JOURNAL_LINES : account
  JOURNAL_ENTRIES ||--o{ JOURNAL_LINES : lines
```

This is a relationship map of known major entities, not a complete ERD. Optional relationships, polymorphic references (`ref_type/ref_id`), and later-added entities require full schema extraction from an isolated database before this diagram can be called complete.

## 4. Data dictionary — principal ownership

| Domain | Principal tables / records | Proposed owner | Notes |
|---|---|---|---|
| Tenant and access | shop, branches, users, sessions, settings | Core / Identity | Branch and user references are shared across domains |
| Audit | audit_log | Core / Audit | Append-oriented operational history; no deletion policy inferred |
| Customer master | customers | CRM / Shared Master Data | Shared by sales and retained legacy service records |
| Product catalog | products | Catalog | Product master; barcode uniqueness is declared in source |
| Inventory | stock_moves, warehouses, batches, transfers, stock-count entities | Inventory | Exact current table list and authoritative quantity formula need executable schema extraction |
| Sales | sales, sale_items, sale_returns, sale_return_items | Sales | Source documents and their return documents |
| Purchasing | purchases, purchase_items, suppliers, supplier_payments, supplier_refunds | Procurement | Supplier settlement completeness is a separate accounting concern |
| Cash | register_sessions, cash_moves, customer_payments | Treasury | Do not treat summary balances as authoritative without reconciliation |
| Wallets | wallets, wallet_txns | Treasury / Wallets | Transaction history should be the audit source; cached balance requires reconciliation |
| Accounting | accounts, journal_entries, journal_lines | General Ledger | Journal lines are the posted ledger; source-document linkage must be checked |
| Idempotency / sync | idempotency_requests, outbox-related records | Platform / Integration | Coverage is operation-specific; no claim of universal mutation coverage |
| Legacy service | tickets, ticket_events, ticket_parts, payments, messages | Legacy Service (read-preservation) | Preserve historical records and schema; isolate from new supermarket UX |
| Serialized phones | units, IMEI fields, device identifiers | Legacy Serialized Goods | Not equivalent to ordinary supermarket stock without a product decision |
| Warranty | product warranty fields and ticket warranty fields | Catalog / Legacy Service | Distinguish product warranty from repair-service warranty |
| Attachments | files and filesystem assets | Core / File Storage | Restore must validate both DB references and actual asset files |

Ownership above is a proposed logical responsibility map, not proof that current code has enforced module boundaries. A table may have multiple readers; writes should have one authoritative service/domain owner.

## 5. Constraints, indexes, and integrity observations

Directly visible examples in the migration source:
- Primary keys on entity IDs.
- Unique usernames, sale/purchase/ticket numbers, public ticket tokens and product barcodes.
- Foreign-key references between customers/tickets, products/sales/purchases, suppliers/purchases, wallet transactions/wallets, and journal lines/accounts.
- Check constraint on legacy user roles.
- Indexes on customer normalized phone/name, ticket status/customer/technician/created_at/IMEI, sale creation/customer, purchase supplier, and several transaction lookup paths.

Risks requiring executable checks:
- `units.imei` and `units.imei2` are indexed in the visible migration but are not declared UNIQUE there; duplicate IMEI prevention must be verified in service logic and with a duplicate-data audit before claiming database-level uniqueness.
- Some balances are materialized columns (e.g. wallet balance, product quantity and other aggregate balances). The source-of-truth policy must specify whether immutable transaction/stock/journal rows or cached columns win after mismatch. Do not repair by overwriting aggregates without a reconciliation report.
- Polymorphic references such as `ref_type/ref_id` cannot be protected by ordinary SQLite foreign keys.
- Foreign-key enforcement is connection-level; every connection factory and test connection must enable it explicitly.
- Index existence does not prove query-plan usefulness. Capture `EXPLAIN QUERY PLAN` for high-volume POS, stock, and ledger queries on representative disposable data.

## 6. Historical data preservation

Legacy data is present by design in the reviewed schema:
- Repair tickets, events, payments, parts, messages and customer links.
- Phone/device identity including IMEI/IMEI2 and serialized `units`.
- Product warranty and ticket/service warranty fields.

Policy:
- Do not drop tables, columns, indexes, or historical rows as part of the supermarket-only transition.
- Do not rewrite old migrations.
- Keep customer master records and phone contact data when shared with sales and suppliers.
- Any future archival must be additive, reversible, and preceded by row-count, relationship, attachment and financial reconciliation.
- Legacy repair ledger backfills must be checked for balanced journals, idempotent reruns and duplicate prevention using real v24/v25 fixtures created from migration history—not merely a current schema with selected tables dropped.

## 7. Migration register

| Version range | Evidence / known subject | Audit status |
|---|---|---|
| v1 | Shop, branches, users, sessions, settings, audit log | Source inspected |
| v2 | Customers, tickets, ticket events, service payments | Source inspected |
| v3–v4 | Messaging and ticket approval/sync additions | Source comments/source history; full per-version inventory pending |
| v5 | Products, stock moves, register sessions, sales, sale items, cash and customer payments | Source inspected |
| v6 | Suppliers, purchases, serialized units/IMEI, files, wallets and wallet transactions | Source inspected |
| v7 | Service warranty, ticket parts, technician commission/reminder fields | Source inspected |
| v8–v26 | Later schema evolution including inventory batches/units, accounting, returns, idempotency and repair ledger backfill | Current project audit reports latest v26; each version still needs a generated register with SQL hash and object delta |

**No migration was created or applied by this audit.** A complete register must be generated from each migration string with version, source commit, SQL hash, created/altered objects, backfill behavior, reversibility, and fixture coverage.

## 8. Existing test evidence and gaps

Inspected test files:
- `source/test/db_migration_test.dart`: exercises reopening a database, v19 sale-return legacy conversion, and v25 historical repair-payment/delivery journal backfill. The test simulates historical versions by creating current schema and removing selected later objects; this is useful but is not equivalent to testing an authentic archived database file from each supported release.
- `source/test/backup_restore_test.dart`: tests valid archive preflight, corrupt archive rejection without active DB change, restore of DB/assets with pre-restore snapshot, path traversal rejection, and rollback after asset swap failure.

Execution status in this run:
- Tests were read, not executed.
- No Flutter/Dart SDK or isolated SQLite execution environment was provisioned through the available GitHub read/write connector.
- No test result is claimed.

Required test matrix before acceptance:
1. Fresh database: migrate from user_version 0 to latest; assert expected user_version, table/index/trigger inventory, integrity_check and foreign_key_check.
2. Upgrade: authentic disposable DB snapshots from each supported migration boundary (at minimum pre-batch, pre-accounting, pre-returns, pre-idempotency and pre-repair-ledger versions); assert row preservation and financial invariants.
3. Failure atomicity: inject a failing migration statement and prove schema plus user_version roll back together.
4. Newer schema: opening a DB with user_version greater than supported version must fail closed.
5. Reopen/idempotency: repeated open must not duplicate backfills or journal entries.
6. Backup/restore: restore to a separate disposable path; run full integrity_check and foreign_key_check; compare table row counts, IDs, journal debit/credit totals, inventory balances, customer/supplier balances, wallet balances and attachment hashes.
7. Corruption and interrupted restore: prove original DB and assets remain usable after every failure point.
8. Query constraints: duplicate barcode, username, number and serialized identifiers; invalid foreign key; negative/overflow quantity and money boundaries.
9. Reconciliation: independently recompute all materialized balances from their authoritative event/document tables and report every mismatch.

## 9. Commands that remain to be run in a controlled environment

These commands are **not reported as executed**. Run only against newly created temporary database files and an isolated checkout:
- `flutter pub get`
- `flutter test test/db_migration_test.dart test/backup_restore_test.dart`
- `flutter test`
- `sqlite3 <temp.db> "PRAGMA integrity_check; PRAGMA foreign_key_check;"`
- `sqlite3 <temp.db> "SELECT name, type, sql FROM sqlite_master ORDER BY type, name;"`
- Compare row counts and financial reconciliation queries before/after restore.

Never point these commands at a shop database or production path.

## 10. Acceptance blockers and next action

Phase 2 remains blocked until:
- Phase 1 module/table ownership and transaction contracts are verified and reconciled with this inventory.
- A complete per-version migration register and machine-generated schema snapshot are produced.
- Fresh install and representative historical upgrade tests execute successfully on disposable files.
- Restore drills execute successfully, including full SQLite and foreign-key checks and financial/attachment comparisons.
- Balance source-of-truth rules are documented and independently reconciled.
- Legacy repair/phone/warranty data preservation is proven on historical fixtures.

**Decision: NOT ACCEPTED.** This branch contains documentation only. No source code, migration, production database, or historical data was changed.
