# NASR MARKET PRO — Phase 1 Final Audit Report

**Date:** 2026-12-08  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Audited baseline:** `main@5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Audit branch:** `audit/phase-1-final-2026-12-08`  
**Phase 1 result:** Audit completed; release readiness not accepted.

## 1. Repository and runtime baseline

- Repository identity, default branch, permissions, visibility, baseline commit and recursive Git tree were verified through GitHub.
- Default branch is `main`; baseline SHA is `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`.
- Recursive tree contains 307 entries; 110 Dart files, 26 Dart files under test roots, 13 feature folders, 23 screen-named Dart files, and 19 server Dart files were counted from the tree.
- Product architecture is Flutter/Dart Windows-first, Riverpod, embedded Shelf HTTP/WebSocket service, SQLite local persistence, and optional Firebase source/configuration.
- Database schema and migrations are centralized in `source/lib/src/server/db.dart`; source contains migration entries through v26 (27 entries including initial schema).
- Static source scan found 45 distinct `CREATE TABLE` declarations. This is not a live database table count.

## 2. Active supermarket modules

The current source tree contains the following feature folders: auth, branches, customers, home, inventory, pos, purchases, receipts, reports, services, settings, setup and users. The route composition includes retail, customers, shop, POS, inventory, accounting, stock, services, backup, reports, organization and licensing.

The `services` feature and `routes_services.dart` implement electronic wallets and wallet transactions. They are not phone-repair workflows and must remain in the supermarket product.

## 3. Phone/repair legacy findings

The current main source tree does not contain standalone `features/tickets`, `features/phones`, `routes_tickets.dart`, `routes_approval.dart`, or `routes_repair_extra.dart` paths. However, removal is not complete:

- `source/lib/src/core/pos_models.dart` still imports `ticket_status.dart`, exposes warranty and IMEI fields, defines `PhoneUnit`, and exposes repair cash-summary metrics.
- `source/lib/src/features/purchases/purchases_screen.dart` still imports `ticket_status.dart` and `ticket_widgets.dart`; these imports are not present as paths in the audited recursive tree and require reconciliation.
- `source/lib/src/server/api_server.dart` still includes the `technician` role in the role set.
- `source/lib/src/server/db.dart` still contains legacy `tickets`, `ticket_events`, `payments`, `messages`, and `ticket_parts` schema/migration references, IMEI indexes and phone-unit schema; v26 also backfills repair payments/refunds/delivery into journal entries and creates repair-specific accounts.
- Existing schema history and accounting backfills are part of the migration chain. They must not be edited in place.

No production database connection, row counts, foreign-key check against a live database, or tested restore copy was available. Therefore no historical rows or production tables were deleted in this phase. The database cleanup must be a separately verified, additive migration with a disposable legacy database, backup and restore rehearsal, and accounting impact checks. Generic customer/supplier phone contact data, product barcodes, electronic wallets and ordinary inventory units must be retained.

## 4. CI and test evidence

- Workflow run `48133879705` on `83901ee814fcdedfe61461910072d5a0a8e4a14c` failed at the analyzer step. Unit tests, visual previews and Windows packaging were skipped after analyzer failure.
- The audited baseline `5e0661d...` has the same Git tree SHA `4f98b2e81226a811a2a22c5379c05a451855ae21` as the failed run's head commit; the final main commit is a merge commit with that tree. Therefore the source analyzed by the failed run is identical to the audited main tree.
- Retrieved analyzer diagnostics include unresolved `PaymentMethod`, `_cents`, `_money`, `_validDate`, and `_localDayStartUtc` references in route files; a double-to-int assignment error in stock routes; missing cloud members `syncNow` and `cloudError`; and stale visual-test references to removed ticket model/provider symbols.
- The status endpoint for the exact audited main SHA returned `pending` with zero status contexts. No passing exact-head run is available.
- No local Flutter/Dart SDK execution was available; no local `flutter analyze`, `flutter test`, Windows build, installer smoke test, or UI runtime test is claimed.

## 5. Architecture, database and quality risks

**P0 / release blockers**
- Analyzer/CI failure; no successful test run for the audited source tree.
- LAN transport and cryptographic key lifecycle are not accepted for commercial deployment.
- End-to-end backup restore rehearsal is not evidenced.
- No signed production installer/release acceptance.

**P1 / functional acceptance gaps**
- Complete cancellation/reversal and general-ledger/subledger reconciliation.
- Batch-level inventory counting and valuation reconciliation.
- Full supplier refund settlement and customer/supplier balance reconciliation.
- Complete idempotency coverage for all mutating endpoints.
- Outbox remote delivery, retry, conflict resolution and multi-device acceptance.
- Complete API authorization and negative-permission test matrix.

**Governance**
- Main branch is reported unprotected. This audit did not change repository settings.
- No merge, deployment, production database access, migration execution, or release was performed.

## 6. Phase 1 acceptance

Phase 1 repository/system audit deliverables are complete: repository baseline, source-tree inventory, architecture, route composition, database migration/table inventory, module status, CI evidence, legacy feature separation findings, limitations and release blockers have been recorded.

**Phase 1 is complete as an audit gate only.** This does not mean the product is commercially accepted, that CI is green, or that historical repair/IMEI data has been erased.

## 7. Next implementation gate

Proceed to the isolated legacy-removal implementation only after this audit:
1. Remove residual IMEI/PhoneUnit/warranty/repair model and purchase dependencies while preserving ordinary supermarket product units, barcodes and contact phone numbers.
2. Remove the obsolete technician role only after verifying persisted user-role compatibility and mapping existing users safely.
3. Add a new migration that explicitly handles legacy repair tables and repair-only accounting records; do not rewrite migrations v1–v26.
4. Validate on fresh and representative upgraded disposable SQLite databases; capture row counts and foreign-key/integrity checks before and after.
5. Rehearse backup and restore and reconcile supermarket balances, stock and ledger.
6. Run formatter, analyzer, full test suite and Windows packaging CI; inspect actual results before acceptance.

