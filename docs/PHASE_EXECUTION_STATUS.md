# NASR MARKET PRO — Phase Execution Status

**Checked:** 2026-12-04  
**Working branch:** `feature/supermarket-batches-weight`  
**Current branch head at review:** `7916cd94dc3c200ce5b66ab8e7f8997ff6d8d917`  
**Pull request:** #1 — open, draft, not merged

This document tracks evidence-based phase readiness. A source file or route existing is not acceptance evidence by itself.

## Current verified baseline

- Flutter/Dart desktop application with SQLite and a Shelf HTTP API.
- Windows x64 installer workflow exists; the prior recorded Windows smoke test succeeded on commit `ee1152f`.
- The PR contains inventory units, fractional quantities, batches/FEFO, warehouse and accounting foundations.
- The PR explicitly records unfinished distributed outbox delivery, per-batch stock counts, full cancellation/reversal, purchase-return refunds, and tax/e-invoicing.
- The current branch head is `7916cd9`; the successful Windows workflow recorded in the earlier audit was on `ee1152f`, not this documentation-only head. No new push workflow run was returned for `7916cd9`.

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
