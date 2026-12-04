# NASR MARKET PRO — Phase Execution Status

**Checked:** 2026-12-04  
**Working branch:** `feature/supermarket-batches-weight`  
**Current branch head at review:** `a50f3f496813606c50abbcfc7d04b49d046f9639`  
**Pull request:** [#1](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/pull/1) — open, draft, not merged

This document tracks evidence-based phase readiness. A source file or route existing is not acceptance evidence by itself.

## Current verified baseline

- Flutter/Dart desktop application with SQLite and a Shelf HTTP API.
- Database schema is at migration version 20. Migrations v10–v20 add milli-base quantities, product-specific package units, warehouses, batches/expiry, double-entry accounting, return-allocation details, idempotency/outbox foundations, purchase base-unit costs, warehouse transfers, stock-count documents, supplier purchase returns, and cross-table product/package barcode uniqueness triggers, and structured sales-return headers/items with idempotency keys.
- The current source includes package-unit APIs, fractional POS/purchase quantities, FEFO batch allocation, source-batch restoration on sales returns, batch quarantine/disposal, warehouse transfers, supplier purchase returns, accounting journal/trial-balance endpoints, and local outbox event recording.
- Latest successful baseline run: [47249121778](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47249121778) on an earlier commit: **111 tests passed** and analyzer reported **69 info-level diagnostics**. The v20 sales-return changes are on a newer head; latest validation runs [47250364643](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250364643) and [47250357506](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250357506) are pending. Do not treat v20 as CI-verified until these finish.
- An earlier Windows installer smoke test succeeded on a different, older commit. It is not evidence that the current head has passed Windows packaging.
- PR #1 remains draft and unmerged. No production database or live store was changed.

## Verified Priority 1 implementation coverage

- Product-specific base/package units with integer milli-base arithmetic and conversion overflow checks.
- Batch receipt, expiry listing, FEFO sales allocation, return-to-source-batch allocation, quarantine and disposal.
- Weighted-average base-unit purchase cost; FIFO is not implemented.
- Warehouse stock balances and batch-aware transfers.
- Stock-count documents with expected-quantity snapshots and stale-snapshot rejection. **Batch-level stock counting is not implemented**; count creation rejects products that have batch records.
- Supplier purchase returns with stock reduction, supplier payable adjustment, accounting variance and an idempotency key. Cash refund/settlement is not implemented.
- Double-entry posting for the supported transaction categories, plus journal and trial-balance endpoints.
- Idempotency keys are present for sale creation, purchase creation and supplier purchase returns. Sales-return idempotency is now implemented in schema v20 and the return handler checks and commits within one SQLite transaction. Regression tests were added for idempotent replay and concurrent over-return prevention; the latest CI run is still pending. Idempotency for every other mutating operation remains incomplete.
- Durable local outbox records are written for major commercial operations. A remote delivery worker, retry/backoff transport and multi-device conflict-resolution protocol are not implemented.
- The integration suite contains explicit cases for package conversions, FEFO, fractional sales/returns, quarantine/disposal, weighted-average costing, transfers, stock counts, supplier returns, barcode uniqueness and overflow boundaries.

**Priority 1 status: partially implemented and not accepted for shop production.** Full source-document cancellation/reversal, batch-level stock counts, cash refund handling for supplier returns, complete idempotency coverage, and broader accounting reconciliation still need implementation and acceptance tests.

## Priority 0 — release safety

### Findings from source review

1. **LAN transport is plaintext HTTP.** The server binds to `InternetAddress.anyIPv4` on port 8743. API authentication uses Bearer tokens, but HTTP does not protect credentials or session tokens in transit from an attacker able to observe the LAN. Treat this as a release blocker for untrusted/shared networks. Do not expose the service to the public internet.
2. **Custom cryptographic construction requires replacement or independent expert validation.** `secret_box.dart` implements a bespoke HMAC-derived stream construction and truncated HMAC authentication. Do not treat this as production-grade encryption solely because it uses HMAC-SHA256. Select a maintained, standard authenticated-encryption implementation and define key lifecycle/rotation before relying on it for sensitive data.
3. **Password hashing is implemented as PBKDF2-HMAC-SHA256 with 60,000 iterations.** This needs a documented security review and migration strategy before changing parameters; do not silently change the stored hash format.
4. **Backup creation uses SQLite VACUUM INTO and archives the database plus selected files.** This is a useful snapshot mechanism, but backup/restore acceptance has not been demonstrated by a restore test against disposable clean and upgraded databases.
5. **Restore validation is shallow before staging.** The staging endpoint checks that the ZIP contains `nasr_market.db`; the startup restore path then decodes and writes archive entries. Add preflight validation of archive integrity, expected manifest/version, database integrity and required files before replacing the live database. Preserve a recoverable pre-restore snapshot and ensure failure leaves the original database usable.
6. **WebSocket authentication is present** through `_authenticate(req)`; it must be included in integration tests alongside role-protected HTTP routes.
7. **Setup is restricted to loopback** and refuses setup after a shop record exists. Keep these controls covered by tests.

### Required acceptance evidence

- LAN threat model, transport decision, firewall scope and negative tests for unauthenticated/unauthorized API and WebSocket access.
- Standardized encryption design with key storage, rotation and backward-compatible migration plan.
- Backup creation, archive corruption rejection, restore to a disposable database, post-restore `PRAGMA integrity_check`, and rollback/failure-path tests.
- Clean Windows 10/11 x64 install/upgrade/uninstall acceptance, plus license and attribution review.
- Verify About-screen names, roles, credentials and biographies with the owner.

**Priority 0 status: not accepted.** The current evidence is insufficient for a production-ready claim.

## Priority 1 — shop acceptance

Acceptance must cover complete end-to-end workflows, not just endpoint existence:

- Product lifecycle, barcode uniqueness, base/package units, fractional quantities and precision boundaries.
- Purchases, partial receipts, batch/expiry capture, weighted-average valuation, supplier balances and purchase returns/refunds.
- POS sale, FEFO batch allocation, discounts/payments, sales returns, cancellation/reversal and idempotent retries.
- Warehouse transfers, batch-aware stock counts, adjustments, quarantine/disposal and stock reconciliation.
- Double-entry posting for every supported operation; trial balance, source-document reconciliation, opening balances and period reports.
- Cash drawer open/close, user permissions, audit history, Arabic receipts, printer configurations and hardware acceptance.

Known PR limitations that must be closed or explicitly excluded from release: batch-level stock count; complete sale/purchase cancellation and reversal; purchase-return refund flow; idempotency for every mutating operation; legacy integer-only stock entry screens; and reconciliation of opening balances.

## Priority 2 — Android client

- Define supported Android versions/devices and signing ownership.
- Test discovery, authentication, secure transport, reconnect/offline behavior, migrations and package identity on real devices.
- Produce signed APK/AAB only after acceptance; current Android path is experimental and is not an approved production release.

## Priority 3 — cloud and multi-branch

- Keep cloud sync opt-in.
- Provision a separately owned Firebase project and review Firestore rules with emulator tests.
- Implement durable remote outbox delivery, retry/backoff, deduplication, observability and conflict resolution.
- Reconcile inventory and accounting across branches; current organization summary/stock/transfer paths must not be mistaken for complete multi-device transaction synchronization.
- Test offline operation, duplicate delivery, reordered events, partial failures and branch removal.

## Priority 4 — operational maturity

- Structured diagnostics and privacy-aware crash reporting.
- Backup retention, off-device backup verification, restore drills, upgrade/rollback and support procedures.
- Signed Windows distribution, reproducible release metadata, release notes and checksums.
- Migration regression matrix from supported historical database versions.
- Performance/load testing for realistic catalog sizes, concurrent POS use and database contention.

## Execution guardrails

- Work on `feature/supermarket-batches-weight`; do not modify `main` directly.
- Do not merge PR #1, publish releases, activate cloud sync, or run migrations against a live store without explicit approval.
- Use disposable test databases for all migration and restore experiments.
- Record exact commit SHA, test commands, results and artifacts for every acceptance gate.
- Do not mark a phase complete without evidence for each required acceptance criterion.
