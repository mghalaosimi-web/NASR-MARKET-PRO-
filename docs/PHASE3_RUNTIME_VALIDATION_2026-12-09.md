# Phase 3 runtime validation — 2026-12-09

**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Working branch:** `work/phase-3-inventory-implementation-2026-12-09`  
**HEAD before validation:** `f0c67c18c6530b266a784d0f14382159e5464e3c`  
**Main baseline:** `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Runtime:** Flutter 3.50.2 stable, Dart 3.14.2, Debian 12, isolated ephemeral container.  
**Database target:** disposable SQLite file created under the OS temporary directory and deleted after the smoke test.

## What was run

| Command | Exit | Actual result |
|---|---:|---|
| `flutter pub get` | 0 | Dependency resolution completed. It temporarily changed the lockfile and generated Windows plugin registrant files; those incidental changes were restored. |
| `dart format --output=none --set-exit-if-changed lib test` | 1 | Formatter check reported 91 of 95 files would be reformatted under Dart 3.14.2. Output-only check; no files were formatted or changed. |
| `flutter analyze` | 1 | 250 issues. Includes compile/analyzer errors from missing project files and unresolved symbols, not just style warnings. Examples: missing `ticket_status.dart`, `ticket_models.dart`, `phones_screen.dart`, `ticket_widgets.dart`, and `tickets/providers.dart`; unresolved `PaymentMethod`, `_cents`, `_money`, `normalizePhone`, and related members. |
| `flutter test test/inventory_schema_test.dart` | 0 | 3 tests passed: v26 schema creation, v19→v26 upgrade preserving a sale, and unit factor/dimension constraints. |
| `flutter test test/db_migration_test.dart` | 0 | 3 tests passed: current DB reopen, v19 legacy return migration, and v25 historical accounting migration. |
| `flutter test test/inventory_api_test.dart` | 1 | Test failed to compile because the application library has unresolved symbols including `PaymentMethod`, `_cents`, `_money`, `normalizePhone`, and `_validDate`. No API assertions ran. |
| `flutter test test/stock_test.dart` | 1 | Test failed to compile for the same unresolved application symbols. No stock assertions ran. |
| `flutter test test/pos_test.dart` | 1 | Test failed to compile for the same unresolved application symbols. No POS assertions ran. |
| Disposable SQLite smoke script | 0 | Opened a new temporary DB using the current migration list: user_version=26, `PRAGMA integrity_check` returned `ok`, `PRAGMA foreign_key_check` returned 0 violations, 46 tables. The temporary DB and script were deleted after the run. |

## Interpretation

1. The isolated schema and migration tests pass on this checkout.
2. The app-level inventory, stock and POS tests cannot currently compile due to baseline repository inconsistencies. The analyzer reports missing source modules and unresolved symbols across several domains. This blocks trustworthy feature implementation and integration validation.
3. The formatter check is not clean under the installed Dart 3.14.2 SDK. No mass-formatting was applied because that would create unrelated churn across 91 files.
4. No batch-aware count table or API has been implemented. No new migration was created. Existing migrations remain unchanged.
5. No source-code behavior was changed. The only intended project change in this validation step is this evidence report and the execution status update.

## Safety

- No production database was connected or modified.
- The SQLite smoke database was newly created in a temporary directory and deleted after validation.
- No table or historical record was deleted from any persistent database.
- No old migration was edited.
- No deployment or merge was performed.
- Dependency-generated lockfile/plugin changes were restored; the repository working tree was checked before committing documentation.

## Decision

**Phase 3 remains NOT ACCEPTED.** Schema/migration checks are green, but inventory API, stock and POS integration tests are blocked at compilation. Batch-level stock counting is still absent. Do not proceed to Phase 4.

## Resume point

First resolve the pre-existing missing modules and unresolved server helpers on a separately scoped repair branch (or identify the correct source branch containing them), without merging to main. Re-run analyzer and inventory API/stock/POS tests. Only then add the batch-aware stock-count migration and transactional API, followed by tests for multi-batch counts, stale snapshots, duplicate approval/replay, rollback, FEFO exclusions/tie-breaks/concurrency, transfer atomicity and aggregate reconciliation.


## Follow-up repair of shared server compile blockers — 2026-12-09

Source history showed that the legacy repair/ticket module removal had also removed shared payment and validation helpers still referenced by active supermarket APIs. The follow-up extraction added:
- `source/lib/src/core/payment_method.dart` for the shared payment enum.
- `source/lib/src/server/shared_validators.dart` for phone normalization, amount validation/formatting, date validation and local-day boundaries.
- Narrow import decoupling across active customer, POS, purchase, branch, reports, services, backup and product screens. Deleted repair/ticket routes and UI were not restored.

### Verification
- `flutter test test/inventory_api_test.dart`: PASS — 23 tests.
- `flutter test test/stock_test.dart`: PASS — 4 tests.
- `flutter test test/inventory_schema_test.dart`: PASS — 3 tests.
- `flutter test test/db_migration_test.dart`: PASS — 3 tests.
- Total: **33 passing tests** across the four phase-relevant suites.
- `flutter test test/pos_test.dart`: FAIL — 15 pass, 1 stale repair-domain test fails because the removed `/api/tickets` route returns “المسار غير موجود”. It was not deleted or weakened.
- `flutter analyze --no-pub`: FAIL — 109 issues remain, primarily stale references to removed phones/photo capture, ticket receipt models, license/messaging UI and cloud sync test APIs. This is down from 250 at baseline.

No migration or production database was touched. No historical data was deleted. Phase 3 remains NOT ACCEPTED because batch-aware stock counting, FEFO concurrency, transfer atomicity and aggregate reconciliation still need implementation and evidence. Do not start Phase 4.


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
