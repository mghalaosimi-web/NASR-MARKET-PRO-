# NASR MARKET PRO — Architecture Audit

**Audit date:** 2026-12-08  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Audited ref:** `main`  
**Audited commit:** `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Audit branch:** `audit/phase-1-verified-baseline-2026-12-08`

## Scope and evidence boundary

This is a remote GitHub source/repository audit. Repository metadata, refs, pull requests, recursive tree, selected source files, documentation, workflow definition, and workflow run/job metadata were inspected through the connected GitHub integration.

No local clone or workstation filesystem was available. Consequently, local `git status`, uncommitted changes, installed Flutter/Dart versions, local secrets, runtime behavior, and local SQLite files were not inspected. No Flutter command, analyzer, test, build, installer, migration, database mutation, deployment, or release was run by this audit. CI results below are GitHub-reported results, not tests run in this session.

## Repository baseline

- Public, non-archived repository.
- Default branch: `main`.
- Audited main HEAD: `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`.
- Repository size reported by GitHub: 1,802 KB.
- Recursive tree: 307 entries; includes Flutter application under `source/`, Windows and Android platform scaffolding, tests, CI workflows, documentation, and a separate `license-maker/` Flutter utility.
- GitHub integration reports Admin, Maintain, Push, Pull, and Triage permissions.
- Ten branches were returned in the branch listing. All returned `protected: false`.
- Twelve PRs are recorded in repository history; the latest list shows PRs #1–#12 closed and merged. This does not mean all source work is complete or tested.

## Main commit and merge history

The audited main commit is the supplied baseline SHA. Its commit message is a merge of `security/lan-crypto-release-gates`. On 2026-12-08, PRs #6, #9, #5, #11, and #12 were merged into the main line, alongside earlier PRs #7 and #8. These merge operations were recorded as completed by GitHub. The current audit must therefore be based on the current main tree, not the earlier open-PR snapshot documented in older audit files.

Notable PRs:
- #1: inventory, units, batches, and accounting foundation.
- #2: backup restore rollback proof test.
- #3: LAN TLS / AEAD release-gate documentation.
- #4: legacy SecretBox compatibility tests.
- #5: legacy secret-storage limitation documentation.
- #6: visual preview artifact workflow plus a dashboard UI change.
- #7: supermarket demo catalog and branch-name cleanup.
- #8: remove repair and phone modules (the PR title alone is not evidence that all legacy code was removed).
- #9–#12: user-directed branch consolidation/merges.

No branch was deleted during this audit. No production or user data was touched.

## Application structure observed

- Flutter/Dart application root: `source/`.
- Entry point: `source/lib/main.dart`.
- Composition/navigation: `source/lib/src/app.dart`.
- Shared/core code: `source/lib/src/core/`.
- Feature UI: `source/lib/src/features/`.
- Embedded Shelf server and route implementations: `source/lib/src/server/`.
- Shared widgets: `source/lib/src/widgets/`.
- SQLite schema and versioned migrations: `source/lib/src/server/db.dart`.
- Tests: `source/test/`, plus integration, cloud, stress, driver, and visual test folders.
- Windows desktop runner and Inno Setup installer scripts are present.
- Android scaffolding is present but is not established as a supported production target.

The source still uses a legacy-oriented package identifier `abdulmalik_erp` in `source/pubspec.yaml`, despite the product name being NASR MARKET PRO. This is a naming/branding debt, not a reason to perform a risky bulk rename during Phase 1.

## Architecture assessment

The deployed shape is a Windows-first Flutter desktop application with Riverpod state management, an embedded Shelf HTTP/WebSocket service, and SQLite as the primary local store. Firebase source/configuration exists as an optional integration boundary; current documentation describes cloud sync as disabled by default.

This is a modular application by feature folders and route files, but the source is not yet demonstrated to be the target fully separated modular monolith. In particular, `api_server.dart` imports and composes multiple route parts, while `db.dart` is a large centralized schema/migration owner. The current structure has not yet established independently enforced module ownership, dependency rules, or transaction contracts.

## Important source findings

1. `source/lib/src/server/db.dart` contains legacy tables and later supermarket tables in one migration sequence. The current source includes schema objects for tickets, ticket events, ticket parts, payments, products, sales, purchases, wallets, warehouses, product units, batches, stock, accounts, journals, transfers, inventory counts, sale returns, supplier refunds, and idempotency requests.
2. The schema remains backward-compatibility sensitive. Legacy tables and migrations must not be deleted or rewritten as part of UI/API cleanup.
3. `source/lib/src/server/api_server.dart` composes route modules. The audit did not establish a complete endpoint inventory or prove every route's authorization policy; this is a Phase 1 follow-up.
4. `source/lib/src/server/secret_box.dart` remains a security-sensitive area. Existing security documentation characterizes the legacy custom construction as requiring standard AEAD/key-lifecycle work; do not describe documentation or compatibility tests as implementing that migration.
5. The embedded LAN service has previously been documented as plaintext HTTP. Treat LAN transport protection as a release blocker until source and tests prove otherwise.
6. Backup creation/restoration has received implementation and regression-test work, but an end-to-end restore rehearsal against disposable clean and upgraded databases has not been evidenced by the inspected repository metadata.
7. The repository has a Windows release workflow. Current main's latest observed Windows workflow run failed at the analyzer step; tests were skipped after that failure. The Windows job was skipped because validation did not pass. The exact analyzer diagnostics were not available in the returned job summary, so the cause is unresolved.
8. The branch listing reports all branches unprotected. Main branch protection is a governance gap; this audit did not change repository settings.

## CI evidence observed

Workflow run `48133879705` on main commit `83901ee814fcdedfe61461910072d5a0a8e4a14c`:
- `validate`: failed.
- `Analyze source`: failed.
- `Run all tests`: skipped.
- `Capture visual previews`: skipped.
- `windows`: skipped.
- The later audited main HEAD is `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`; its status endpoint returned pending with no status contexts at the time of inspection.

This is not a successful current-main acceptance run. The precise analyzer failure message remains to be retrieved.

## Phase 1 conclusions

- The actual repository and supplied baseline commit were found and matched.
- A remote tree and core application/configuration files were inspected.
- The current product is a Flutter + SQLite + embedded Shelf service application, not the stack inferred in some earlier project summaries.
- Existing code contains substantial inventory/accounting foundations, but the source and historical documentation show incomplete commercial acceptance areas.
- The current main CI signal is not green.
- The local working tree and runtime remain unverified.

## Risks

- P0: current-main analyzer/CI failure and absence of passing tests on the latest main SHA.
- P0: LAN transport and cryptographic key protection are not accepted for commercial deployment.
- P0: no verified end-to-end restore rehearsal.
- P1: complete accounting reversal/cancellation and subledger reconciliation are not accepted.
- P1: batch-level stock counting and complete costing/valuation reconciliation are not accepted.
- P1: remote outbox delivery, retry, conflict resolution, and multi-device acceptance are not demonstrated.
- P1: full supermarket-only source/API/report cleanup is not established by title-level PR metadata.
- P2: no main branch protection; no signed production installer/release evidence.

## Next actions

1. Retrieve exact analyzer diagnostics and repair only on an isolated branch.
2. Complete source inventory: route registrations, API endpoints, feature folders, DB tables/columns/indexes/foreign keys, migrations, tests, and internal imports.
3. Reconcile current code with the historical audit and PR descriptions, especially repair/phone remnants.
4. Establish module boundaries and data ownership before refactoring.
5. Keep all database changes additive and preserve legacy history.


## CI failure diagnosis — retrieved job log

The decoded log for failed validate job `147717029380` in run `48133879705` confirms multiple analyzer errors, not merely a generic workflow failure. Examples include:

- `routes_pos.dart`: unresolved `PaymentMethod`, `_cents`, and `_money`.
- `routes_reports.dart`: unresolved `_validDate` and `_localDayStartUtc`.
- `routes_services.dart`: unresolved `_localDayStartUtc`, `_cents`, `_money`, and `PaymentMethod`.
- `routes_stock.dart`: unresolved `_cents`, `_money`, and `PaymentMethod`; also a `double` to `int` assignment error at line 488.
- Cloud tests reference missing server members `syncNow` and `cloudError`.
- Visual tests reference removed ticket model/provider files and symbols, including `ticket_models.dart`, `TicketDetail`, `StaffMember`, `staffProvider`, and `licenseProvider`.

This is direct evidence of stale route/test dependencies after the legacy feature removal/merge sequence. It is a compile/analyzer blocker. The full log contains further diagnostics; the list above is representative, not exhaustive. Tests did not run because the analyzer step failed.

The CI run was against commit `83901ee814fcdedfe61461910072d5a0a8e4a14c`, immediately before the final main commit `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`. Since the final commit is a merge that retains the same application tree, these diagnostics are a high-confidence blocker for the audited main source, but an exact-head CI run is still required to formally confirm the result on `5e0661d`.

## Route and schema inventory expansion

A direct source scan of the 12 route composition/handler files found 98 literal Shelf route declarations in those files (including the WebSocket route and catch-all handler). This is a syntactic inventory, not a guarantee that every route is reachable or authorized correctly. The declarations cover application info/setup/auth/users/audit, products/categories/barcodes, customers, sales/returns, cash, purchases/suppliers/refunds, stock/warehouses/batches/counts/transfers, accounting/journals/reconciliation, wallets, branches/organization, reports, licensing, and shop settings. Backup routes are composed separately and require their own route inventory.

The schema source scan found 45 distinct `CREATE TABLE` declarations. It includes both current commercial tables and retained historical repair/ticket tables. This count is based on migration SQL declarations and is not a count of tables in any live database.

The recursive tree contains 110 Dart files, of which 26 are under test roots (including unit, cloud, integration, stress, driver, and visual test folders). These are repository file counts, not test case counts.


## UI and backup route inventory

- Feature directory tree contains 13 feature folders and 23 files named `*_screen.dart`.
- Server folder contains 19 Dart files.
- The separately composed backup service contributes four more route declarations (`GET/POST /api/backups`, `PATCH /api/backups/settings`, `POST /api/backups/restore`). Combined with the earlier 98 declarations, 102 literal declarations were found across the 13 inspected route/composition files; subtracting the WebSocket and catch-all gives 100 HTTP route declarations. This is a static source count, not a tested endpoint count.
- `home_shell.dart` still declares a `Role.technician` member in the shared staff role set and maps it to “Store clerk”. This may be a legacy role label, but it is not proof that a repair workflow remains active. The remaining source and data references require a targeted cleanup inventory.



## Revalidation addendum — 2026-12-09

### Evidence boundary

The source tree and selected implementation files were read from GitHub at `main@5e0661dc3f3a3cde748b8944f51977a7a3aa438f`. This is not a local build. Runtime and local working-tree state remain unknown.

### Observed architecture diagram

```mermaid
flowchart TD
  A[Flutter entry: main.dart] --> B[App composition: app.dart]
  B --> C[Feature screens and Riverpod providers]
  C --> D[Core models, session, config and API client]
  D --> E[Embedded server host]
  E --> F[Shelf HTTP and WebSocket router]
  F --> G[Route registrars: POS, inventory, stock, accounting, customers, reports, shop, retail, services, organization and license]
  G --> H[AppDb: SQLite connection and migrations]
  H --> I[(Local SQLite database)]
  E --> J[Backup and restore service]
  E --> K[Optional Firebase sync integration]
  C --> L[Shared widgets and printing/receipt services]
