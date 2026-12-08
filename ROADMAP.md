# Roadmap

This roadmap distinguishes the intended supermarket product from code that is present, work that remains, and work that requires operational approval. Listing a module in the target scope does not mean it is complete or release-ready.

## Current baseline

- Windows x64 Flutter desktop application.
- Local SQLite persistence and embedded LAN HTTP service.
- Supermarket-oriented preview fixtures and selected navigation/visual-test cleanup are present on the conversion branch.
- The application is **not yet supermarket-only**: legacy repair, ticket, phone/IMEI, used-device, repair API, repair accounting, and repair-reporting code remains in the repository. See `SUPERMARKET_SCOPE_AUDIT.md`.
- Arabic/English localization foundation.
- Windows installer workflow exists; workflow success is not proof that the product scope, licensing, security, or business workflows are complete.

## Priority 0 — isolate legacy repair without data loss

- Extract customer, staff, dashboard, authentication, and other shared endpoints from route modules that also register repair/ticket endpoints.
- Remove repair-only navigation, screens, dialogs, settings, message handlers, and background reminder work after shared dependencies are isolated.
- Remove repair-only API registrations while proving that customer, staff, dashboard, POS, inventory, purchasing, cash, accounting, backup, and branch APIs remain operational.
- Remove phone-unit/IMEI and used-device behavior from new POS and purchasing flows without breaking historical invoice reads or generic stock behavior.
- Reconcile cash summaries, customer balances, accounting journals, and reports so new supermarket activity does not include repair revenue, refunds, parts, or technician commissions.
- Preserve all legacy tables, records, and historical migration definitions during this application conversion. No destructive schema cleanup is in scope.

## Priority 1 — supermarket acceptance

- Verify product create/edit/archive/search, categories, barcode scanning, fractional quantities, packaging-unit conversion, stock movements, and low-stock behavior.
- Implement and test batch/lot tracking, expiry dates, expiry alerts, and purchase receiving by batch for perishable products.
- Verify POS sale, discounts, returns, receipt printing, purchase receipt/returns, supplier balances, customer balances, cash close, and accounting reconciliation.
- Add supermarket-only API, domain, widget, and integration acceptance tests; do not simply delete repair tests without replacing coverage for shared stock and accounting invariants.
- Test Arabic receipts and supported printer configurations on representative hardware.

## Priority 2 — legacy database compatibility and recovery

- Test fresh database initialization and upgrades from representative legacy database copies.
- Verify historical customer, invoice, payment, stock, accounting, repair, and IMEI-linked records remain readable where required.
- Verify backup, restore, interrupted-write recovery, row counts, foreign keys, and accounting reconciliation on disposable copies.
- Consider any future archival or retirement migration only through a separately reviewed proposal with export, rollback, and recovery evidence. Never drop legacy tables as part of UI/API removal.

## Priority 3 — release security and licensing

- Complete security review of LAN transport, authentication/authorization, cryptographic storage, and firewall behavior.
- Confirm redistribution rights and third-party license obligations before distributing binaries.
- Validate the complete Windows release and installer process on a clean Windows 10/11 x64 machine after the product-scope acceptance gates pass.

## Priority 4 — Android, cloud, and multi-branch

- Establish a supported Android release scope and signing ownership.
- Validate host discovery, authentication, LAN connectivity, and reconnect behavior on real devices.
- Review Firebase rules with emulator tests and privacy requirements before enabling cloud features.
- Design conflict handling, retries, offline queues, idempotency, and observability before enabling branch synchronization.
- Verify tenant isolation, license enforcement, and white-label branding controls with automated tests before commercial use.

## Priority 5 — operational maturity

- Add structured diagnostics and crash reporting with privacy controls.
- Define support, backup retention, upgrade, and rollback procedures.
- Automate release notes, checksums, and signed Windows distribution.
- Add regression tests for database migrations and high-risk workflows.
