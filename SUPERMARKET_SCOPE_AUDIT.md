# Supermarket Scope Audit — 2026-12-06

## Executive result

The repository is not yet a supermarket-only product. The current branch replaces several preview fixtures and removes repair revenue from the branch summary, but phone-repair and IMEI functionality remains in application source and server APIs.

This is a source-level inventory, not evidence that the application was built, analyzed, or tested locally: Flutter and Dart are not installed in the audit environment. After the audit documentation was committed, GitHub Actions runs 47674518256 and 47674821418 (Windows build and installer workflow, PR event) were observed in progress; the latter validates the visual-test cleanup commit and its result is pending.

## Confirmed remaining legacy scope

| Area | Evidence in source | Status |
|---|---|---|
| Repair intake and workflow | source/lib/src/features/tickets/intake_screen.dart, ticket_detail_screen.dart, ticket_dialogs.dart, ticket_parts.dart, tickets_screen.dart | Present |
| Phone/IMEI inventory | features/phones/phones_screen.dart, core/pos_models.dart, features/purchases/purchases_screen.dart | Present |
| POS serialized-device sales | CartLine.unit, SaleItem.imei, phone-unit selection and IMEI display in POS | Present |
| Repair APIs | routes_tickets.dart, routes_approval.dart, routes_repair_extra.dart | Registered by api_server.dart |
| Repair-related shop messages | routes_shop.dart includes ticket message preview/log endpoints | Present |
| Repair accounting | repair payment/refund and repair delivery journal backfill in db.dart; repair metrics in POS cash summary and reports | Present |
| Customer history | customer API/UI joins customer records to tickets and presents device counts/history | Coupled |
| Repair configuration | repairWarrantyDays and repair warranty controls in shop settings | Present |
| Visual tests | The ticket intake/detail, phone inventory and used-device screenshot scenarios and their demo ticket/IMEI fixtures were removed from test_visual/screens_test.dart. The report API still returns legacy repair metrics. | Partially cleaned |
| Database schema | tickets, ticket_events, payments, ticket_parts, IMEI-indexed units and repair-related migrations | Present |
| User-facing help | Firebase public guide still describes device intake, repair status and spare parts | Present |

## Important separation

A phone number field used to contact a supermarket customer or supplier is not a phone-repair feature and must remain. Generic mobile-device comments, SMS gateway support, and branch connectivity are not evidence of phone-shop functionality.

The supermarket product must retain sales, purchases, stock, customer accounts, suppliers, cash drawer, branches, reporting, users/roles, audit, backup/restore, receipts, and barcode scanning.

## Data safety constraints

1. Do not delete or rewrite historical migration definitions.
2. Do not drop legacy tables or erase repair/IMEI records as part of UI/API removal.
3. Do not run migrations against production or modify production data in this task.
4. Keep the old database schema readable during transition; historical data may be needed for audit, reconciliation, or a separately approved export.
5. Do not remove generic customer phone numbers, supplier contact numbers, SMS transport, or product barcode support.
6. Do not change the database filename, encryption derivation labels, or compatibility identifiers without a dedicated migration and recovery plan.

## Safe implementation sequence

### Phase A — application surface
- Remove phone repair, device intake, IMEI capture/checking, used-device purchasing, repair warranty and repair-specific settings from all navigable screens and dialogs.
- Remove repair-only cards, cash summary lines, report rows, help text, and preview test scenarios.
- Preserve generic customer and supplier contact fields.

### Phase B — API boundary
- Remove or return a stable 404 for repair-only API routes: ticket CRUD/status/payment/delivery, warranty check, repair reminders, repair parts, ticket-linked messages, and repair approvals.
- Keep customer, staff, dashboard, inventory, POS, purchasing, cash, accounting, backup, and branch APIs operational.
- Refactor shared route files before removing any route registration; customer and dashboard endpoints currently share the ticket route part.

### Phase C — business logic and tests
- Remove phone-unit/IMEI behavior from POS and purchasing while retaining fractional product units, product batches, barcodes, and normal inventory movements.
- Reconcile customer balances, cash summaries, reports, and accounting without repair revenue or repair receivables.
- Replace repair-specific tests with supermarket acceptance tests; do not merely delete assertions that expose regressions.
- Keep migration compatibility tests for legacy databases.

### Phase D — persistence and documentation
- Retain legacy tables initially, explicitly mark them as deprecated and unused by the current product.
- Only propose a later data archival/removal migration after row counts, foreign keys, accounting references, backup/restore, and export/rollback have been verified on disposable copies of representative old databases.
- Update user guide, README, roadmap, and release notes to match implemented behavior.

## Verification requirements before calling this complete

- Flutter format and static analysis pass.
- Full unit/widget/integration test suite passes.
- API tests prove repair endpoints are no longer exposed while supermarket/customer endpoints remain functional.
- Fresh-database and upgraded-legacy-database migration tests pass.
- POS sale, purchase receipt, return, stock movement, customer balance, cash close, accounting ledger, and report reconciliation tests pass.
- Windows x64 build and installer smoke test pass in GitHub Actions.
- Visual preview artifacts are regenerated from the final branch and inspected.

## Current branch boundary

Branch: fix/supermarket-demo-catalog-and-branch-names

This audit does not authorize merging, publishing, production database changes, or destructive legacy-data migration. The open Draft PR remains the review boundary.