```

The diagram shows source-level composition only. It does not claim that every route or integration is currently executable; CI evidence below contradicts that assumption.

### Revalidated source facts

- `source/pubspec.yaml` declares Flutter/Dart SDK constraint `^3.13.4`, Riverpod `^3.4.3`, Shelf `^1.4.2`, shelf_router `^1.1.4`, sqlite3 `^3.6.0`, cryptography `^2.9.0`, crypto `^3.0.7`, Firebase-independent HTTP/WebSocket utilities, PDF/printing and scanner packages.
- The package name remains `abdulmalik_erp`; branding/package identity is inconsistent with NASR MARKET PRO. This is compatibility debt, not an instruction to rename the package in this audit.
- `api_server.dart` composes route registrars; `db.dart` owns the migration list and database primitives. This centralization is a coupling point.
- `AppDb.open` configures WAL, `foreign_keys=ON`, `busy_timeout=5000`, and `synchronous=NORMAL`. Each connection must independently enable foreign keys; this source line is not proof for any external/legacy connection.
- `transaction()` uses `BEGIN IMMEDIATE`, `COMMIT` and `ROLLBACK`; callers must keep related inventory, cash, receivable/payable and journal writes within the same business transaction.

### CI failure is a source-level architecture blocker

Run [48133879705](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48133879705) failed in `Analyze source`. The log shows missing phone/ticket source imports and missing `PaymentMethod`, `Customer`, `apiOf`, photo-upload and ticket receipt symbols across POS, products, branches, purchases, receipts and integration tests. Test and preview steps were skipped. These are unresolved integration boundaries after module cleanup, not merely style warnings.

### Priority risks

- **Critical release blocker:** main's current validation pipeline fails before tests; Windows build is skipped.
- **High:** HTTP service on all IPv4 interfaces without TLS evidenced in the inspected startup path; bearer authentication over plaintext LAN is insufficient for confidential transport.
- **High:** custom SecretBox construction needs a standard AEAD/key-management migration decision and cryptographic review.
- **High:** transaction coupling across sales, stock, batches, returns, cash, supplier/customer balances and journals requires invariant tests.
- **High:** restore needs an isolated end-to-end drill with integrity and business-balance reconciliation.
- **Medium:** central database and route composition increase change blast radius; module ownership and contracts are not enforced by the current folder structure.
- **Medium:** package identity and branding assets still contain legacy Abdulmalik identifiers.

### Architecture conclusion

The actual implementation is a Flutter + Riverpod desktop client, embedded Shelf service, SQLite local persistence, and optional Firebase integration. It is not yet proven to be a cleanly layered modular monolith with enforced domain boundaries. Do not begin a broad refactor during Phase 1.
