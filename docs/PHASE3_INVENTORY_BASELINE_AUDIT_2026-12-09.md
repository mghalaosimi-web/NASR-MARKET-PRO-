# Phase 3 — Inventory Domain Baseline Audit

**Review date:** 2026-12-09  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Audited base:** `main` at `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Audit branch:** `audit/phase-3-inventory-baseline-2026-12-09`  
**Scope:** read-only GitHub source, tree, documentation and test-definition review. No checkout/runtime execution was available in this run.

## Executive decision

**Phase 3 is present in source at an advanced but incomplete implementation level; this audit does not accept the phase.** The current main tree contains product-specific units, milli-base quantities, batches/expiry, FEFO allocation, warehouses, transfers, stock-count documents and reconciliation endpoints. Existing tests cover meaningful flows, but the current main HEAD has no execution evidence supplied by this audit. Older CI evidence in `docs/PHASE_EXECUTION_STATUS.md` refers to a different commit and must not be attributed to current main.

## 1. Actual repository baseline

- Default branch: `main`
- Audited HEAD: `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`
- Main latest commit message: merge of `security/lan-crypto-release-gates`; repository push time reported as 2026-12-08T20:48:20Z.
- Relevant implementation files present in the audited tree:
  - `source/lib/src/server/db.dart`
  - `source/lib/src/server/routes_inventory.dart`
  - `source/lib/src/server/routes_stock.dart`
  - `source/lib/src/features/inventory/products_screen.dart`
  - `source/lib/src/features/inventory/import_screen.dart`
  - `source/lib/src/core/product_sections.dart`
  - `source/lib/src/widgets/barcode_scan.dart`
- Relevant test files present:
  - `source/test/inventory_schema_test.dart`
  - `source/test/inventory_api_test.dart`
  - `source/test/stock_test.dart`
  - `source/test/pos_test.dart`
  - `source/test/db_migration_test.dart`
- Existing design/audit documents:
  - `docs/SUPERMARKET_BATCHES_WEIGHT.md`
  - `docs/INVENTORY_ACCOUNTING_AUDIT.md`
  - `docs/PHASE_EXECUTION_STATUS.md`
  - `SUPERMARKET_SCOPE_AUDIT.md`

## 2. Evidence matrix

| Area | Source evidence | Test/document evidence | Audit status |
|---|---|---|---|
| Product catalog/categories | Product routes/screens and product section module exist | API tests create products; category/section regression tests exist | Implemented baseline; lifecycle/archive/duplicate-category semantics need exhaustive review |
| Barcode | Product-unit API accepts unit barcode; audit/design docs mention barcode uniqueness | Inventory API tests exercise base/package unit barcode values; schema test includes unit constraints | Partial evidence; uniqueness must be confirmed separately for product and product-unit namespaces and race paths |
| Base/package units | `routes_inventory.dart` registers GET/POST/PATCH product-unit endpoints | `inventory_api_test.dart` tests base and carton unit creation and incompatible dimensions | Present; conversion rounding, overflow, immutable historical price/unit snapshots need deeper edge testing |
| Fractional quantities | Milli-base quantity representation is documented and used in API test payloads | API tests cover fractional package sale/return and mass conversion | Present; all UI/import/purchase/return paths need proof of using integer milli quantities |
| Product stock balances | `qty_milli` appears in inventory reconciliation query | API tests assert product quantity after batch receipt/sale/return | Present; source-of-truth and full ledger reconciliation still require execution |
| Stock movements | Stock route and stock movement API are present | Tests read product movements and verify purchase idempotency | Partial; verify every stock mutation has one atomic, auditable movement |
| Warehouses | Warehouse routes and default warehouse behavior present | API test checks warehouse existence after batch receipt | Present; warehouse CRUD, permissions, inactive warehouse behavior and multi-warehouse isolation need broader tests |
| Transfers | Transfer list/create routes registered | Phase status and inventory audit describe batch-aware transfers | Present by source/doc; execution proof on current HEAD not available |
| Stock counts | Count create/list/items/approve routes registered | Existing status explicitly says batch-level count is not implemented; count creation rejects products with batches | Incomplete, release-relevant gap |
| Adjustments | Reconciliation and stock movement surfaces exist | Existing docs require adjustments and audit coverage | Not fully evidenced; enumerate supported adjustment reasons, authorization and reversal |
| Batches/expiry | Batch list/receive/status/dispose and expiry overview routes registered | API tests cover receipt, duplicate batch/date rejection, expiry overview | Present; full lifecycle and date-boundary behavior need execution |
| FEFO | Sales tests explicitly consume earliest expiry and restore source batch on return | Design and phase status document FEFO | Present in code/tests; must verify expired/quarantined exclusion, tie-breaks, concurrency and rollback on current HEAD |
| Import | Inventory import screen exists | No full import acceptance evidence inspected in this audit | Partial/unknown |
| Reconciliation | `GET /api/inventory/reconciliation` compares product, warehouse, batch and stock-movement totals | No executed output available | Endpoint present; reconciliation formula and legacy/opening balance semantics require validation |

## 3. Data ownership and source-of-truth proposal

This is a proposed logical ownership map, not proof of enforced module boundaries.

| Data | Authoritative domain | Key invariants |
|---|---|---|
| Product identity, category, barcode | Catalog | Stable product identity; barcode uniqueness scope explicit; archived products remain referenced by historical documents |
| Product units and conversion factors | Catalog / Unit of Measure | One base unit per product; positive integer factor; no implicit cross-dimension conversion; historical documents retain unit/factor snapshot |
| Product total quantity | Inventory | Must reconcile to warehouse balances for tracked non-serialized products |
| Warehouse stock | Inventory | Sum by product and warehouse; all movement writes transactional |
| Batch quantity | Inventory / Batch ledger | Non-negative; batch product matches movement/product; sum of tracked batches reconciles to warehouse stock |
| Stock movements | Inventory ledger | Append-oriented evidence of receipts, sales, returns, transfers, counts, adjustments, quarantine/disposal |
| Transfers | Inventory | Source decrement and destination increment atomic; transfer lifecycle cannot duplicate stock |
| Stock counts | Inventory control | Expected snapshot and stale-snapshot guard; approval posts a delta once; batch-level count remains unsupported |
| Sales/purchase lines | Sales / Procurement | Source documents link to movement and batch allocations; retries idempotent where supported |
| Batch allocations | Inventory, referenced by Sales | Sum allocations equals line base quantity; return maps back to original batch allocations |
| Cost/valuation | Inventory costing with Accounting integration | Cost method and rounding explicit; weighted average is described in existing phase status; no FIFO claim |
| Audit events | Core/Audit | Actor, operation, source document and timestamp retained |

## 4. Dependency map

```text
Catalog (products, categories, barcodes)
  └── Unit of Measure (base unit, package factors)
       ├── Purchases / receiving
       │    └── Warehouse stock + batch receipt + stock movement
       ├── POS / sales
       │    └── FEFO allocation ── batch allocations
       │         └── stock movement + sales return to source batch
       ├── Transfers ── source warehouse / destination warehouse
       ├── Stock counts ── expected snapshot / actual count / approval delta
       └── Inventory reconciliation
            ├── product quantity
            ├── warehouse quantity
            ├── batch quantity
            └── stock movement ledger
