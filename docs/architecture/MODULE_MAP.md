# NASR MARKET PRO — Module Map

## Runtime topology

```text
Flutter UI (source/lib/src/features)
        |
        v
Riverpod providers / API client (core)
        |
        v
Shelf HTTP API + WebSocket (server)
        |
        v
Application use cases (target seam; not yet consistently separated)
        |
        +--> POS / Sales
        +--> Inventory / Warehouses / Batches
        +--> Purchasing / Suppliers
        +--> Customers / Receivables
        +--> Cash / Wallets
        +--> Accounting / Journal
        +--> Identity / Users / Sessions
        +--> Files / Backup
        |
        v
SQLite AppDb (single local database)
```

## Current physical modules (verified paths)

| Area | Current code location | Observed responsibility |
|---|---|---|
| App composition | `src/app.dart`, `src/main.dart` | Flutter startup/navigation |
| Shared core | `src/core/` | API client, session, models, formatting, realtime stream and utilities |
| UI features | `src/features/` | Screens and Riverpod providers |
| Server composition | `src/server/api_server.dart` | Shelf route composition, auth, audit, WebSocket |
| POS | `src/server/routes_pos.dart` | Products, customers, sales, returns, cash operations |
| Inventory | `src/server/routes_inventory.dart` | Warehouses, units, batches, counts, transfers, expiry |
| Purchasing / stock | `src/server/routes_stock.dart` | Suppliers, purchases, purchase returns, supplier refunds, files |
| Accounting | `src/server/routes_accounting.dart` | Chart of accounts, opening balances, journals, reversal, reconciliation, outbox read |
| Services / wallets | `src/server/routes_services.dart` | Wallet and wallet transaction endpoints |
| Persistence | `src/server/db.dart` | SQLite connection, schema and migrations |
| Realtime client | `src/core/realtime.dart` | WebSocket topic stream |
| Backup | `src/server/backup_service.dart` | Backup/restore implementation |

## Proposed domain ownership (logical ownership, not yet enforced)

| Domain | Owns data / invariants | Must not directly mutate |
|---|---|---|
| Identity | users, sessions, roles, auth state | sales, stock, journal |
| Organization | shop, branches, branch membership | operational documents |
| Catalog | products, product units, barcode uniqueness | stock balances, journal |
| Inventory | warehouses, batches, stock moves, counts, transfers, warehouse stock | sales headers, customer ledger |
| Sales/POS | sales, sale items, sale returns | raw inventory balances except via inventory contract |
| Purchasing | purchases, purchase items, purchase returns | raw supplier balances except via supplier ledger contract |
| Customer ledger | customer payments and receivables | cash balance except via cash contract |
| Supplier ledger | supplier payments/refunds and payables | cash balance except via cash contract |
| Cash & wallets | register sessions, cash moves, wallets, wallet transactions | sales documents, stock movements |
| Accounting | accounts, journal entries/lines, posting/reversal invariants | source documents owned by other domains |
| Audit | audit log and retention/access rules | domain source-of-truth records |
| Integration | outbox events and delivery state | domain-owned source records |
| Files/backup | file metadata, local assets, backup lifecycle | live domain records except through restore workflow |

Ownership must be finalized against every table and write query before extraction. The table list above is a proposed target, not a verified complete ownership inventory.

## Dependency direction

Allowed:
- UI -> API client/contracts.
- API route adapters -> application use cases.
- Use cases -> domain interfaces and transaction coordinator.
- Domain modules -> shared primitives, not other modules' private internals.
- Repositories -> database abstraction.

Forbidden:
- UI -> SQLite.
- One domain repository -> another domain's private tables.
- Core shared utilities -> feature screens.
- Database layer -> UI or HTTP types.
- Realtime notifications -> authoritative balance computation.

## Cross-domain use cases

- Sale: Sales orchestrates catalog validation, inventory issue, receivable/cash settlement and journal posting in one transaction.
- Purchase receipt: Purchasing orchestrates supplier document, inventory receipt and payable/journal effects.
- Sale return: Sales validates remaining returnable quantities; inventory restores eligible stock; cash/receivable settlement and journal reversal are coordinated.
- Supplier refund: Supplier ledger, cash and journal effects must reconcile; no direct balance-only shortcut.
- Stock count approval: Inventory computes variance and posts movements; accounting integration is explicit where valuation policy requires it.

These are target contracts; each must be checked against current implementation before being treated as complete.
