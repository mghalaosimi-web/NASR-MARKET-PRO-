# NASR MARKET PRO — Phase Execution Status

**Checked:** 2026-12-04  
**Working branch:** `feature/supermarket-batches-weight`  
**Reviewed application source head:** `c433769a935e843db6fb9c62bae91a19c2b53f8b`  
**Documentation update:** this file is being refreshed after verification of that source head.  
**Pull request:** [#1](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/pull/1) — open, draft, not merged

This document tracks evidence-based phase readiness. A source file or route existing is not acceptance evidence by itself.

## Current verified baseline

- Flutter/Dart desktop application with SQLite and a Shelf HTTP API.
- Database schema is at migration version 20. The branch contains package units, milli-base quantities, batches/expiry, FEFO allocation, warehouse transfers/count documents, supplier purchase returns, double-entry foundations, local outbox records and structured sales-return documents.
- Reviewed application source head: `c433769a935e843db6fb9c62bae91a19c2b53f8b`.
- Pull request #1 validation run: [47250962170](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250962170) — both `validate` and `windows` jobs completed successfully on the reviewed source head.
- Linux validation: `flutter test` completed with **114 tests passed**. `flutter analyze` completed with **68 info-level diagnostics**; no analyzer errors or warnings blocked the job.
- Windows validation: release build and Inno Setup packaging completed; installer smoke test installed the x64 executable, verified the uninstaller, and completed silent uninstall successfully.
- Windows artifact: [NASR-MARKET-PRO-Windows-Setup.zip](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250962170/artifacts/15801775923), artifact ID `15801775923`, size 38,771,718 bytes, SHA-256 of uploaded artifact archive `392175131fac33924dd5abe6030e9ace36fdc9be4ba2fd6f1f96eb0dc42b89eb`. This is a CI artifact, not a signed production release.
- PR #1 remains open and draft. No production database was touched, no live migration was run, and no release was published.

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

## Latest source-head verification (2026-12-04)\n\n- PR validation run [47250962170](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250962170), source SHA `c433769a935e843db6fb9c62bae91a19c2b53f8b`: Linux validate and Windows jobs both succeeded.\n- Linux test output: `All tests passed!` at `+114`; analyzer: `68 issues found` (info-level diagnostics).\n- Windows installer smoke output: `PASS: installer installed, x64 executable verified, and silent uninstall completed.`\n- Artifact archive digest and ID are recorded above. No application source code was changed in this verification pass; the pass corrects stale status documentation and records a restore-path risk that needs a dedicated tested fix.\n\n## Execution guardrails

- Work on `feature/supermarket-batches-weight`; do not modify `main` directly.
- Do not merge PR #1, publish releases, activate cloud sync, or run migrations against a live store without explicit approval.
- Use disposable test databases for all migration and restore experiments.
- Record exact commit SHA, test commands, results and artifacts for every acceptance gate.
- Do not mark a phase complete without evidence for each required acceptance criterion.


## Independent handoff verification — 2026-12-04 11:33 Asia/Aden

### Repository and PR identity
- Repository metadata confirms default branch `main`; work branch is `feature/supermarket-batches-weight`.
- PR #1 is **open, draft, not merged**, targeting `main`. PR head at the start of this review: `5454178f29af57d3cae364d2d965b004e2d7c125`; base SHA: `9e6a8730d09a93c06a70e781c7e99076220f7b55`.
- The preceding application-source commit remains `c433769a935e843db6fb9c62bae91a19c2b53f8b`; `5454178` is the documentation refresh commit, not an application-code change.
- No merge, release, deployment, production DB access, or live migration was performed in this review. GitHub's remote refs were inspected; a developer's local working tree cannot be attested from GitHub API evidence.

### Current-HEAD CI evidence
- The exact current PR HEAD `5454178f29af57d3cae364d2d965b004e2d7c125` has PR workflow run [47257779944](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47257779944): both `validate` and `windows` jobs completed successfully.
- Linux validation on that exact HEAD: `flutter analyze --no-fatal-infos` completed with **68 info-level issues**; `flutter test --reporter expanded` completed with **114 tests passed**.
- Windows on that exact HEAD: build/package job and installer smoke-test step succeeded. Log confirms: `PASS: installer installed, x64 executable verified, and silent uninstall completed.`
- Windows installer archive artifact: [NASR-MARKET-PRO-Windows-Setup](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47257779944/artifacts/15804163384), artifact ID `15804163384`, size 38,778,576 bytes, archive SHA-256 `65d811ee2b7103e53f0819d3eecd56d2736c4de07329ac75dd3e253ec08ae424`. The installer executable SHA-256 recorded in the Windows job log is `80B3985C5FBB7E4859495DA9984C0FAC50F1766D52637E49451DE9918CD3F1F5`. This is a CI artifact, not a signed production release.
- The earlier run [47250962170](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47250962170) verified application source SHA `c433769a935e843db6fb9c62bae91a19c2b53f8b`; it is not substituted for current-HEAD evidence. The later run above independently covers the documentation-only head as well.

### Handoff status matrix
| Area | Status | Evidence / remaining work |
|---|---|---|
| Branch isolation and PR state | Verified | PR remains open/draft and unmerged; base is main. Remote branch inspected; local clone state unavailable. |
| Linux tests and static analysis | Verified with caveat | 114 tests pass on current HEAD; 68 info diagnostics remain. |
| Windows build and installer smoke | Verified with caveat | Current-HEAD job succeeded; x64 install, executable verification and silent uninstall passed. Artifact is unsigned/non-release. |
| Units, fractional quantities, batches, FEFO, transfers | Partial | Implemented paths and integration coverage exist; full store acceptance and reconciliation are not demonstrated. |
| Inventory counts | Incomplete | Batch-level counting is not implemented; current count flow rejects products with batch records. |
| Costing | Partial | Weighted-average costing implemented; FIFO is not implemented. Opening-balance reconciliation remains unresolved. |
| Sales returns | Partial | Structured v20 records, transactional over-return checks and idempotency regression tests exist; historical pre-v20 returns are not backfilled. |
| Supplier returns | Partial | Payable adjustment and idempotency exist; cash refund/settlement flow remains absent. |
| Accounting | Partial | Double-entry posting exists for supported transaction types; full source-document reversal, opening balances and end-to-end reconciliation are not accepted. |
| Idempotency | Partial | Implemented for selected mutations only; not every mutating operation. |
| Multi-device sync | Incomplete | Local durable outbox exists; no remote delivery worker/retry/backoff/conflict-resolution protocol. |
| LAN transport and cryptography | Release blocker | HTTP plaintext on LAN; bespoke encryption requires standard AEAD migration/validation and key lifecycle plan. |
| Backup/restore | Release blocker | Source review found shallow archive validation and no pre-swap SQLite integrity preflight/atomic rollback proof. No isolated restore drill was executed in this review. |
| Android | Not accepted | Experimental, unsigned, no real-device acceptance. |
| Production readiness | Not accepted | Security, restore, batch count, reversals, supplier settlement, synchronization and accounting reconciliation remain open. |

### Independent review conclusion
Current-HEAD CI is green for both Linux validation and Windows packaging/smoke test. This establishes build/test evidence only; it does not establish operational or accounting correctness in a live shop. No source-code defect was safely changed during this independent verification pass because the remaining blockers require coordinated design and migration/testing rather than a narrow cosmetic patch. No database migration was run in this review.

### Safety and next acceptance gates
1. Design and test a trusted LAN transport boundary (TLS with manageable trust, or a constrained VPN/tunnel deployment) and verify all HTTP/WebSocket authorization paths.
2. Replace or independently validate the bespoke secret-box construction using a standard AEAD scheme with backward-compatible data/key migration tests.
3. Implement staged backup extraction, archive/manifest checks, SQLite `PRAGMA integrity_check`, atomic replacement and rollback; prove restore on disposable clean and upgraded databases.
4. Add batch-level stock counts and reconcile product, warehouse, batch, stock-movement and general-ledger values.
5. Complete source-document cancellation/reversal, supplier cash settlement, broader idempotency and remote outbox delivery/conflict handling.
6. Run a documented store-acceptance scenario with disposable data and hardware; obtain owner approval before any production migration or release.

This section records review evidence only. It does not authorize merging, release, cloud activation, or production database changes.


## Backup/restore hardening follow-up — 2026-12-04

### Implementation on the feature branch
- Restore staging now validates the ZIP checksum, application manifest (app, version and timestamp), required database/manifest entries, duplicate critical entries, supported entry paths, per-entry and total expanded-size limits, and rejects path traversal.
- The selected restore archive must resolve inside the managed dataDir/backups directory; arbitrary external paths are rejected.
- The staged SQLite database is opened separately and checked with full PRAGMA integrity_check, expected shop and settings tables, and supported schema version range 1–26 before the active database is touched.
- Startup restore extracts into a staging directory on the same data volume, retains the previous database/WAL/SHM/logo/files in a before-restore timestamped safety directory, swaps staged content into place, and attempts rollback on any swap failure.
- The restore.pending marker is retained on validation or replacement failure and removed only after successful replacement.
- Added source/test/backup_restore_test.dart: valid backup preflight, corrupt archive rejection with active DB preservation and pending marker retention, successful restore with a pre-restore safety copy, and path-traversal rejection.
- No schema migration was added or changed by this restore patch. No production database was opened and no live migration was run.

### Verification evidence
- The intermediate source/test head 387d00abe2981bac5122621b7eaff09fde50fd09 passed GitHub Actions run [47438177084](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47438177084): analyzer completed successfully with 69 info diagnostics; 118 tests passed.
- Final source head including ZIP checksum verification: a50b2938990597ed087ceed714eafd61a9a51354.
- Exact-source-head validation for a50b2938990597ed087ceed714eafd61a9a51354 passed in [PR run 47438274297](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47438274297): analyzer succeeded with 69 info-level diagnostics and no blocking analyzer errors; **118 tests passed**. The paired push run [47438268991](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47438268991) also passed its validation job on the same SHA.
- Windows build, installer packaging and smoke test are running in the dependent Windows job for the exact source head; results are not yet accepted until the job completes.

### Remaining acceptance limitations
- A disposable restore drill against a real clean database and an upgraded v19 database has not yet been completed; automated tests are not a substitute for a full operational restore rehearsal.
- ZIP expansion limits are checked after the archive decoder materializes entries. Review the archive decoder's resource limits or upgrade strategy before accepting untrusted backup files in production.
- Backup retention, off-device copy verification, and a documented recovery runbook remain operational acceptance work.
- Restore status: implementation added; production acceptance remains partial/pending. Keep PR #1 draft and do not merge or release based on the intermediate test run.



## Independent accounting, returns and idempotency follow-up — 2026-12-05
This section supersedes the earlier status rows for historical returns, supplier settlement, accounting, idempotency, backup schema range, and the earlier statement that no safe source changes were made.

### Implemented on feature/supermarket-batches-weight
- **Migration v21 — legacy sales returns:** creates a deterministic legacy return document for pre-v20 aggregate return counters and associated returned quantities/batch allocations. It records the migration time as the document creation time and labels the original return date/payment tender as unknown; it does not invent either.
- **Migration v22 — supplier refunds:** adds supplier_refunds linked to supplier and purchase-return documents. POST /api/suppliers/:id/refunds accepts a payment method and amount, creates a cash movement and balanced journal entry, and caps the refund at both the unrefunded return value and the supplier's actual credit balance. Supplier balance calculation now includes refunds.
- **Migration v23 — idempotency ledger:** adds idempotency_requests with a unique (scope, request_key), canonical request JSON and stored response JSON. Same key/same payload replays the original response; same key/different payload returns HTTP 409. The record is written in the same database transaction as the mutation.
- **Idempotency coverage expanded:** sale and purchase creation/returns; supplier/customer payments and supplier refunds; cash movements/close; stock adjustments; warehouse transfers; inventory-count approval; batch receipt/disposal; repair payments/delivery; opening balances and opening-balance reversal. The key remains optional for compatibility; clients must send idempotencyKey to receive retry protection. Other mutation routes are not yet covered.
- **Migration v24 — owner drawings:** adds account 3400 and journals owner withdrawals.
- **Migration v25 — safe cash:** adds account 1110, journals over/short cash at drawer close, transfers retained drawer cash to the safe account, supports owner-only safe-to-drawer transfers, and backfills historical counted-minus-kept cash movements from closed register sessions. Null historical kept-cash values are conservatively treated as retained in the drawer.
- **Migration v26 — repair accounting:** adds customer advances (2300) and repair service revenue (4400), and backfills historical repair payments/refunds and delivery revenue recognition into balanced journals.
- **Repair accounting runtime:** deposits and pre-delivery collections credit customer advances; delivery recognizes service revenue and the remaining receivable; post-delivery collections reduce receivables; refunds post to advances or contra-revenue based on ticket state.
- **Purchase-return concurrency:** moved returnable-quantity checks and stock/batch writes into one transaction, rejects duplicate purchase-item lines in one return, and binds idempotency to the purchase ID and exact payload.
- **Opening balances:** POST /api/accounting/opening-balances accepts balanced balance-sheet entries and an effective date. It rejects customer, supplier, inventory, cash, bank and customer-advance control accounts until their operational subledgers can be seeded consistently.
- **Reconciliation:** GET /api/accounting/reconciliation compares trial balance, cash drawer, safe cash, customer receivables (sales and delivered repair tickets), supplier payables, customer advances and weighted-average inventory value. It returns differences rather than silently adjusting balances.
- **Unsafe journal reversal blocked:** journal-only reversal is restricted to opening-balance entries. Sale, purchase, repair and inventory source documents cannot have their ledger entry reversed independently of the operational document.

### Verification evidence and current-head status
- Intermediate code head `ee724ade1eb40f362101bb39fd3d1ca7f63b539d` passed GitHub Actions run [47444260753](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47444260753): Flutter analysis completed with 71 info-level diagnostics and no blocking analyzer errors; **122 tests passed**.
- A subsequent test run found a fixture defect (the migration test omitted the required customer phone). The fixture was corrected on the feature branch; no production data was involved.
- Current source head at report time: `a3d3420a6e8eb6a1851141e96d2eb431715f0cbd`. Exact-head PR validation [47444715384](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47444715384) and push validation [47444705951](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47444705951) were queued when this report was written. Therefore the 122-test result above is not claimed for the current head.
- Windows build/installer/smoke results for the current head are not yet verified.

### Acceptance status
| Area | Status | Evidence / remaining work |
|---|---|---|
| Pre-v20 sales returns | Implemented; CI pending on current head | v21 backfill test added; source tender/date remain explicitly unknown where unavailable |
| Supplier return cash settlement | Implemented; CI pending | Supplier credit cap, cash movement, balanced journal and idempotent replay test added |
| Purchase return atomicity | Implemented; CI pending | Validation and stock/batch mutation are in one transaction; concurrent same-stock behavior still needs stress testing |
| Double-entry repair/cash operations | Implemented for covered operations; CI pending | Runtime journals and v26 historical repair-payment backfill added |
| Opening balances | Partial | General-ledger opening entries supported only for non-control balance-sheet accounts; detailed operational subledger opening imports are still missing |
| Reconciliation | Partial | Drawer, safe, receivables, payables, advances and weighted-average inventory checks exist; bank/e-wallet reconciliation and batch-cost valuation are not complete |
| Idempotency | Partial | Core financial and stock mutations listed above; keys are optional and remaining mutating endpoints need coverage |
| Source-document cancellations | Incomplete / blocker | No complete sale, purchase, repair-ticket or transfer cancellation workflow yet. Direct journal-only reversal is blocked to prevent ledger/stock/cash divergence |
| Full stock valuation | Partial | Reconciliation uses weighted-average product cost; batch-specific costing/FIFO and batch-level stock counts remain open |
| Multi-device synchronization | Incomplete | Durable outbox exists, but remote worker, retry/backoff and conflict resolution remain unaccepted |
| Windows installer | Pending current HEAD | Earlier run evidence must not be carried forward to this source SHA |
| Production readiness | Not accepted | Current-head CI, Windows, real restore drill, operational acceptance, source-document cancellations and remaining reconciliation gates are open |

### Safety boundary
All edits in this follow-up target only `feature/supermarket-batches-weight`. PR #1 remains draft/open/unmerged. No change was made to `main`, no production database was opened, no production migration was executed, and no deployment or release was performed.



## Exact-head verification update — 2026-12-05
- Source SHA `de28a1665436e874e46046f168d765869f3777df` passed exact-head PR validation [47445330679](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47445330679) and push validation [47445322970](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47445322970).
- Flutter analyzer completed without blocking errors; 71 info-level diagnostics remain.
- **123 tests passed** on that exact source SHA. This includes the corrected v25-to-v26 repair-ledger migration fixture with required phone and normalized-phone fields.
- Windows job `145434090925` in push run [47445322970](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47445322970) had started but had not yet completed Flutter installation, Windows packaging, installer smoke or artifact upload at the time of this update. Windows remains unaccepted until those steps pass.
- This report update is documentation-only; the tested application source SHA remains `de28a1665436e874e46046f168d765869f3777df`.


## Final CI completion — 2026-12-05

- Exact application source SHA: `de28a1665436e874e46046f168d765869f3777df`.
- PR validation run [47445330679](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47445330679): both `validate` and `windows` jobs completed successfully.
- Push validation run [47445322970](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47445322970): both `validate` and `windows` jobs completed successfully.
- Windows job completed Flutter installation, Inno Setup installation, Windows build/package, installer smoke test and artifact upload. The smoke test installed the app silently, verified the installed executable is a valid x64 PE and verified silent uninstall removed the executable.
- Windows CI artifact: [NASR-MARKET-PRO-Windows-Setup.zip](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47445322970/artifacts/15900485464), artifact ID `15900485464`, size 38,792,186 bytes, archive SHA-256 `617195a46d89e56c135f7b628d4ddb66786ced0715d6fe99623bb99874c93ed5`. It is an unsigned CI artifact, not a production release.
- Linux test result remains **123 tests passed** on the exact source SHA; analyzer completed with 71 info-level diagnostics and no blocking errors.
- The branch tip after this evidence was recorded is documentation-only; a new workflow run is required to verify that resulting documentation commit's checks. Do not transfer source-test evidence to a later code SHA.
- This closes the pending Windows CI/installer-smoke evidence item only. It does not close production acceptance, security/transport, full source-document cancellation, operational opening balances, bank/e-wallet reconciliation, batch-level counts/costing, remote outbox delivery/conflict handling, or real-shop acceptance.
- PR #1 remains open/draft/unmerged. No `main` change, production database access, live migration, deployment or release occurred.


## Merge and current delivery status — 2026-12-06 (supersedes earlier draft/unmerged statements)

- PR [#1](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/pull/1) was explicitly approved for merge by the project owner and merged into `main` on 2026-12-05 22:52:20 UTC.
- Merge commit: `a36d613f4c78df90e51132a0657ed792c313015c`.
- Merged PR head: `ea42b4e0e7b2b3db14099c3aa922f16a277b529d`; feature branch was 282 commits ahead and 0 behind main at merge time.
- Exact-head PR validation run [47573556036](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47573556036) completed successfully on the PR head: Linux analyzer passed, **123 tests passed**, Windows build/package passed, installer smoke test passed, and Windows installer artifact uploaded. The Windows smoke test performed silent install, verified x64 PE executable, and silent uninstall.
- CI artifact: [NASR-MARKET-PRO-Windows-Setup.zip](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47573556036/artifacts/15955901206), artifact ID `15955901206`. This is a CI artifact, not a signed release.
- No production database was accessed, no production migrations were run, and no deployment/release was performed by this merge.

### Remaining acceptance gates (still open)
1. LAN transport is plaintext HTTP; secure transport and authentication/session protection in transit are not accepted.
2. Replace bespoke cryptographic construction with standard AEAD and a compatible key/version migration plan.
3. Complete disposable backup/restore rehearsal, including corruption/failure injection, integrity verification and rollback proof.
4. Implement full source-document cancellation/reversal workflows for sales, purchases, repair tickets and transfers, atomically covering stock/batches, cash, receivables/payables and journals.
5. Implement operational subledger opening imports for customers, suppliers, cash/bank, inventory and customer advances.
6. Complete bank/e-wallet reconciliation and batch-specific valuation/costing.
7. Implement batch-level stock counts; current general count flow rejects products that have batch records.
8. Extend idempotency to remaining mutating routes; current coverage is selected operations and keys remain optional for compatibility.
9. Implement remote outbox delivery worker, retry/backoff, dead-letter/replay and conflict resolution.
10. Complete real-shop acceptance, upgrade/rollback rehearsal, and Android security/signing/device acceptance before any distribution.

**Delivery decision:** source merged to main; not production-ready and not approved for deployment/release. Historical notes above describing the PR as draft/unmerged or Windows CI pending are superseded by this section.

## Verification refresh — 2026-12-06 (supersedes earlier status statements)

- PR #1 is merged into `main`; merge commit: `a36d613f4c78df90e51132a0657ed792c313015c`.
- GitHub Actions push run on that exact merge commit: [47579321612](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/47579321612). Both `validate` and `windows` jobs completed successfully, including analysis/tests and Windows build/package/installer smoke test.
- This exact-merge-commit run supersedes earlier notes saying push validation was pending or only PR-head validation existed.
- Merge and CI do not constitute production acceptance. No live-store database, production migration, deployment, or signed release was performed.
- Remaining release gates: secure LAN transport and authorization (including WebSocket), standard AEAD migration and key lifecycle, disposable restore drills with failure/rollback testing, and operational/accounting acceptance.
- Older paragraphs describing PR #1 as open/draft/unmerged and schema v19 are historical snapshots, not current state.