Accounting consumes purchase, sale, return, transfer/adjustment and disposal source events.
Audit captures actor and source document for privileged inventory changes.
```

## 5. Confirmed design limitations and risks

1. **Batch-level stock counts are explicitly unsupported.** The current count creation path rejects any product that has batch rows. A phase acceptance that includes batches and stocktaking must either implement batch-specific count items and approval or explicitly exclude batch-controlled products from this phase.
2. **Reconciliation query is not itself proof of correctness.** It compares product quantity, sum of warehouse quantities, batch quantities when batches exist, and summed stock movement changes. Opening-balance and migration backfill semantics must be independently checked; a ledger sum that omits a valid opening baseline can report false discrepancies or conceal an incorrect baseline.
3. **Integer milli-unit arithmetic requires boundary tests.** Verify factor multiplication overflow, maximum quantity, fractional rounding, price rounding and repeated conversion round-trips.
4. **FEFO needs adversarial coverage.** Verify expired and quarantined batches are never allocated, undated batches rank after dated batches, ties are deterministic, partial allocation across lots is atomic, and concurrent sales cannot overdraw a lot.
5. **Returns must restore the exact source batch allocations.** Partial, repeated, concurrent and over-return cases must preserve the original batch links and be idempotent.
6. **Barcode uniqueness and scope.** Product barcodes and package-unit barcodes must have an explicit shared or separate uniqueness namespace; duplicate and concurrent inserts need database-level enforcement or transactional proof.
7. **Warehouse transfer atomicity.** Verify source/destination balances, batch identities, movement records and accounting effects all commit or roll back together.
8. **Imports and manual stock edits.** Every import path must validate units and barcodes and create auditable stock movements rather than directly overwrite aggregate quantities.
9. **Legacy compatibility.** The old integer quantity columns are mirrored for compatibility according to the design. Verify every mutation keeps legacy and milli fields consistent; do not rewrite historical migrations.
10. **Costing.** Existing phase documentation describes weighted-average base-unit purchase cost, not FIFO. Cost method must be consistent across purchase receipts, returns, sales, batch valuation and reports.

## 6. Safe inspection performed

Read-only GitHub checks performed:
- Read repository metadata and confirmed default branch.
- Listed all branches and latest commits.
- Read recursive Git tree at the audited main SHA.
- Read the current source files and relevant test definitions.
- Read existing inventory/batch design and phase-status documentation.
- Created an isolated documentation branch from the audited main HEAD.

No application command was executed. No Flutter SDK, Dart runtime, local checkout, or isolated SQLite database was available through the read-only GitHub inspection path.

### Commands not run (explicitly)

```bash
cd source
flutter pub get
flutter analyze
flutter test test/inventory_schema_test.dart
flutter test test/inventory_api_test.dart
flutter test test/stock_test.dart
flutter test test/pos_test.dart
flutter test
```

No result is claimed for these commands. No SQLite integrity or foreign-key check was executed. No migration, test DB write, backup, restore, or live DB access occurred.

## 7. Phase 3 gap and acceptance plan

### P0 — before any broad implementation
1. Obtain a disposable checkout and pin it to the exact source commit under review.
2. Run formatting, dependency resolution, static analysis and targeted inventory tests; record actual exit codes and logs.
3. Extract a machine-readable schema snapshot and migration register from the current source without changing old migration entries.
4. Verify product/unit/barcode uniqueness and quantity representation from schema plus write paths.
5. Build isolated fixture databases and run fresh install and supported historical upgrade tests.

### P1 — functional correctness
1. Complete product/category lifecycle and barcode uniqueness tests.
2. Test unit conversion across count, mass and volume dimensions, including invalid dimensions, fractional values, overflow and rounding.
3. Test receipt → batch → warehouse stock → movement consistency.
4. Test FEFO allocation with expiry, quarantine, no-expiry, equal-expiry and multi-batch sale cases.
5. Test partial returns restore exact original batch quantities; test idempotent retries and concurrent over-return.
6. Test transfers across warehouses and batches with forced failure rollback.
7. Test count snapshots, stale count rejection, approval idempotency and batch-level count support or a formally scoped exclusion.
8. Independently recompute inventory balances from source events and compare product, warehouse, batch and movement ledgers.
9. Reconcile weighted-average cost and accounting postings for purchases, sales, returns, disposal and adjustments.

### P2 — UI and operational acceptance
1. Verify product create/edit/archive, category, barcode scanning and import UI.
2. Verify fractional unit entry in purchases, POS, returns, reports and exports.
3. Verify permissions and audit trail for warehouse, count, adjustment, quarantine and disposal operations.
4. Run Windows x64 build and smoke tests only after source tests pass; no publishing or production deployment in this phase.

## 8. Acceptance decision

**Phase 3: NOT ACCEPTED at this audit checkpoint.**

Reason: broad implementation surfaces and tests exist, but the current main HEAD has not been executed in this audit; batch-level stock counting is a known explicit gap; reconciliation, concurrency, FEFO edge cases, imports and end-to-end accounting require stronger proof.

### Resume point for the next task

Start from branch `audit/phase-3-inventory-baseline-2026-12-09`, whose parent is the exact audited main HEAD above. First provision a temporary isolated checkout and runtime. Do not change application code until the targeted test baseline has been run and its output captured. Then address batch-level stock-count design and the highest-risk FEFO/transfer/reconciliation tests in a separate implementation commit. Do not start Phase 4 until a separate closeout review accepts Phase 3.
