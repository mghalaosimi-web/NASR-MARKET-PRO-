# Phase 1 — Architecture, module and write-boundary audit

**Date:** 2026-12-10  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Reviewed source base:** `e8f012774a87313b6928a5dcd8f45a51a03a3ca8`  
**Method:** recursive Git tree plus direct source reads; static inventory, not runtime proof.

## Executive decision

The repository inventory and domain/module boundary map have been expanded. This report does **not** claim Phase 1 accepted: exhaustive SQL write-site ownership, all request/response DTO contracts, transaction/error-path maps and dependency-cycle CI execution remain to be verified. A new automated architecture test has been added to check Dart import cycles and prohibit direct SQLite imports from UI/widget libraries; its CI result is pending.

## 1. Repository structure

At the reviewed tree:
- 313 Git tree entries.
- 82 Dart files under `source/lib/`.
- 18 Dart test files under `source/test/`.
- Application layers: Flutter client, Riverpod state/providers, core models/configuration, Shelf HTTP/WebSocket server, SQLite persistence/migrations, optional Firebase integration.
- Server composition is a modular Dart library using `part` files. `api_server.dart` owns router composition, authentication middleware, initial setup/login/session handling, user administration, audit reads and shared error mapping.

Feature folders present: auth, branches, customers, home, inventory, pos, purchases, receipts, reports, services, settings, setup and users. Wallet services are not phone-repair functionality and remain in scope.

## 2. Module and write ownership map

This is the current source-level ownership boundary. It is a map of where writes are implemented, not a claim that use-case/repository boundaries are fully enforced.

| Module / source | Primary responsibilities and write set |
|---|---|
| `server/db.dart` | Sole schema/migration registry; 27 sequential migration scripts. DDL and historical backfills. |
| `server/api_server.dart` | Setup, users, authentication sessions, password change, logout, login throttling and audit orchestration. |
| `server/routes_pos.dart` | Product/catalog CRUD and adjustments, sales, sale returns, customer create/payment/ledger, cash moves and register close. |
| `server/routes_inventory.dart` | Warehouses, product units, product batches, transfers, inventory counts, batch-count lines, expiry/status/disposal and stock reconciliation. |
| `server/routes_stock.dart` | Suppliers, purchases, purchase returns, supplier payments/refunds, file upload/read. |
| `server/routes_accounting.dart` | Chart of accounts, opening balances, journal reads/reversal, trial balance, reconciliation and outbox read. |
| `server/routes_services.dart` | Wallet master and wallet transaction operations. |
| `server/routes_customers.dart` | Customer lookup/read/update. |
| `server/routes_shop.dart` | Shop profile and logo. |
| `server/backup_service.dart` | Backup listing/creation/settings and restore staging/application. |
| `server/routes_org.dart` + `firebase_sync.dart` | Optional organization/branch coordination and remote sync; disabled unless configured. |
| `server/routes_reports.dart` + `routes_retail.dart` | Reporting, staff list and dashboard read models. |
| `server/routes_license.dart` | Open-edition status endpoint. |
| `features/**`, `widgets/**` | Presentation and API-client/provider orchestration; no direct SQLite driver import found in the sampled feature tree. |

The route files are Dart `part` libraries of `api_server.dart`, so they share private server helpers and the `db` connection. This is a modular file split, not independent module isolation. Several handlers still combine HTTP parsing, domain rules, SQL and transaction orchestration. Extracting use cases/repositories is a later gradual refactor, not represented as complete here.

## 3. HTTP route register

The following literal route declarations were read from the router and route-registration files. This is a path/method registry; request DTO schemas, response schemas, role matrices and error envelopes are not exhaustive.

