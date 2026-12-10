# Phase 1 — Transaction, audit and outbox lifecycle audit

**Date:** 2026-12-10  
**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Method:** direct source reads and static call-site inspection; not a dynamic fault-injection proof.

## 1. Transaction boundary inventory

| Domain | Current transaction boundary | Observed behavior / remaining risk |
|---|---|---|
| Setup/auth/users | `api_server.dart`: initial shop/branch/owner creation; own-password + session revocation; user update + role/active/password/session revocation | Related identity rows are grouped. User create and session creation are single statements but audit is a later statement. Audit atomicity is not guaranteed. |
| POS/catalog | `routes_pos.dart`: product create/update, stock adjustment, import batch, customer payment, sale create, sale return, cash move and cash close paths | Sale transaction includes sale rows, stock/lot movements, cash postings, journal, idempotency and outbox enqueue. Reconciliation tests cover key sale/return/cash flows. |
| Inventory | `routes_inventory.dart`: count creation/items/approval, warehouse transfer, product-unit create/update, batch receipt/status/disposal | Count/transfer/batch operations group stock and journal changes. Stale snapshot, rollback, idempotency and concurrency tests exist. Audit/broadcast generally happen after commit. |
| Procurement | `routes_stock.dart`: supplier payment, supplier refund, purchase return and purchase receipt | Purchase and supplier return paths include stock, supplier payable/cash and journal/idempotency changes. Supplier master edits are single-row operations. Audit follows commit. |
| Accounting | `routes_accounting.dart`: opening balance and journal reversal | Idempotency and journal posting are inside transaction. Journal reversal requires owner. Audit timing requires review. |
| Wallets | `routes_services.dart`: wallet creation and wallet transaction/balance update | Wallet transaction and balance update are grouped. Audit is written after the transaction, so it can fail independently. |
| Shop settings | `routes_shop.dart`: shop and local-branch profile updates | Multi-row shop/branch updates are grouped; audit is after commit. |
| Customer master | `routes_customers.dart`: customer update | One SQL update; audit is a separate later insert. |
| Organization transfers | `routes_org.dart`: local stock effects are grouped in SQLite transactions | Firebase document operations and local SQLite work are separate systems. They cannot commit atomically together; retries/compensation and remote idempotency require separate acceptance. |

The source contains explicit `db.transaction(...)` calls across the main multi-row financial/inventory flows. This inventory is not proof that every mutation endpoint is transactional; single-statement operations rely on SQLite statement atomicity, and all call sites still need a complete endpoint-to-write-set map.

## 2. Audit-log atomicity finding

The architecture contract in `docs/architecture/INTEGRATION_CONTRACTS.md` says audit writes for a committed operation are atomic with that operation. The current route pattern often commits business data first and calls `_audit(...)` after the transaction:
- `api_server.dart`: setup, password and user updates.
- `routes_pos.dart`: product, sale, return, cash and adjustment paths.
- `routes_inventory.dart`: count, transfer and batch mutations.
- `routes_stock.dart`: supplier/payment/purchase paths.
- `routes_services.dart`: wallet create/transaction.
- `routes_shop.dart`: profile/logo changes.
- `routes_customers.dart`: customer update.

If the audit insert fails after the business transaction commits, the business operation may succeed without its audit row. This is a documented contract mismatch and Phase 1 remains open until the call-site audit is complete and the intended atomicity policy is either enforced or explicitly revised. No broad refactor is made here because moving audit calls changes transaction scopes across commercial operations and requires targeted fault-injection tests.

## 3. Outbox lifecycle finding

Observed implementation:
- `routes_accounting.dart` defines `_recordOutbox`, which inserts a `pending` row into `sync_outbox` with an event type, entity ID, payload, attempt count and timestamps. The unique conflict behavior is `DO NOTHING` for duplicate `(event_type, entity_id)`.
- The owner-only `GET /api/sync/outbox` route lists rows and exposes status, attempts, last error and timestamps.
- Sales, batch receipt, inventory transfer/count and related financial mutations call `_recordOutbox` within their local SQLite transactions.
- No dispatcher/claim/ack/retry endpoint or background worker reading and updating `sync_outbox` was found in the inspected source.
- `firebase_sync.dart` provides generic Firestore document operations. `routes_org.dart::_pushOrgData` periodically pushes current-day/previous-day summaries and a current stock snapshot directly; it does not consume `sync_outbox` events or mark them delivered.
- Therefore local outbox enqueue is implemented, but remote delivery, retry/backoff, deduplication at the consumer, dead-letter handling and conflict resolution are **not implemented/proven**. Do not call the outbox end-to-end or delivered.

## 4. Error and DTO contract observations

- Central middleware maps `ApiError(status, message)` to a JSON `error` string and maps unexpected exceptions to a generic 500 while logging server-side.
- The response does not currently include the target contract's stable machine-readable error code or request/correlation ID.
- Route handlers parse JSON maps directly and often return hand-authored maps. The checked-in integration contract document itself says it is not an exhaustive OpenAPI/DTO schema.
- The route authentication wrapper test passes, but role/branch/resource scope is not inferred from authentication alone.

## 5. Acceptance consequences

- The import graph, UI persistence boundary, route authentication wrapper and literal SQL write-site scan now have automated/source evidence.
- Transactional boundaries are mapped at the domain level; exhaustive route-level write-set/rollback evidence is still pending.
- Audit atomicity is a known mismatch with the written contract.
- Outbox dispatch lifecycle is absent from the inspected implementation.
- Request/response DTO and error-code contracts are not exhaustive.

**Phase 1 remains NOT ACCEPTED.** The next safe step is to resolve or formally re-scope the audit atomicity and outbox contract, complete route-by-route DTO/write-set documentation, and add fault-injection tests before claiming the architecture gate is closed. No production data, merge or deployment was used for this audit.
