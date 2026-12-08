# NASR MARKET PRO — Database Schema Inventory

**Baseline:** `main@5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Database engine:** SQLite  
**Schema source:** `source/lib/src/server/db.dart`

## Migration model

- Schema creation and upgrades are implemented in the centralized `db.dart` migration list.
- The migration list is append-only by project policy.
- The inspected source contains migration entries through v26 (27 list entries including the initial schema).
- Existing migration definitions are historical compatibility code. Never edit an old migration to represent a new schema.
- No migration was executed against a production database during this audit.
- Current schema version should be confirmed by opening a disposable copy and reading SQLite `user_version`; source list length alone is not proof of every deployed database's version.

## Tables directly observed in migration source

The following table names were found in the migration SQL. This is an initial source inventory, not yet a complete column/index/foreign-key catalog.

| Domain | Tables observed |
|---|---|
| Organization / access | `shop`, `branches`, `users`, `sessions`, `settings`, `audit_log` |
| Customers / legacy service | `customers`, `tickets`, `ticket_events`, `payments`, `messages`, `ticket_parts` |
| Catalog / stock | `products`, `stock_moves`, `units`, `warehouses`, `product_units`, `product_batches`, `warehouse_stock` |
| POS / cash | `register_sessions`, `sales`, `sale_items`, `cash_moves`, `customer_payments` |
| Procurement | `suppliers`, `purchases`, `purchase_items`, `supplier_payments`, `purchase_returns`, `purchase_return_items`, `supplier_refunds` |
| Wallets / services | `wallets`, `wallet_txns` |
| Files | `files` |
| Accounting | `accounts`, `journal_entries`, `journal_lines` |
| Integration / inventory control | `sync_outbox`, `inventory_transfers`, `inventory_transfer_items`, `inventory_counts`, `inventory_count_items` |
| Sales returns / idempotency | `sale_returns`, `sale_return_items`, `idempotency_requests` |

## Ownership is not yet enforced

The following is a provisional domain grouping only; final table ownership must be approved and recorded in Phase 2.

- Organization/access: shop, branches, users, sessions, settings, audit_log.
- Customers: customers, customer_payments.
- Catalog: products, units, product_units.
- Inventory: stock_moves, warehouses, product_batches, warehouse_stock, inventory_transfers, inventory_transfer_items, inventory_counts, inventory_count_items.
- Sales/POS: register_sessions, sales, sale_items, sale_returns, sale_return_items.
- Procurement/suppliers: suppliers, purchases, purchase_items, supplier_payments, purchase_returns, purchase_return_items, supplier_refunds.
- Cash: cash_moves.
- Wallet/service operations: wallets, wallet_txns.
- Accounting: accounts, journal_entries, journal_lines.
- Integration: sync_outbox, idempotency_requests.
- Legacy historical domain: tickets, ticket_events, payments, messages, ticket_parts. These must be preserved pending an explicit archival/data-retention decision.
- File metadata: files.

Some entities span domains (for example customer balances, cash movements, and journals). A domain owner must expose a contract rather than permit direct cross-module writes.

## Data integrity and financial sources of truth

Not yet fully proven from the selected source excerpts:
- Complete foreign-key inventory and whether enforcement is enabled on every connection.
- Unique constraints for all business identifiers and idempotency scopes.
- Exact source-of-truth rules for stock quantities, batch quantities, warehouse quantities, and valuation.
- Exact account/subledger reconciliation for all transaction types.
- Index coverage and query plans.
- Historical upgrade compatibility for every supported legacy schema.

These are required Phase 1 follow-up items. No assumptions should be treated as validated constraints.

## Mandatory safety constraints

- Never delete legacy tables or rows as part of UI/API removal.
- Never rewrite old migration SQL.
- New changes must use additive migrations with rollback/recovery design.
- Validate migrations on disposable copies of representative legacy databases.
- Never run migration or repair scripts against production without explicit owner approval.
- Backup restoration must be verified by data and financial reconciliation, not merely by successful archive extraction.

## Table inventory count

A source scan of the migration SQL found 45 distinct table declarations across the migration sequence. This includes legacy service/repair tables as well as current retail, inventory, procurement, cash, wallet, accounting, branch, and integration tables. The count is not evidence that a deployed database contains all 45 tables or that every foreign key/index is valid.
