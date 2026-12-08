# NASR MARKET PRO — Module Status

**Baseline:** `main@5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Status labels:** Present = source exists; Partial = some workflows exist but acceptance is incomplete; Not proven = no adequate evidence; Blocked = known release blocker.

This is a source/documentation status inventory, not a claim that a module is commercially complete.

| Module / capability | Evidence in repository | Phase 1 assessment |
|---|---|---|
| Products/catalog/categories/barcodes | inventory feature and routes; products schema | Present; full acceptance not proven |
| Units and package conversion | product_units and units schema; prior test/documentation evidence | Implemented foundation; edge-case acceptance required |
| Inventory/stock movements | stock routes, stock_moves, warehouse_stock | Partial; reconciliation required |
| Warehouses/transfers | warehouses and inventory transfer tables/routes | Partial; full operational acceptance required |
| Batches/expiry/FEFO | product_batches and prior feature/CI evidence | Partial; batch count/valuation reconciliation remains open |
| Purchases/suppliers | purchase routes and supplier/purchase tables | Partial; full receiving, return, settlement and cancellation acceptance required |
| Customers/receivables | customer routes and payment tables | Partial; full subledger/GL reconciliation required |
| Sales/POS/returns | POS routes, sales and sale-return tables | Partial; full cancellation/reversal and mixed-tender acceptance required |
| Cash/register sessions | register_sessions and cash_moves | Partial; full close/reconciliation acceptance required |
| Wallets/services/commissions | wallets, wallet_txns, services feature | Present foundation; provider integrations must not be inferred |
| General ledger/accounting | accounts, journal_entries, journal_lines and accounting routes | Partial; complete source reversal, period close and reconciliation not proven |
| Reports | report routes and UI | Partial; reports must reconcile to ledger/subledgers |
| Employees/users/roles | users, sessions, user feature | Present; authorization matrix and negative API tests not fully audited |
| Branches | branches schema and branch feature/routes | Present foundation; multi-branch isolation/sync acceptance not proven |
| Outbox/sync | sync_outbox and optional Firebase code | Local persistence present; remote delivery/retry/conflict resolution not proven |
| Backup/restore | backup service and restore tests | Implementation/tests present; full disposable restore drill not evidenced |
| Security/cryptography | passwords, secret_box, auth and server code | Blocked pending transport/key-management acceptance |
| Licensing | license core, license screen, license-maker utility | Present; tamper/device/offline commercial acceptance not proven |
| Printing/barcodes | printing/PDF/receipt and barcode scan code | Present; hardware acceptance not proven |
| Windows packaging | Windows workflow and Inno Setup script | Workflow exists; current main validation failure prevents acceptance |
| Android | Android scaffolding and workflow | Experimental; not production accepted |
| Repair/phone legacy | Historical schema/source references remain | Must be isolated from active supermarket UI/API while retaining historical data |

## Known gaps to carry forward

- Complete sales/purchase/source-document cancellation and reversal workflows.
- Full idempotency coverage across every mutating endpoint.
- Batch-level inventory counting.
- Full supplier refund/settlement and customer/supplier subledger reconciliation.
- Opening-balance and period-close completeness.
- Wallet/bank/provider reconciliation and external API integrations.
- Remote outbox worker, retry/backoff, idempotent delivery, and conflict resolution.
- LAN transport encryption and standard AEAD/key lifecycle.
- End-to-end restore rehearsal on clean and upgraded disposable databases.
- Supermarket-only route/UI/report cleanup without loss of shared customer/product functions.
- Current-main CI/analyzer failure and clean Windows installer evidence on the current accepted source.

## Inventory coverage details

- Recursive source tree: 110 Dart files total; 26 Dart files under test roots.
- Server composition and the inspected route files: 98 literal route declarations across the 12 inspected files, including WebSocket and catch-all; backup route definitions are separate.
- Database migration source: 45 distinct table declarations; migration list through v26.
- These are static source counts only. They do not represent test case counts, live database contents, or authorization coverage.


## Additional UI/route findings

- The feature tree contains 13 folders and 23 `*_screen.dart` files.
- The server folder contains 19 Dart files.
- Including the separate backup service, 102 literal route declarations were found across 13 inspected route/composition files (100 HTTP declarations, one WebSocket, one catch-all).
- `home_shell.dart` retains `Role.technician` in the staff role set and maps it to “Store clerk”; treat this as a legacy-label candidate requiring role/data compatibility review, not as proof of a technician UI module.
