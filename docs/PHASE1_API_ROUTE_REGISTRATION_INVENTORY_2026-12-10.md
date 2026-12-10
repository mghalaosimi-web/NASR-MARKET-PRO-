# API route registration inventory — 2026-12-10

**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Purpose:** source-derived endpoint and route-wrapper inventory to seed the Phase 1 DTO/error/authorization audit. This is not an OpenAPI contract, does not prove resource-level authorization, and does not replace handler-level request/response inspection.

## Scope and method
- Enumerated literal `r.get/post/put/patch/delete/all` registrations in `api_server.dart`, `backup_service.dart`, and all `routes_*.dart` files under `source/lib/src/server/`.
- Captured the route wrapper visible at registration: public, authenticated with explicit `only` role set, authenticated without an explicit `only` set, or custom/unwrapped.
- Dynamic route parameters are shown exactly as registered.
- Route aliases such as `_cashStaff` and `_customerStaff` are intentionally preserved as aliases; their definitions and effective role sets must be verified in the next pass.

## Registered routes

| Method | Path | Registration guard | Source |
|---|---|---|---|
| GET | `/api/info` | PUBLIC | `api_server.dart:191` |
| POST | `/api/setup` | PUBLIC | `api_server.dart:192` |
| POST | `/api/auth/login` | PUBLIC | `api_server.dart:193` |
| POST | `/api/auth/logout` | AUTHENTICATED; role scope not explicit here | `api_server.dart:194` |
| GET | `/api/auth/me` | AUTHENTICATED; role scope not explicit here | `api_server.dart:198` |
| POST | `/api/auth/password` | AUTHENTICATED; role scope not explicit here | `api_server.dart:199` |
| GET | `/api/users` | {'owner'} | `api_server.dart:201` |
| POST | `/api/users` | {'owner'} | `api_server.dart:202` |
| PATCH | `/api/users/<id>` | {'owner'} | `api_server.dart:203` |
| GET | `/api/audit` | {'owner'} | `api_server.dart:205` |
| GET | `/api/ws` | CUSTOM/UNWRAPPED | `api_server.dart:219` |
| ALL | `/<ignored|.*>` | CUSTOM/UNWRAPPED | `api_server.dart:220` |
| GET | `/api/backups` | {'owner'} | `backup_service.dart:10` |
| POST | `/api/backups` | owner (multiline wrapper) | `backup_service.dart:11` |
| PATCH | `/api/backups/settings` | {'owner'} | `backup_service.dart:16` |
| POST | `/api/backups/restore` | {'owner'} | `backup_service.dart:17` |
| GET | `/api/accounting/accounts` | {'owner'} | `routes_accounting.dart:60` |
| POST | `/api/accounting/accounts` | {'owner'} | `routes_accounting.dart:61` |
| POST | `/api/accounting/opening-balances` | {'owner'} | `routes_accounting.dart:62` |
| GET | `/api/accounting/journal` | {'owner'} | `routes_accounting.dart:63` |
| GET | `/api/accounting/journal/<id>` | {'owner'} | `routes_accounting.dart:64` |
| POST | `/api/accounting/journal/<id>/reverse` | {'owner'} | `routes_accounting.dart:65` |
| GET | `/api/accounting/trial-balance` | {'owner'} | `routes_accounting.dart:66` |
| GET | `/api/accounting/reconciliation` | {'owner'} | `routes_accounting.dart:67` |
| GET | `/api/sync/outbox` | {'owner'} | `routes_accounting.dart:68` |
| GET | `/api/customers` | _customerStaff | `routes_customers.dart:8` |
| GET | `/api/customers/lookup` | _customerStaff | `routes_customers.dart:9` |
| GET | `/api/customers/<id>` | _customerStaff | `routes_customers.dart:10` |
| PATCH | `/api/customers/<id>` | _customerStaff | `routes_customers.dart:11` |
| GET | `/api/warehouses` | _cashStaff (owner, reception) | `routes_inventory.dart:7` |
| GET | `/api/warehouses/<id>/stock` | _cashStaff (owner, reception) | `routes_inventory.dart:8` |
| GET | `/api/inventory/transfers` | {'owner'} | `routes_inventory.dart:9` |
| POST | `/api/inventory/transfers` | {'owner', 'reception'} | `routes_inventory.dart:10` |
| GET | `/api/inventory/reconciliation` | {'owner'} | `routes_inventory.dart:11` |
| GET | `/api/inventory/counts` | {'owner'} | `routes_inventory.dart:12` |
| GET | `/api/inventory/counts/<id>` | {'owner'} | `routes_inventory.dart:13` |
| POST | `/api/inventory/counts` | {'owner'} | `routes_inventory.dart:14` |
| POST | `/api/inventory/counts/<id>/items` | {'owner'} | `routes_inventory.dart:15` |
| POST | `/api/inventory/counts/<id>/approve` | {'owner'} | `routes_inventory.dart:16` |
| POST | `/api/warehouses` | {'owner'} | `routes_inventory.dart:17` |
| GET | `/api/products/<id>/units` | _cashStaff (owner, reception) | `routes_inventory.dart:18` |
| POST | `/api/products/<id>/units` | {'owner'} | `routes_inventory.dart:19` |
| PATCH | `/api/products/<id>/units/<unitId>` | {'owner'} | `routes_inventory.dart:20` |
| GET | `/api/products/<id>/batches` | _cashStaff (owner, reception) | `routes_inventory.dart:21` |
| POST | `/api/products/<id>/batches` | {'owner', 'reception'} | `routes_inventory.dart:22` |
| POST | `/api/products/<id>/batches/<batchId>/status` | {'owner'} | `routes_inventory.dart:23` |
| POST | `/api/products/<id>/batches/<batchId>/dispose` | {'owner'} | `routes_inventory.dart:24` |
| GET | `/api/inventory/expiry` | {'owner', 'reception'} | `routes_inventory.dart:25` |
| GET | `/api/license` | AUTHENTICATED; role scope not explicit here | `routes_license.dart:6` |
| GET | `/api/org` | _cashStaff | `routes_org.dart:6` |
| POST | `/api/org/create` | {'owner'} | `routes_org.dart:7` |
| POST | `/api/org/invite` | {'owner'} | `routes_org.dart:8` |
| POST | `/api/org/join` | {'owner'} | `routes_org.dart:9` |
| POST | `/api/org/leave` | {'owner'} | `routes_org.dart:10` |
| GET | `/api/org/summary` | {'owner'} | `routes_org.dart:11` |
| GET | `/api/org/stock` | _cashStaff | `routes_org.dart:12` |
| GET | `/api/org/transfers` | _cashStaff | `routes_org.dart:13` |
| POST | `/api/org/transfers` | _cashStaff | `routes_org.dart:14` |
| POST | `/api/org/transfers/<id>/receive` | _cashStaff | `routes_org.dart:15` |
| GET | `/api/products` | _cashStaff (owner, reception) | `routes_pos.dart:32` |
| GET | `/api/products/lookup` | _cashStaff (owner, reception) | `routes_pos.dart:33` |
| GET | `/api/products/categories` | _cashStaff (owner, reception) | `routes_pos.dart:34` |
| POST | `/api/products` | _cashStaff | `routes_pos.dart:35` |
| POST | `/api/products/barcode` | _cashStaff | `routes_pos.dart:36` |
| POST | `/api/products/import` | {'owner'} | `routes_pos.dart:37` |
| PATCH | `/api/products/<id>` | _cashStaff | `routes_pos.dart:38` |
| POST | `/api/products/<id>/adjust` | {'owner', 'reception'} | `routes_pos.dart:39` |
| GET | `/api/products/<id>/moves` | _cashStaff | `routes_pos.dart:40` |
| POST | `/api/customers` | _cashStaff | `routes_pos.dart:42` |
| GET | `/api/customers/<id>/ledger` | _cashStaff | `routes_pos.dart:43` |
| POST | `/api/customers/<id>/payments` | _cashStaff | `routes_pos.dart:44` |
| POST | `/api/sales` | _cashStaff | `routes_pos.dart:46` |
| GET | `/api/sales` | _cashStaff | `routes_pos.dart:47` |
| GET | `/api/sales/<id>` | _cashStaff | `routes_pos.dart:48` |
| POST | `/api/sales/<id>/return` | _cashStaff | `routes_pos.dart:49` |
| GET | `/api/cash/current` | _cashStaff | `routes_pos.dart:51` |
| POST | `/api/cash/moves` | _cashStaff | `routes_pos.dart:52` |
| POST | `/api/cash/close` | _cashStaff | `routes_pos.dart:53` |
| GET | `/api/cash/sessions` | {'owner'} | `routes_pos.dart:54` |
| GET | `/api/reports/summary` | {'owner'} | `routes_reports.dart:6` |
| GET | `/api/staff` | _cashStaff (owner, reception) | `routes_retail.dart:6` |
| GET | `/api/dashboard` | _cashStaff (owner, reception) | `routes_retail.dart:7` |
| GET | `/api/wallets` | _cashStaff | `routes_services.dart:16` |
| POST | `/api/wallets` | {'owner'} | `routes_services.dart:17` |
| PATCH | `/api/wallets/<id>` | {'owner'} | `routes_services.dart:18` |
| GET | `/api/wallets/<id>/txns` | _cashStaff | `routes_services.dart:19` |
| POST | `/api/wallets/<id>/txns` | _cashStaff | `routes_services.dart:20` |
| GET | `/api/shop` | AUTHENTICATED; role scope not explicit here | `routes_shop.dart:7` |
| PATCH | `/api/shop` | {'owner'} | `routes_shop.dart:8` |
| PUT | `/api/shop/logo` | {'owner'} | `routes_shop.dart:9` |
| DELETE | `/api/shop/logo` | owner (multiline wrapper) | `routes_shop.dart:10` |
| GET | `/api/suppliers` | _cashStaff | `routes_stock.dart:6` |
| POST | `/api/suppliers` | _cashStaff | `routes_stock.dart:7` |
| GET | `/api/suppliers/<id>` | _cashStaff | `routes_stock.dart:8` |
| PATCH | `/api/suppliers/<id>` | _cashStaff | `routes_stock.dart:9` |
| POST | `/api/suppliers/<id>/payments` | _cashStaff | `routes_stock.dart:10` |
| POST | `/api/suppliers/<id>/refunds` | {'owner'} | `routes_stock.dart:11` |
| GET | `/api/purchases` | _cashStaff | `routes_stock.dart:13` |
| POST | `/api/purchases` | _cashStaff | `routes_stock.dart:14` |
| GET | `/api/purchases/<id>` | _cashStaff | `routes_stock.dart:15` |
| POST | `/api/purchases/<id>/return` | {'owner'} | `routes_stock.dart:16` |
| POST | `/api/files` | _cashStaff | `routes_stock.dart:18` |
| GET | `/api/files/<id>` | _cashStaff | `routes_stock.dart:19` |

