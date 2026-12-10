# Phase 2 — Source-derived migration register and validation gates

**Date:** 2026-12-10  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Source:** `source/lib/src/server/db.dart` (Git blob `7941fb81c62cfd3d327f1f096690c50238910fc4` at the source audit checkpoint)  
**Scope:** static migration inventory plus automated disposable-database tests; not a production database audit.

## 1. Migration register

The migration runner contains 27 sequential scripts (v1–v27). The source comments and major intent are recorded below. Existing entries must remain byte-for-byte stable; only additive future versions may be appended.

| Version | Source comment / primary intent |
|---:|---|
| 1 | Shop, branches, users, sessions, settings and audit log |
| 2 | Customers, legacy devices/tickets, events and payments |
| 3 | Messaging and queued/sent WhatsApp/SMS records |
| 4 | Customer approval, promised pickup and tracking-page sync |
| 5 | Product catalogue, stock movements, sales, returns, cash and customer collections |
| 6 | Serialized/IMEI units, suppliers, purchases, wallets and services |
| 7 | Repair warranty, repair returns, parts, technician commissions and reminders |
| 8 | Product/device images |
| 9 | Historical Saudi phone-number normalization |
| 10 | Multiple units, batches, warehouses and safe legacy stock-balance migration |
| 11 | Chart of accounts and immutable double-entry journal foundation |
| 12 | Base quantities and batch allocations consumed by sales/returns |
| 13 | Separate sold-unit and returned-base quantities for fractional/package sales |
| 14 | Idempotency keys and durable local outbox |
| 15 | Base quantity and cost on multi-unit purchase lines |
| 16 | Warehouse transfer documents and lines |
| 17 | Physical inventory-count documents with stale-snapshot protection |
| 18 | Purchase-return documents linked to purchase lines/suppliers |
| 19 | SQLite-level barcode uniqueness across products and package units |
| 20 | Sale-return documents and idempotency |
| 21 | Backfill aggregate historical sale returns into explicit documents |
| 22 | Supplier refund settlement after purchase returns |
| 23 | Unified idempotency records for financial/stock API mutations |
| 24 | Owner withdrawals counterpart account for manual cash-drawer withdrawals |
| 25 | Cash kept outside the POS drawer separated from daily drawer balance |
| 26 | Legacy repair-service revenue and customer-advance ledger accounts/backfill |
| 27 | Batch-level physical inventory count lines, preserving historical count documents |

### Source-derived object totals

A static scan of the migration source at the recorded blob found:
- 46 distinct `CREATE TABLE` targets.
- 40 `ALTER TABLE` operations across 9 distinct table names.
- 63 index declarations.
- 7 trigger declarations.

These are source declarations, not a live SQLite schema dump or a count of objects in any customer database. Some DDL and data backfills are part of the same migration script.

## 2. Migration identity and compatibility guard

Implemented on this branch:
- The migration runner now refuses to open a database when `PRAGMA user_version` exceeds the current supported migration count. It closes the just-opened SQLite handle and throws a `StateError`; it does not silently continue with an older binary.
- A regression test creates a disposable database, marks it as one schema version newer than the application, and checks that opening fails while the version and sentinel data remain unchanged.
- `AppDb.integrity()` retains the lightweight `quick_check` behavior for normal server startup. Calling `integrity(full: true)` runs full `PRAGMA integrity_check` and `PRAGMA foreign_key_check`; a foreign-key violation cannot be reported as `ok`.
- Regression tests verify both a valid full check and detection of an intentionally inserted orphan reference in a disposable database.

The source change does not edit migration v1–v27 and does not change any database filename, schema version, encryption derivation label or compatibility identifier.

## 3. Historical migration tests — current limitation

Existing `source/test/db_migration_test.dart` includes:
- Current database reopen and customer phone-record preservation.
- A simulated v19 upgrade that starts from a current schema and drops selected v20+ objects before setting `user_version=19`.
- A simulated v25 upgrade that starts from a current schema and drops selected v26+ objects before setting `user_version=25`, then checks repair payment/refund/delivery journal backfill and balanced debit/credit totals.

These are useful regression tests, but they are **not authentic archived database files from released v19/v25 builds**. They do not establish that every historical migration works on every real customer database. The next acceptance step is to obtain sanitized, owner-authorized historical database fixtures or reproduce authentic fixtures from tagged release source and verify their provenance/checksums. Do not use production data without a separate explicit authorization.

## 4. Backup and restore test coverage

The current `source/test/backup_restore_test.dart` defines disposable tests for:
- Complete archive preflight.
- Newer unsupported schema rejection.
- Corrupt archive rejection without replacing active data.
- Database and asset restore while retaining a pre-restore safety snapshot.
- ZIP path traversal rejection.
- Rollback when asset replacement fails after database replacement.

The suite was included in the full test run previously observed on source commit `f0766b8c931b9e061575cfc7ecf754add0edec65`, where the overall test job passed. This is test-environment evidence only. It is not a restore drill against a real shop backup, production DB, or customer attachment archive.

## 5. Per-migration SQL fingerprints

Added `source/test/migration_inventory_test.dart` to:
1. Parse every numbered migration script from `db.dart`.
2. Assert that the versions are contiguous from 1 through `AppDb.currentSchemaVersion`.
3. Emit a SHA-256 fingerprint and source description for every migration to CI logs.

The exact-head CI result and emitted fingerprints must be captured before treating the register as complete. Fingerprints are a review aid; they do not replace immutable Git history or a signed schema release manifest.

## 6. Remaining Phase 2 acceptance gates

- Exact-HEAD CI must pass the new future-schema, full-integrity/FK and migration-fingerprint tests.
- Capture all 27 emitted per-migration SHA-256 values into a checked-in register and tie them to the immutable source commit.
- Obtain/construct and checksum authentic historical fixtures; execute every applicable upgrade path in disposable copies.
- For each fixture, record source version, row counts by critical table, migration exit code, target version, integrity_check, foreign_key_check, and before/after preservation results.
- Perform a real restore rehearsal using a disposable shop backup containing both database and referenced files; verify attachment hashes, row counts, ledger balance and stock reconciliation before/after restore.
- Reconcile general ledger to sales, returns, supplier/customer balances, cash and wallet subledgers after fresh install and historical upgrade.
- Capture EXPLAIN QUERY PLAN for high-volume POS, stock and ledger queries on representative disposable data.
- Do not connect to production or mutate production data.

**Phase 2 decision: NOT ACCEPTED yet.** The fail-closed schema guard and full integrity/FK verification path are implemented with regression coverage pending exact-HEAD CI. The migration register and backup/restore test inventory are documented. Authentic historical fixtures, per-migration fingerprints in the report, restore rehearsal and financial reconciliation remain open.
