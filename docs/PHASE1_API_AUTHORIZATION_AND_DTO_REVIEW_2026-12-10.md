# API authorization and DTO review — 2026-12-10

**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Reviewed ref:** `283ce58c11dc413795e1389ea9288507eca52c9a`  
**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Result:** partial source audit; Phase 1 remains NOT ACCEPTED.

## HEAD and CI evidence

- The named branch resolves to `283ce58c11dc413795e1389ea9288507eca52c9a` (commit: `docs(auth): normalize multiline route guards in API inventory`).
- The branch exists and was the only matching branch returned by the branch search.
- Pull request #7 is closed and marked merged, but its head SHA is `f8605fb120aeb1073f5a83c6e6e382a920e2c07d`, not the current branch HEAD; its merge metadata must not be treated as validation of this later HEAD.
- Commit-scoped Actions queries for both `push` and `pull_request` events returned no workflow runs for the reviewed HEAD. This is **no CI evidence**, not a pass.
- No Flutter/Dart execution environment is exposed by the available repository connector in this run. No test, analyzer, formatter, build, or emulator command was run.

## Files actually inspected

The API registration and middleware source:
- `source/lib/src/server/api_server.dart`

Route-part source fetched at the reviewed ref:
- `routes_accounting.dart`
- `routes_customers.dart`
- `routes_inventory.dart`
- `routes_pos.dart`
- `routes_retail.dart`
- `routes_services.dart`
- `routes_shop.dart`
- `routes_stock.dart`
- `routes_org.dart`
- `routes_reports.dart`

Existing evidence/test files read:
- `docs/PHASE1_API_ROUTE_REGISTRATION_INVENTORY_2026-12-10.md`
- `docs/PHASE1_API_ERROR_AND_LOCAL_DATA_SCOPE_AUDIT_2026-12-10.md`
- `source/test/server_test.dart`

This is not a claim that every handler body in each fetched route part has received a complete line-by-line authorization review. The route inventory contains 103 registrations, but registration guards alone do not prove object-level ownership.

## Existing role-gate remediation confirmed in source and tests

The earlier nine read-route restrictions are present in the route inventory and regression test:
- product list, lookup, categories;
- warehouse list and warehouse stock;
- product units and batches;
- staff list and dashboard.

The test exercises owner/reception allow and technician deny for those reads. It does not exercise cross-user ownership, foreign branch, foreign warehouse, or invalid lifecycle transitions.

## Confirmed distributed transfer consistency gap

The inspected `_orgSendTransfer` flow in `routes_org.dart` performs these operations in this order:
1. reads and validates local product quantities;
2. writes the remote Firestore transfer document with status `sent`;
3. only afterwards starts a local SQLite transaction to decrement stock;
4. writes the local audit event after that transaction.

This is a concrete split-commit window: if the local decrement/transaction fails after the remote document is written, the remote transfer can remain visible as sent while the source branch has not completed its corresponding stock movement. The reverse failure window also exists around later acknowledgement and local receive effects. The code currently does not demonstrate an atomic cross-system commit, a durable local operation journal, idempotent replay, or compensating/reconciliation protocol.

**No patch was applied to this flow.** A safe fix requires a designed durable saga state machine, stable operation/idempotency key, retry/compensation rules, and isolated Firebase emulator tests. Blindly reordering the remote write and SQLite transaction would merely reverse the inconsistency window. No live Firebase operation was performed.

## Authorization and tenancy conclusions

- `_authed` authenticates a session and optionally checks a role allowlist; it does not automatically establish target-record ownership, branch membership, or warehouse scope.
- The current SQLite schema and handler model documented in the prior audit is a single-installed-branch local database. The reviewed evidence does not justify adding `branch_id` to shop-local customers/products/suppliers/warehouses without a multi-branch shared-database migration and ownership design. No schema change was made.
- The existing route inventory is wrapper-level evidence. Handler-level checks for every customer, sale, purchase, supplier, stock movement, batch, cash session, wallet, backup, license, and organization object are not yet proven exhaustively.
- Cross-user/wrong-owner and foreign-branch/warehouse negative tests are absent from the inspected `server_test.dart` coverage. No test was added because the exact per-resource authorization policy and fixture relationships need to be derived from each handler/schema before writing assertions that could encode an incorrect policy.
- Invalid state-transition coverage across returns, purchases, inventory counts, cash/register sessions, and organization transfers remains incomplete.

## DTO, response and HTTP contract status

The shared middleware currently establishes the following common behavior:
- ordinary JSON handler success: HTTP 200 with the handler's route-specific map;
- direct Shelf `Response` handlers: response bypasses the normal JSON wrapper;
- `ApiError`: its supplied HTTP status and `{"error":"..."}`;
- unexpected exception: HTTP 500 with a generic Arabic error message;
- unknown route: HTTP 404;
- malformed JSON or a non-object JSON body: HTTP 400;
- authentication missing/expired: HTTP 401; explicit role denial: HTTP 403.

The repository does **not** currently provide a complete per-route request DTO/response DTO registry, stable machine-readable error-code catalogue, or a verified status matrix for all 103 registrations. The existing route inventory records paths and wrapper guards, not full body fields, nullability, units, response shapes, pagination, idempotency, or transition semantics. This run did not invent those contracts.

## Unreviewed / still required

A full handler-level pass remains for:
- `routes_accounting.dart`: object ownership and allowed ledger/cash transitions;
- `routes_customers.dart`: customer-specific access, sale/payment/refund ownership;
- `routes_inventory.dart`: product/batch/warehouse ownership, count snapshots and stale-state transitions;
- `routes_pos.dart`: register-session ownership, sale/return ownership and cashier constraints;
- `routes_retail.dart`: product/unit/batch/staff read scope and mutations;
- `routes_services.dart`: wallet transaction ownership and reversal states;
- `routes_shop.dart`: shop settings/logo write and file/database consistency;
- `routes_stock.dart`: supplier/purchase/warehouse object ownership and return/refund transitions;
- `routes_org.dart`: remote membership, invite, transfer ownership and saga/replay semantics;
- `routes_reports.dart`: aggregate scope and exposure policy;
- `routes_license.dart` and backup handlers: privileged action and file/data ownership;
- WebSocket `/api/ws`: authentication, event authorization, and event payload scope.

For each route, the remaining matrix must capture method/path, request fields and constraints, response shape, success/error statuses, role policy, target-object owner predicate, branch/warehouse predicate, tables and write set, transaction boundary, audit/outbox/idempotency effects, and concurrency/state-transition rules.

## Changes and verification in this run

- No application source, tests, schema, migration, Firebase configuration, or runtime data were changed.
- No tests or CI were run; commit-scoped CI queries returned no runs for this HEAD.
- This report records a verified partial review and explicitly preserves the unresolved items. Phase 1 remains **NOT ACCEPTED**; later phase gates remain unchanged.