## Findings and limitations
1. `_authed(...)` authenticates a session and optionally checks a role set. It does not, by itself, prove ownership of a target record, tenant isolation, branch scope, warehouse scope, or object-level authorization.
2. Routes registered without an explicit `only` set rely on handler-level checks or intentionally allow all authenticated roles. Each must be reviewed and justified individually.
3. `/api/ws` uses a custom handler and must be checked separately for session enforcement and event data scope.
4. `/api/shop/logo` DELETE is registered through an authenticated owner wrapper but its handler currently deletes the file without inserting an audit event.
5. Organization routes are dormant under the checked-in blank Firebase project configuration and lack current live integration-test evidence; see the distributed-consistency plan.
6. This inventory records route paths and wrapper guards only. Request DTOs, response DTOs, stable error codes, idempotency requirements, write sets, audit behavior, and per-resource authorization remain **NOT COMPLETE**.

## Required next pass
For every route, record: request schema and validation bounds; response schema; status/error code matrix; role × resource × branch/warehouse authorization; SQLite tables read/written; transaction boundary; audit event; outbox/idempotency effects; concurrency behavior; fault-injection test. Add negative tests for cross-user, cross-branch, cross-warehouse, wrong-owner, duplicate request, stale version, and unauthorized state transition.

**Gate:** Phase 1 remains **NOT ACCEPTED**. This inventory is documentation evidence only; no application source or database was changed.


## Authorization remediation checkpoint — 2026-12-10

The initial inventory identified nine read endpoints that used authentication without a role allowlist. The following registrations now explicitly require `_cashStaff = {'owner', 'reception'}`:
- Product catalog, barcode lookup, and category reads.
- Warehouse list and warehouse stock reads.
- Product unit and batch reads.
- Retail staff list and sales dashboard.

A regression test was added to verify:
- owner/reception can still use the retail reads required by the POS and dashboard;
- technician receives HTTP 403 on all nine protected read paths;
- warehouse stock lookup returns 404 for an authorized cashier when the resource does not exist, proving the role guard does not mask normal resource behavior for permitted roles.

This closes the role-gate gap for these routes only. It does not prove resource-level branch/warehouse isolation or complete authorization coverage for every handler.


## Multiline route-wrapper normalization

The initial route table extracted the guard from the route-registration line only. Two handlers place the `only` clause on a later line:
- `POST /api/backups` is owner-only.
- `DELETE /api/shop/logo` is owner-only.

The table now records their effective registration guards. The remaining routes with authentication but no explicit role allowlist are the three self-service auth routes (`logout`, `me`, `password`) and the shop/license read routes. These remain authenticated, not public; their business need for access by all roles should be confirmed against the product role policy.
