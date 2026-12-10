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


## 6. Audit-atomicity remediation in progress

The following mutations have now been moved so the audit insert participates in the same SQLite transaction as the business change:
- POS sale creation and sale return.
- Customer profile update.
- Shop/branch profile update.
- Wallet creation and wallet transaction/balance update.
- User creation and user role/active/password/session update.

Added fault-injection tests that install SQLite triggers to deliberately reject the corresponding `audit_log` insert, then verify that the related business rows, stock/journal/outbox effects, balance changes and session revocation roll back together.

CI history:
- Run `48574587490` exposed that the first sale-create edit had left the audit call outside the transaction; corrected in commit `6a9e201c0571d68606ddfe62d40c45c497ffd61b`.
- Run `48575188612` exposed an insufficient opening wallet balance in the cash-in fault-injection test; test setup was corrected to seed a 5,000-cent opening balance.
- Run `48575717392` exposed that the wallet test counted the opening-balance transaction as a new cash-in side effect; the assertion now compares against the pre-operation transaction count.
- Latest CI run `48576228560` targets commit `bab20c1eaec88296f86cdf9266b9efb7391238ae` and is pending completion at the time of this update.

Remaining audit call sites in POS product/cash operations, inventory, procurement, accounting, shop file/logo changes and organization operations still require a similar call-site review and failure-injection coverage. Therefore this remediation is partial and Phase 1 remains NOT ACCEPTED until all required mutation paths are covered or their atomicity contract is explicitly revised.


## 7. Follow-up remediation and verified fault-injection — 2026-12-10

The audit-atomicity remediation has advanced beyond the initial partial set. The following mutation paths now insert their audit row before the enclosing SQLite transaction commits:

- POS sale creation and sale return.
- Customer profile update.
- Shop/branch profile update.
- Wallet creation and wallet transaction/balance update.
- User creation and user role/active/password/session update.
- Inventory count creation and approval.
- Warehouse inventory transfer.
- Batch receipt, batch status change and batch disposal.
- Supplier payment and supplier refund.
- Purchase return and purchase creation.
- Accounting opening-balance journal and opening-balance reversal.

Fault-injection coverage now deliberately rejects selected `audit_log` inserts and checks that the associated mutation is rolled back. Verified cases include POS sale creation/return, customer and shop updates, wallet cash-in, user role/session changes, batch receipt, inventory count approval, supplier payment and purchase return. For the selected financial/inventory cases, assertions include the relevant stock, journal, outbox, document and audit rows.

CI evidence:
- Run [48576228560](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48576228560), source commit `bab20c1eaec88296f86cdf9266b9efb7391238ae`: **136 tests passed**, **13 visual tests passed**; analyzer command succeeded with 65 info-level diagnostics.
- Run [48589253259](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48589253259), source commit `61623e19c8e7e5cfc370fa33abc55847afa8faae`: **139 tests passed**, **13 visual tests passed**; supplier-payment and purchase-return rollback tests passed.
- Run [48589383512](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48589383512), source commit `803c071a8eef59c6727b0ca3d1ed01cd9f50729a`: **139 tests passed**, **13 visual tests passed**; accounting transaction changes passed the same suite.
- Latest run [48589545381](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48589545381), source commit `7c100140b6470e34bfeed5b438c1a73dbc7201cf`: **140 tests passed**, **13 visual tests passed**; analyzer succeeded with 65 info-level diagnostics. Visual preview artifact: [16424279401](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48589545381/artifacts/16424279401).

Remaining gaps:
- Inventory warehouse creation and product-unit create/update audit call sites still need atomicity review and dedicated fault-injection tests.
- Accounting account creation audit call site still needs review.
- POS product/cash/adjustment and remaining inventory/procurement mutations need a complete endpoint-by-endpoint call-site audit; the current list is not proof that every mutation is covered.
- Shop logo/file operations and organization/Firebase cross-system operations still need a separate consistency/compensation design.
- The outbox still has no dispatcher/claim/ack/retry worker. Atomic enqueue does not mean remote delivery.
- The complete API DTO/error-code/role-resource-branch contract inventory is still outstanding.

**Acceptance decision unchanged:** Phase 1 remains NOT ACCEPTED. These test results establish selected transaction rollback behavior only; they do not establish full-system audit coverage, outbox delivery, complete authorization, or phases 7–9 readiness. No production database, `main`, deployment or release was touched.


## 8. Additional inventory and chart-of-accounts audit fixes — 2026-12-10

The remaining single-row inventory/account-master mutations identified in the preceding checkpoint were also tightened:
- Warehouse creation now inserts its audit row inside the same SQLite transaction.
- Product-unit creation and non-empty product-unit updates now write audit inside their existing transaction. A no-op unit update has no business-row mutation and retains its audit-only behavior.
- Chart-of-accounts creation now wraps account insert and audit insert in one SQLite transaction while preserving the existing duplicate-code conflict response.

Added fault-injection tests that abort the audit insert and verify no warehouse, product-unit or account row remains.

