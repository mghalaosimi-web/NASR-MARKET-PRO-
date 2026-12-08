# Phase 3 implementation continuation — safe execution decision

**Date:** 2026-12-09  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Verified source base:** `main` at `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Parent audit branch:** `audit/phase-3-inventory-baseline-2026-12-09`  
**Working branch:** `work/phase-3-inventory-implementation-2026-12-09`

## Decision

No application or schema change is made in this run. This is intentional: the available GitHub connector can inspect and commit repository text, but it does not provide a disposable checkout with the Flutter/Dart toolchain and a throwaway SQLite database. A batch-aware stock-count change touches inventory balances, batch balances, stock movements and accounting journal posting in one transaction. Without executing integration tests against the exact checkout, implementing it remotely as an untested source edit would violate the safety requirement.

The working branch is isolated. No production database was accessed, no deployment or merge was performed, no historical migration was edited, and no data/table was deleted.

## Re-verified findings

1. `source/lib/src/server/routes_inventory.dart` registers product units, warehouse transfers, inventory reconciliation, count creation/items/approval, and batch receipt/status/disposal routes.
2. `source/lib/src/server/db.dart` currently defines the inventory count schema with `inventory_count_items UNIQUE(count_id, product_id)`. The item row has product-level expected/actual milli quantities and no batch identifier.
3. `_createCount` explicitly rejects a product when any `product_batches` row exists, with HTTP 409 and a message that batch-by-batch counting is required.
4. `_recordCountItems` accepts `productId` and `actualQtyMilli`, and looks up an item by `count_id, product_id`; it cannot represent two batches of the same product independently.
5. `_approveCount` compares the captured warehouse quantity and timestamp with current warehouse stock, updates `warehouse_stock`, mirrors the global product quantity, appends a stock movement, and posts count journal lines inside a transaction. It has no batch-level delta posting path.
6. Existing tests cover product/package barcode cross-table uniqueness, fractional unit conversions, batch receipt, expiry, FEFO sale and return allocation, quarantine/disposal, warehouse transfer, product-level count approval and stale-count rejection. These are test definitions only; none were executed in this run.

## Data model implication

The current unique key `UNIQUE(count_id, product_id)` and product-only count item shape cannot safely represent multiple lots for one product. A future additive migration (next unused version after verifying the full migration list) should add a batch-aware count-line representation without altering existing migration definitions. Preferred low-risk design: introduce a separate `inventory_count_batch_items` table with:
- primary key and `count_id` foreign key (RESTRICT),
- `product_id`, `warehouse_id`, and `batch_id` foreign keys (RESTRICT),
- captured `expected_qty_milli`, `expected_updated_at`, nullable `actual_qty_milli`, and computed `difference_qty_milli`,
- captured `cost_cents`,
- uniqueness on `(count_id, batch_id)`,
- checks preventing negative expected/actual quantities.

Do not silently mix product-level count lines with batch-controlled products. Count creation should snapshot either the non-batch product quantity or every eligible batch row for the selected warehouse. Approval must verify each batch still matches its captured quantity and timestamp, then update batch and warehouse/product aggregates, append one batch-linked stock movement per nonzero delta, and post the corresponding journal effect once, all in one SQLite transaction. An idempotency key must replay the exact response and must not post a second adjustment. The design must explicitly decide treatment of expired, quarantined, damaged, closed and zero-quantity lots; counting physical stock must not automatically reactivate a blocked lot.

## Required implementation sequence

1. Pin checkout to the verified base and run baseline commands listed below.
2. Confirm migration versions and add one new migration only; never edit v1–v26.
3. Add batch count table and indexes with foreign-key RESTRICT semantics.
4. Extend count creation to snapshot batches per warehouse while retaining current non-batch behavior.
5. Extend count item recording to address a batch line, validate ownership/product/warehouse consistency and nonnegative integer milli quantity.
6. Extend approval with stale-batch and stale-warehouse guards; apply all deltas atomically and append batch-linked movements. Preserve product-level count behavior for non-batch items.
7. Add tests for multi-batch products, partial/zero count, stale batch, blocked statuses, duplicate approval/replay, rollback after injected failure, and reconciliation.
8. Only after all tests pass, consider phase acceptance. Do not begin Phase 4 automatically.

## Commands — not run in this run

The connector does not execute shell commands in a checkout. The following must be run in a disposable environment and their real exit codes/logs recorded:

```bash
cd source
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test test/inventory_schema_test.dart
flutter test test/inventory_api_test.dart
flutter test test/stock_test.dart
flutter test test/pos_test.dart
flutter test
```

Then use a temporary SQLite database only to run `PRAGMA integrity_check;`, `PRAGMA foreign_key_check;`, migration upgrade tests, batch-count rollback/replay tests and the inventory reconciliation assertions. No result is claimed for these commands.

## Rollback and data safety

- Before any migration test, create a disposable database copy and record its checksum.
- For a failed migration test, discard only that disposable copy and recreate it from the immutable fixture; never roll back by editing an already-applied migration.
- For application rollback, revert the isolated feature commit/branch; do not delete new tables from a database containing test or production data.
- A production rollout would require a separately reviewed forward-fix/compatibility plan and explicit authorization; it is outside this phase run.

## Risks still open

- Batch-aware count schema and API are not implemented.
- FEFO adversarial tests (expired/blocked lots, null expiry ordering, deterministic tie-break, partial multi-lot allocation, concurrent sales) remain unexecuted.
- Transfer atomicity, batch preservation, duplicate retry behavior and rollback remain unexecuted.
- Aggregate, warehouse, batch and stock-movement reconciliation has not been executed against fresh and migrated disposable databases.
- Import and manual adjustment paths still require a complete write-site audit to prove every mutation is ledger-backed.

## Current result

**Phase 3 remains NOT ACCEPTED.** This run produced a source-backed implementation decision and a safe next-step specification, not an application feature or a test pass.

**Resume point:** working branch `work/phase-3-inventory-implementation-2026-12-09`, based on the two-commit audit branch. First action: obtain a disposable checkout/runtime, run baseline checks, then implement the additive batch-count design above.


## Runtime validation update — 2026-12-09

The isolated runtime has now been provisioned and baseline commands executed. Schema and DB migration suites pass (3 tests each); a disposable SQLite smoke reports version 26, integrity_check=ok, and zero foreign-key violations. However, flutter analyze reports 250 issues and the inventory API, stock and POS suites fail to compile due to missing modules and unresolved server symbols. The formatter check reports 91/95 files would be reformatted under Dart 3.14.2. No source changes or migrations were made. See [PHASE3_RUNTIME_VALIDATION_2026-12-09.md](PHASE3_RUNTIME_VALIDATION_2026-12-09.md). Feature implementation remains blocked until baseline compilation is repaired and those tests can execute.


## Phase 3 — batch-aware inventory count implemented on isolated branch

**Implementation status:** Code and additive migration v27 have been implemented on this work branch; this is not a production deployment or a phase acceptance decision.

### Database change

- Added migration v27 only; migrations v1–v26 were not edited.
- Added `inventory_count_items.batch_tracked` with default `0`, preserving historical count rows as non-batch rows.
- Added `inventory_count_batch_items` to store one snapshot and actual count per product batch, including expected quantity, `updated_at`, and batch cost.
- Added foreign keys, uniqueness and insert/update triggers to ensure the selected batch belongs to the same product and warehouse as the count.
- Existing historical count records and stock movements are untouched.

### API contract

For non-batch products, the existing payload remains supported:

```json
{"items":[{"productId":"...","actualQtyMilli":8500}]}
```

For batch-tracked products, each product line supplies every batch from the count snapshot:

```json
{"items":[{"productId":"...","batches":[{"batchId":"...","actualQtyMilli":4500},{"batchId":"...","actualQtyMilli":2700}]}]}
```

An optional product-level `actualQtyMilli` is accepted only when it equals the sum of its batch quantities.

### Approval semantics

- The count is recorded and approved inside SQLite transactions.
- Approval validates the warehouse aggregate snapshot and every batch's quantity, warehouse, and `updated_at` snapshot.
- A stale batch rejects approval; earlier lot updates in that same transaction roll back.
- Successful approval updates batch balances, warehouse balance, product aggregate, batch-linked stock movements, accounting valuation, idempotency record, and outbox event.
- Repeated approval with the same idempotency key replays the original result without double-posting.

### Rollback plan

Migration v27 is additive and intentionally has no automatic destructive down migration. To roll back application code, deploy the prior application version while retaining the new nullable/defaulted column, new table, indexes, and triggers; v26 code ignores these additive objects and its inserts use the column default. Do not drop v27 schema objects or remove count history. A database restore is only a separately approved recovery operation using a verified pre-deployment backup.

### Tests on disposable local SQLite

- `flutter test test/inventory_api_test.dart`: PASS — 25 tests, including multi-lot adjustment, batch-specific ledger entries, balanced journal, idempotent replay, reconciliation, stale-batch rejection, and transaction rollback.
- `flutter test test/stock_test.dart`: PASS — 4 tests.
- `flutter test test/inventory_schema_test.dart`: PASS — 3 tests, including v19→v27 upgrade.
- `flutter test test/db_migration_test.dart`: PASS — 3 tests, including v19 and v25 upgrade paths to v27.
- Total: **35 passing tests** across four targeted suites.
- Fresh isolated SQLite smoke: `user_version=27`, `integrity_check=ok`, `foreign_key_check=0`, 47 tables.
- `flutter analyze --no-pub`: FAIL — 106 repository-wide issues remain, mainly in receipt/retired ticket types, phone photo capture, licensing/messaging, and legacy cloud tests.

**Decision:** Batch-aware count behavior is implemented and its focused migration/API tests pass. Phase 3 as a whole is still NOT ACCEPTED because repository-wide analyzer errors remain, the legacy POS suite has one obsolete repair-route test failure, and FEFO concurrency/warehouse-transfer race coverage plus full end-to-end reconciliation evidence remain to be closed. Phase 4 stays blocked.
