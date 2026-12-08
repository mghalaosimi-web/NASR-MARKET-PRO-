# Phase 1 — Architecture Baseline and Acceptance

**Repository:** mghalaosimi-web/NASR-MARKET-PRO-  
**Baseline:** `main` at `5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Branch:** `docs/phase-1-architecture-20261208`  
**Scope:** architecture documentation only. No runtime code, database, or migration changes.

## 1. Evidence and scope

The baseline was re-read from GitHub before creating this branch. The repository default branch is `main`; the main branch endpoint reported the baseline SHA above and `protected=false`. Repository metadata grants the connected identity push/admin permissions. The branch was created from `main` at that baseline.

Files inspected directly:
- `ARCHITECTURE.md`, `CONTRIBUTING.md`, `DEVELOPMENT.md`
- `source/lib/src/server/db.dart`
- `source/lib/src/server/api_server.dart`
- `source/lib/src/server/routes_accounting.dart`
- `source/lib/src/server/routes_inventory.dart`
- `source/lib/src/server/routes_pos.dart`
- `source/lib/src/server/routes_stock.dart`
- `source/lib/src/server/routes_services.dart`
- `source/lib/src/core/realtime.dart`
- `source/test/server_test.dart`, `source/test/db_migration_test.dart`, `source/test/backup_restore_test.dart`
- `source/pubspec.yaml`

This is a source-level review, not a complete runtime audit. It does not prove all code paths, authorization paths, data invariants, or production behavior.

## 2. Verified architecture facts

1. Flutter application code is under `source/lib`; server-side local API, persistence and route implementation are under `source/lib/src/server`; UI features are under `source/lib/src/features`; shared app models and helpers are under `source/lib/src/core`.
2. The local service uses Shelf/Shelf Router, SQLite via `sqlite3`, and WebSocket support. `api_server.dart` owns route registration and common auth/audit/socket helpers; domain routes are split into part files.
3. `AppDb` exposes raw SQLite access, prepared-statement caching, a synchronous `transaction` wrapper using `BEGIN IMMEDIATE` / COMMIT / ROLLBACK, settings helpers and integrity/maintenance methods.
4. Schema evolution is an in-code ordered `_migrations` list in `db.dart`, applied using `PRAGMA user_version`. No external migration runner was identified in the inspected source.
5. Core persisted domains include shop/branches/users/sessions/settings/audit, customers/tickets/payments/messages, products/stock/sales/returns/cash, suppliers/purchases, units/files/wallets, warehouses/batches/transfers/counts, accounts/journals, idempotency and sync outbox. The exact schema remains owned by `db.dart` in the current implementation.
6. Route files contain both HTTP endpoint registration and substantial business orchestration / SQL. Transactions, audit writes, outbox writes and realtime broadcasts are invoked from route handlers.
7. `routes_accounting.dart` registers accounting endpoints and sync-outbox read; it also implements `_recordOutbox`. Other route parts call that helper.
8. `api_server.dart` registers authentication, users, audit and WebSocket endpoints and owns `_audit` and `_broadcast`.
9. Realtime is topic-based: the server broadcasts changed topics; `core/realtime.dart` subscribes over WebSocket and converts messages to Riverpod stream events. The client emits a wildcard refresh event after reconnect.
10. `sync_outbox` is a durable local table with event type, entity ID, JSON payload, status/attempts/timestamps and a uniqueness constraint on (event_type, entity_id). In the reviewed code, event creation is present; this review did not establish a complete dispatcher, retry policy, delivery guarantee, or consumer lifecycle.
11. Tests exist for server behavior, migration behavior and backup/restore, including selected legacy migration and restore scenarios. Their presence does not establish that they currently pass.

## 3. Architecture findings

### F-01 — Modular organization exists, but domain boundaries are not enforced

Route files are grouped by business area, but the route layer directly coordinates SQL, transaction boundaries, audit, outbox and broadcasts. Shared database and server helpers are accessible across route parts. This is a logical grouping, not yet a demonstrated dependency-enforced modular architecture.

### F-02 — Database is a shared persistence boundary

All reviewed route modules use the same `AppDb` and schema/migration owner. This is appropriate for a local-first modular monolith, but table ownership and write ownership are not formally enforced. SQL in multiple route modules means cross-domain writes and coupling are possible.

### F-03 — Transaction handling is centralized only at a primitive level

`AppDb.transaction` provides transaction mechanics. Business transaction composition is distributed across route handlers. Audit and outbox operations are sometimes called within transaction closures, but this source review did not exhaustively verify every mutation path. The project needs an explicit rule that domain state, journal effects, audit evidence and outbox intent are committed atomically when they represent one business operation.

### F-04 — Error contract is not yet a domain contract

The API exposes HTTP responses and common server helpers, but the inspected layout does not demonstrate a stable, typed domain error taxonomy independent of Shelf/HTTP. Route-level validation and exception mapping need consolidation and contract tests.

### F-05 — Audit and realtime are separate concerns

Audit records are persisted in `audit_log`; realtime topics are transient WebSocket notifications. A broadcast is not a durable event record. Consumers must treat realtime as an invalidation hint and re-fetch authoritative state.

### F-06 — Outbox is present but end-to-end processing is unverified

A durable table and enqueue helper exist. Do not describe the system as having reliable event delivery until claiming, dispatch, retries, backoff, poison-message handling, idempotent consumption and operational observability are implemented and tested.

### F-07 — Potential dependency cycles require static verification

The route files are composed through Dart `part` declarations in the server library. This reduces file-level independence and makes private symbols shared. No full import/part graph or analyzer cycle check was run. A domain dependency graph must be generated before claiming there are no cycles.

## 4. Acceptance status

| Requirement | Status | Evidence / limitation |
|---|---|---|
| Re-read main and SHA | Done | GitHub branch + commit endpoints |
| Create isolated branch | Done | Branch created from baseline SHA |
| Inspect core architecture and route files | Partial | Listed files inspected; not every feature/provider/model |
| Map current module boundaries | Done at logical level | See module map |
| Table ownership | Partial | Current physical owner identified; domain ownership is proposed, not enforced |
| API / integration contracts | Partial | Route surface sampled; no complete OpenAPI/schema extraction |
| Transaction behavior | Partial | Primitive and selected call sites inspected; not exhaustive |
| Error handling contract | Not verified | Requires full route/error-path audit |
| Audit behavior | Partial | Shared helper and sampled call sites inspected |
| Event/realtime behavior | Partial | WebSocket topic flow inspected; no durability guarantee |
| Outbox end-to-end | Not verified | Enqueue/read surface seen; dispatcher lifecycle not established |
| Circular dependencies | Not verified | No automated graph/analyzer run |
| ADRs and architecture documentation | Done | Files in this branch |
| Runtime tests | Not run | No repository checkout / Flutter SDK execution in this environment |

**Decision: NOT ACCEPTED as a completed engineering phase.** The documentation baseline is delivered, but the source-level review and validation gaps above prevent a full phase-1 acceptance. The work is safe to review as a draft architecture package; it is not a green light for broad refactoring or production changes.

## 5. Explicit non-actions

- No merge to `main`.
- No production database access or mutation.
- No migration creation or modification.
- No code moves, mass file changes, or runtime code changes.
- No test pass claim; tests were not executed in a Flutter environment.