Latest verification:
- Run [48590722778](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48590722778), source commit `85dba510ab93be4adb8d788fa31aeec684bbae33`: **143 functional tests passed**, **13 visual tests passed**, analyzer succeeded with 65 info-level diagnostics. Artifact: [16426593863](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48590722778/artifacts/16426593863).

Remaining known audit/consistency gaps:
- POS product creation/price change/adjustment/import, customer payment, cash movement and cash close still require endpoint-level transaction/audit review and fault-injection tests.
- Shop logo/file mutation still requires review.
- Organization/Firebase operations span two systems and need explicit remote idempotency/compensation semantics; SQLite transaction atomicity alone cannot make them distributed-atomic.
- The outbox still has no dispatcher/claim/ack/retry worker.
- Exhaustive API DTO/error-code and role/resource/branch authorization contracts remain incomplete.

**Phase 1 remains NOT ACCEPTED.** The newly passing tests close only the named inventory/account-master call sites. They do not close the remaining POS, file, organization, outbox, DTO or authorization gaps.


## 9. POS and cash mutation audit atomicity — 2026-12-10

Moved the following audit inserts into the same SQLite transaction as the corresponding business operation:
- Product creation, including any opening-stock/journal/outbox effects.
- Product price changes (when the price actually changes).
- Manual stock adjustment, including stock ledger/journal/outbox effects.
- Bulk product import.
- Customer payment collection, including cash/journal/outbox effects.
- Cash movement, including cash/journal/outbox effects.
- Cash-session close, including shortage/overage and safe-transfer postings.

Fault-injection coverage was added for product creation and stock adjustment. The latest CI run validates these changes:
- [Run 48591645880](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48591645880), source commit `ac408f4850f906fe42ad3a70b773f707c3fbb3d6`: **145 functional tests passed**, **13 visual tests passed**, analyzer succeeded with **66 info-level diagnostics**. Artifact: [16425364981](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48591645880/artifacts/16425364981).

Remaining Phase 1 gaps now concentrate on:
- POS audit calls not yet covered/moved in every path, including any remaining cash and import edge cases; complete route-by-route confirmation is still required.
- Shop logo/file writes.
- Organization/Firebase cross-system operations, requiring remote idempotency/compensation design.
- Outbox dispatcher/claim/ack/retry lifecycle (not implemented).
- Exhaustive API DTO/error-code and role/resource/branch authorization contracts.

**Phase 1 remains NOT ACCEPTED.** The new tests prove selected rollback paths, not every endpoint or cross-system consistency.


## 8. POS cash and authentication transaction continuation — 2026-12-10

Additional local SQLite mutation/audit boundaries were closed:

- POS customer payment collection: customer payment row, cash movement, journal, outbox, idempotency record and audit insert execute in the same transaction.
- POS cash movement: cash ledger movement, any corresponding journal, outbox/idempotency record and audit insert execute in the same transaction.
- POS cash-session close: overage/shortage/safe-transfer accounting, session close, outbox/idempotency record and audit insert execute in the same transaction.
- Initial shop setup: setup audit insert now occurs inside the transaction that creates the shop, branch and owner.
- Own-password change: password hash update, revocation of other sessions and audit insert now share one transaction.

Added fault-injection tests that reject the audit insert and verify customer balance/payment, cash movement/journal/outbox, cash session status, password hash and session state are not partially committed.

CI evidence:
- Run [48595886498](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48595886498), branch source commit `160d9a1d4927c73f057406568bca01ca41d03ce5`: **149 functional tests passed**, **13 visual tests passed**, analyzer completed with **66 info-level diagnostics**.
- This run includes the POS customer-payment, cash movement, cash-close and password-change audit rollback tests, plus the earlier inventory, procurement, accounting, POS sale/product and user tests.
- A subsequent test-only refinement is running at [48596123339](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48596123339); its final status is not yet included in this report.

### Explicit unresolved consistency boundaries

- `routes_shop.dart` logo upload writes `logo.png` to the filesystem and then writes the audit row. A SQLite transaction alone cannot make that file mutation atomic. This requires a staged-file/backup/restore design and fault-injection coverage; it remains open.
- `routes_org.dart` organization create/join/leave and transfer operations span Firebase documents plus local SQLite settings/stock. Firebase mutation and local DB commit are not one atomic transaction. Transfer audit calls currently sit after the local stock transaction. Moving them blindly into SQLite without an idempotent remote operation/compensation protocol could leave remote transfer documents inconsistent with local stock. This remains open pending an explicit saga/idempotency/compensation design.
- Authentication login audit is an event record rather than a persistent business mutation; it remains intentionally outside the session-creation operation. Password changes and initial setup are now transactional as noted above.
- Outbox dispatcher/claim/lease/ack/retry and delivery observability remain absent. The presence of an outbox row only proves local enqueue, not remote delivery.
- Full endpoint-by-endpoint audit review and the DTO/error-code plus role/resource/branch authorization contracts remain incomplete.

**Acceptance remains unchanged:** Phase 1 NOT ACCEPTED. This evidence covers selected local transaction boundaries only; it does not close the filesystem or distributed Firebase consistency work, the outbox delivery lifecycle, or complete API/auth contracts.
