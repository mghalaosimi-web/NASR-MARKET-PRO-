# NASR MARKET PRO — 30-Module Status Matrix

**Baseline:** `main@5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Evidence type:** remote static source/schema/test-tree inspection plus GitHub Actions logs. No local runtime test was executed.  
**Status rule:** `Partial` means source structures exist but complete operational acceptance is not proven; `Not proven` means the evidence does not establish the behavior.

| # | Module | Status | Evidence inspected | Gap / acceptance condition |
|---:|---|---|---|---|
| 1 | Products | **Partial** | products schema; products_screen.dart; routes_inventory.dart; inventory_api_test.dart | SQLite-backed paths exist; CI compile currently fails; no end-to-end acceptance. |
| 2 | Categories | **Partial** | products.category; inventory screen/routes | Category is a product field; no separately evidenced category master table. |
| 3 | Units and packages | **Partial** | units, product_units, sale_items.unit_id; inventory schema tests | Unit records exist; legacy serialized units also exist; full retail workflow unproven. |
| 4 | Unit conversion | **Partial** | product_units.factor_milli and dimension CHECK | Conversion metadata exists; rounding and cross-document consistency need tests. |
| 5 | Inventory | **Partial** | stock_moves, warehouse_stock; routes_stock.dart/routes_inventory.dart | Stock APIs and ledger structures exist; aggregate reconciliation and negative-stock invariant not accepted. |
| 6 | Batches | **Partial** | product_batches; batch/stock routes and tests | Batch schema and FEFO index exist; full batch lifecycle and costing not accepted. |
| 7 | Expiry dates | **Partial** | product_batches.expiry_date; expiry index | Expiry data exists; expiry alerts/blocking and policy behavior not proven. |
| 8 | FEFO | **Not proven** | idx_product_batches_fefo; batch routes | Index supports lookup order only; actual allocation correctness lacks verified execution evidence. |
| 9 | Purchases | **Partial** | purchases, purchase_items; purchases_screen.dart; routes_inventory.dart | Purchase workflow exists in source; full receiving, reversal, settlement and reconciliation not accepted. |
| 10 | Suppliers | **Partial** | suppliers, supplier_payments, supplier_refunds | Supplier records and payment structures exist; complete supplier subledger not proven. |
| 11 | Sales | **Partial** | sales, sale_items, sale_returns; routes_pos.dart | Sales persistence and routes exist; atomicity, cancellation and reconciliation incomplete/unproven. |
| 12 | POS | **Partial** | pos_screen.dart, cart.dart, routes_pos.dart, pos_test.dart | UI/API/test sources exist; current analyzer errors block build/test validation. |
| 13 | Customer returns | **Partial** | sale_returns, sale_return_items; POS tests/routes | Return structures exist; cash/stock/COGS/journal reversal consistency requires verification. |
| 14 | Supplier returns | **Partial** | purchase_returns, purchase_return_items, supplier_refunds | Return/refund structures exist; cash settlement and complete payable reversal not accepted. |
| 15 | Customers | **Partial** | customers, customer_payments; customers_screen.dart; routes_customers.dart | Customer records and payments exist; balances and receivable reconciliation incomplete. |
| 16 | Debts / receivables | **Partial** | customer_payments; sales paid/returned totals; accounting routes | Debt-related data exists; complete receivable subledger, aging and reversal behavior unproven. |
| 17 | Cash / registers | **Partial** | register_sessions, cash_moves; cash_screen.dart | Cash movement/register structures exist; close, reconciliation and all operation coverage not accepted. |
| 18 | Expenses | **Partial** | cash_moves.type/category and accounting routes | No separate expenses table identified; expense classification/posting needs workflow and ledger proof. |
| 19 | Revenue | **Partial** | sales and journal structures; reports/accounting routes | Revenue can be represented through sales/journals; full recognition, reversals and reports not reconciled. |
| 20 | Accounting | **Partial** | accounts, journal_entries, journal_lines; routes_accounting.dart | General-ledger foundation exists; complete posting/reversal, opening balances and period close unproven. |
| 21 | Journal entries | **Partial** | journal_entries/journal_lines constraints and routes | Line-level checks exist; whole-entry balance and source coverage need tests. |
| 22 | Reports | **Partial** | reports_screen.dart; routes_reports.dart; reports_test.dart | Report UI/API/tests exist; reconciliation to ledger/subledgers not accepted. |
| 23 | Users | **Partial** | users/sessions tables; users_screen.dart; password/auth code | User/session source exists; full lifecycle and lockout/security verification incomplete. |
| 24 | Roles / permissions | **Partial** | users.role CHECK; route authorization helpers; home_shell.dart | Role enum/data exists; comprehensive endpoint permission matrix and negative tests missing. |
| 25 | Branches | **Partial** | branches table; branches_screen.dart; routes_org.dart | Branch structures exist; branch data isolation and multi-branch consistency not proven. |
| 26 | Backup / restore | **Partial** | backup_service.dart; backup_restore_test.dart | Archive and restore code/tests exist; disposable full restore with DB/file/ledger reconciliation not evidenced. |
| 27 | Offline operation | **Partial** | local SQLite, embedded server and local-first data path | Local database supports local operation; product-wide offline behavior and recovery not proven. |
| 28 | Synchronization | **Partial** | sync_outbox; firebase_sync.dart; cloud tests | Outbox/Firebase code exists; remote worker, retry, idempotent delivery and conflict resolution not accepted. |
| 29 | Commercial licensing | **Partial** | core/license.dart; license_screen.dart; license-maker/ | License issuance/validation code exists; tamper resistance, device binding, offline grace and commercial lifecycle need proof. |
| 30 | Settings | **Partial** | settings/shop_settings_screen.dart; settings table; server settings routes | Settings UI/storage exist; scope, authorization and compatibility need full regression. |

## Cross-cutting findings

- Current CI analyzer failure blocks confidence in whether the combined app compiles. Tests and Windows packaging were skipped in the latest inspected run.
- Presence of screens, route files, tables or tests is not proof of a working user journey.
- No module is labelled commercially complete in this audit.
- No production DB, customer data or migration was accessed.
- Legacy repair/phone tables and historic records must remain intact. Their removal from active UI/API must be a separate, reviewed compatibility effort.
- Before module acceptance, require positive and negative API tests, fresh and upgraded DB tests, transaction/idempotency tests, business-ledger reconciliation, and a successful Windows build/install smoke test on the exact candidate SHA.