| Module | Declared endpoints |
|---|---|
| Core/auth | `GET /api/info`, `POST /api/setup`, `POST /api/auth/login`, `POST /api/auth/logout`, `GET /api/auth/me`, `POST /api/auth/password`, `GET /api/users`, `POST /api/users`, `PATCH /api/users/<id>`, `GET /api/audit`, `GET /api/ws` |
| Retail | `GET /api/staff`, `GET /api/dashboard` |
| Customers | `GET /api/customers`, `GET /api/customers/lookup`, `GET /api/customers/<id>`, `PATCH /api/customers/<id>` |
| Shop | `GET /api/shop`, `PATCH /api/shop`, `PUT /api/shop/logo`, `DELETE /api/shop/logo` |
| POS/catalog/cash | `GET /api/products`, `GET /api/products/lookup`, `GET /api/products/categories`, `POST /api/products`, `POST /api/products/barcode`, `POST /api/products/import`, `PATCH /api/products/<id>`, `POST /api/products/<id>/adjust`, `GET /api/products/<id>/moves`, `POST /api/customers`, `GET /api/customers/<id>/ledger`, `POST /api/customers/<id>/payments`, `POST /api/sales`, `GET /api/sales`, `GET /api/sales/<id>`, `POST /api/sales/<id>/return`, `GET /api/cash/current`, `POST /api/cash/moves`, `POST /api/cash/close`, `GET /api/cash/sessions` |
| Inventory | `GET /api/warehouses`, `GET /api/warehouses/<id>/stock`, `GET /api/inventory/transfers`, `POST /api/inventory/transfers`, `GET /api/inventory/reconciliation`, `GET /api/inventory/counts`, `GET /api/inventory/counts/<id>`, `POST /api/inventory/counts`, `POST /api/inventory/counts/<id>/items`, `POST /api/inventory/counts/<id>/approve`, `POST /api/warehouses`, `GET /api/products/<id>/units`, `POST /api/products/<id>/units`, `PATCH /api/products/<id>/units/<unitId>`, `GET /api/products/<id>/batches`, `POST /api/products/<id>/batches`, `POST /api/products/<id>/batches/<batchId>/status`, `POST /api/products/<id>/batches/<batchId>/dispose`, `GET /api/inventory/expiry` |
| Procurement | `GET /api/suppliers`, `POST /api/suppliers`, `GET /api/suppliers/<id>`, `PATCH /api/suppliers/<id>`, `POST /api/suppliers/<id>/payments`, `POST /api/suppliers/<id>/refunds`, `GET /api/purchases`, `POST /api/purchases`, `GET /api/purchases/<id>`, `POST /api/purchases/<id>/return`, `POST /api/files`, `GET /api/files/<id>` |
| Accounting | `GET /api/accounting/accounts`, `POST /api/accounting/accounts`, `POST /api/accounting/opening-balances`, `GET /api/accounting/journal`, `GET /api/accounting/journal/<id>`, `POST /api/accounting/journal/<id>/reverse`, `GET /api/accounting/trial-balance`, `GET /api/accounting/reconciliation`, `GET /api/sync/outbox` |
| Wallets | `GET /api/wallets`, `POST /api/wallets`, `PATCH /api/wallets/<id>`, `GET /api/wallets/<id>/txns`, `POST /api/wallets/<id>/txns` |
| Backup | `GET /api/backups`, `POST /api/backups`, `PATCH /api/backups/settings`, `POST /api/backups/restore` |
| Reports | `GET /api/reports/summary` |
| Organization | `GET /api/org`, `POST /api/org/create`, `POST /api/org/invite`, `POST /api/org/join`, `POST /api/org/leave`, `GET /api/org/summary`, `GET /api/org/stock`, `GET /api/org/transfers`, `POST /api/org/transfers`, `POST /api/org/transfers/<id>/receive` |
| License | `GET /api/license` |

## 4. Authentication and integration boundary observed

- Public handlers: `/api/info`, `/api/setup`, `/api/auth/login`; setup additionally rejects non-loopback connections.
- Authenticated handlers use the bearer token, hash the presented token with SHA-256, resolve the session/user, reject inactive accounts, and periodically update session last-seen.
- Explicit owner-only routes observed at core composition include user list/create/update and audit read. Other domain routes have their own guards; a complete route-by-route authorization matrix remains pending and belongs to the dedicated Phase 7 gate.
- HTTP errors are mapped centrally: `ApiError` status/message to JSON; unexpected errors are logged server-side and return a generic 500 response.
- Realtime WebSocket is present. Outbox read is present; end-to-end delivery/retry/conflict acceptance is not proven.
- Optional Firebase sync is guarded by the server's `cloudSync` constructor flag; default is false.

## 5. Persistence inventory

A static scan of the current `db.dart` source identified:
- 27 ordered migration entries, latest v27.
- 46 `CREATE TABLE` declarations / 46 distinct table names.
- 40 `ALTER TABLE` operations across 9 distinct tables.
- 63 index declarations and 7 trigger declarations.
- Schema remains centralized in `db.dart`; migration scripts are embedded as Dart multiline strings.

This is source-derived DDL inventory, not a live production schema dump. It does not establish production table counts, historical row counts, or migration success against customer databases.

## 6. Architecture tests added

Added `source/test/architecture_test.dart`:
1. Builds the local Dart library import graph and rejects cycles.
2. Rejects direct `sqlite3` or `server/db.dart` imports from feature/widget libraries.

The test is intended as an enforceable architecture guard. Its result must be read from CI for the exact commit; adding the test is not itself a pass. It does not yet enforce single-table write ownership, route DTO completeness or transaction boundaries.

## 7. Remaining Phase 1 acceptance items

- Confirm the architecture test passes on the exact branch HEAD.
- Produce a complete per-table write-site inventory with source line references, including dynamic SQL and helper-mediated writes; distinguish schema DDL from runtime DML.
- Produce a route-by-route contract including auth role, request DTO, response DTO, transaction write set, idempotency and error behavior.
- Map all multi-table transaction paths and failure/rollback boundaries.
- Verify outbox enqueue, dispatch, retry, deduplication and conflict handling end-to-end.
- Review dependency direction beyond import-cycle absence; no broad layer-isolation claim is made.

**Phase 1 decision: NOT ACCEPTED yet.** The repository, module, endpoint and schema inventories are now recorded, and an automated cycle/boundary test is added. The remaining items above are explicit acceptance gates, not presumed complete work.

## Safety and change boundaries

No production database, production credentials, deployment, merge or release was used for this audit. No historical migration was edited and no legacy table/record was deleted. The work remains on the requested development branch.
