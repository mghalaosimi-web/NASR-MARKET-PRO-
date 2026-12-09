# NASR MARKET PRO — Dependency Map

**Baseline:** `main@5e0661dc3f3a3cde748b8944f51977a7a3aa438f`  
**Method:** remote source-tree and selected-file inspection; not a generated static dependency graph.

## Runtime dependency direction observed

```text
Flutter application
  ├── app composition / navigation
  ├── feature screens and Riverpod providers
  │     └── core models, API client, session, formatting, locale
  ├── shared widgets
  └── embedded server host
        ├── Shelf HTTP router / WebSocket
        ├── authentication / password helpers
        ├── route modules (POS, inventory, accounting, customers,
        │                  reports, retail, services, stock, shop, ...)
        ├── SQLite access and migrations (db.dart)
        ├── backup / restore
        ├── optional Firebase sync
        └── local storage / files
```

## Major source areas

| Area | Observed location | Role / dependency |
|---|---|---|
| App composition | `source/lib/src/app.dart` | Root UI and navigation composition |
| Core | `source/lib/src/core/` | App config, API client, models, session, license, locale, formatting, diagnostics, realtime |
| Feature UI | `source/lib/src/features/` | Screens/providers grouped by feature |
| Server composition | `source/lib/src/server/api_server.dart` | Shelf server and route composition |
| Persistence | `source/lib/src/server/db.dart` | SQLite schema, migrations, query helpers |
| Route handlers | `source/lib/src/server/routes_*.dart` | HTTP route implementations; several are Dart part files |
| Backup | `source/lib/src/server/backup_service.dart` and server backup code | Archive creation and restore flow |
| Cryptography | `source/lib/src/server/secret_box.dart`, `passwords.dart` | Legacy encrypted data and password handling |
| Shared UI | `source/lib/src/widgets/` | Reusable widgets/forms |
| Automated tests | `source/test/` and adjacent test roots | Unit/API/schema/visual/integration coverage |
| License utility | `license-maker/` | Separate Flutter license-maker application |

## Important coupling observations

- The server composes multiple route files through `api_server.dart`; route modules must not directly mutate another module's data without an explicit contract.
- The database implementation is centralized in `db.dart`; table ownership and query ownership are not yet documented/enforced.
- Some route source files combine unrelated domains (historical audit notes that customer endpoints and ticket endpoints share route code). Split only after endpoint-level dependency analysis.
- POS, purchases, inventory, batches, cash, and accounting are coupled by transactional business invariants. Their operations must use shared transaction boundaries rather than independent writes.
- Firebase sync is an infrastructure integration and must not become the source of truth for local transactional sales/inventory.
- Backup/restore and licensing cross application boundaries and need explicit service contracts.
- Core/shared utilities must not import feature UI or server-specific implementation details.

## Target dependency policy (to be ratified in Phase 2)

1. `app` may depend on module presentation/composition contracts.
2. Feature presentation may depend on its own application/domain contracts and shared presentation utilities.
3. Domain/business rules must not depend on Flutter widgets, Shelf, Firebase, or SQLite driver APIs.
4. Application services coordinate use cases and transaction boundaries.
5. Infrastructure implements repository, storage, network, printer, and backup contracts.
6. Cross-module writes go through explicit application contracts/events, not direct table writes.
7. No cyclic imports between modules.
8. Shared code is for genuinely cross-cutting primitives; do not move domain rules into a generic shared folder.
9. Outbox delivery is asynchronous integration; it does not replace atomic local business transactions.
10. Migration definitions remain append-only and historical versions immutable.

## Not yet measured

- Full import graph and strongly connected components.
- Every route-to-service-to-table path.
- Exact direct SQL references per feature.
- Exact public API endpoint count and authorization matrix.
- Build-time dependency graph from Dart tooling.

These require a local checkout/tooling run or a complete source extraction and parser-based analysis. They are not inferred from folder names.

## Route inventory (literal declarations)

A scan of the 12 inspected route files found 98 literal route declarations, including the WebSocket route and catch-all. Route composition in `api_server.dart` invokes dedicated registrars for retail, customers, shop, POS, inventory, accounting, stock, services, backup, reports, organization, and licensing. The backup registrar is implemented outside the 12 route files scanned and must be counted separately. This is a declaration count, not a validated endpoint/authorization matrix.


## UI and server inventory

- Feature folders: 13.
- Screen-named Dart files (`*_screen.dart`): 23.
- Server Dart files: 19.
- Backup route registrar adds four declarations. Combined inspected declaration count is 102 across 13 route/composition files (100 HTTP declarations plus WebSocket and catch-all).
- The home navigation role set still includes `Role.technician`, displayed as “Store clerk”; determine whether this is a reusable staff role or a stale repair-era role before renaming/removing it.



## Revalidation addendum — package and impact inventory (2026-12-09)

### Declared direct packages

The following are direct declarations from `source/pubspec.yaml`; versions are pubspec constraints, not proof of resolved lockfile versions or vulnerability status.

| Package | Declared constraint | Observed responsibility / impact |
|---|---|---|
| `sdk` | ^3.13.4 | Direct dependency; confirm actual import/use before removal |
| `archive` | ^4.3.0 | Direct dependency; confirm actual import/use before removal |
| `barcode_widget` | ^2.0.4 | Direct dependency; confirm actual import/use before removal |
| `crypto` | ^3.0.7 | Direct dependency; confirm actual import/use before removal |
| `cryptography` | ^2.9.0 | Direct dependency; confirm actual import/use before removal |
| `file_selector` | ^1.1.0 | Direct dependency; confirm actual import/use before removal |
| `flutter` | sdk: flutter | Direct dependency; confirm actual import/use before removal |
| `flutter_localizations` | sdk: flutter | Direct dependency; confirm actual import/use before removal |
| `flutter_riverpod` | ^3.4.3 | Direct dependency; confirm actual import/use before removal |
| `http` | ^1.6.0 | Direct dependency; confirm actual import/use before removal |
| `image` | ^4.10.1 | Direct dependency; confirm actual import/use before removal |
| `image_picker` | ^1.2.3 | Direct dependency; confirm actual import/use before removal |
| `intl` | ^0.20.3 | Direct dependency; confirm actual import/use before removal |
| `mobile_scanner` | ^7.4.2 | Direct dependency; confirm actual import/use before removal |
| `path` | ^1.9.1 | Direct dependency; confirm actual import/use before removal |
| `path_provider` | ^2.1.6 | Direct dependency; confirm actual import/use before removal |
| `pdf` | ^3.13.1 | Direct dependency; confirm actual import/use before removal |
| `printing` | ^5.15.1 | Direct dependency; confirm actual import/use before removal |
| `share_plus` | ^13.3.0 | Direct dependency; confirm actual import/use before removal |
| `shared_preferences` | ^2.5.5 | Direct dependency; confirm actual import/use before removal |
| `shelf` | ^1.4.2 | Direct dependency; confirm actual import/use before removal |
| `shelf_router` | ^1.1.4 | Direct dependency; confirm actual import/use before removal |
| `shelf_web_socket` | ^3.0.0 | Direct dependency; confirm actual import/use before removal |
| `sqlite3` | ^3.6.0 | Direct dependency; confirm actual import/use before removal |
| `url_launcher` | ^6.3.2 | Direct dependency; confirm actual import/use before removal |
| `uuid` | ^4.6.0 | Direct dependency; confirm actual import/use before removal |
| `web_socket_channel` | ^3.0.3 | Direct dependency; confirm actual import/use before removal |
| `xml` | ^7.0.1 | Direct dependency; confirm actual import/use before removal |
| `flutter_test` | sdk: flutter | Direct dependency; confirm actual import/use before removal |
| `flutter_lints` | ^6.0.0 | Direct dependency; confirm actual import/use before removal |
| `flutter_launcher_icons` | ^0.14.4 | Direct dependency; confirm actual import/use before removal |
| `integration_test` | sdk: flutter | Direct dependency; confirm actual import/use before removal |
| `file_selector_platform_interface` | ^2.7.0 | Direct dependency; confirm actual import/use before removal |
| `assets` | - assets/fonts/Cairo-Regular.ttf | Direct dependency; confirm actual import/use before removal |
| `fonts` | - family: Cairo | Direct dependency; confirm actual import/use before removal |
| `image_path` | assets/icon/app_icon.png | Direct dependency; confirm actual import/use before removal |
| `android` | true | Direct dependency; confirm actual import/use before removal |
| `adaptive_icon_background` | "#1B4FD8" | Direct dependency; confirm actual import/use before removal |
| `adaptive_icon_foreground` | assets/icon/app_icon_foreground.png | Direct dependency; confirm actual import/use before removal |
| `min_sdk_android` | 24 | Direct dependency; confirm actual import/use before removal |
| `windows` | generate: true | Direct dependency; confirm actual import/use before removal |

Flutter SDK dependencies: `flutter`, `flutter_localizations`, `flutter_test` and `integration_test`. Dev dependencies include `flutter_lints`, `flutter_launcher_icons` and `file_selector_platform_interface`. The exact resolved graph, transitive packages and advisories were not independently scanned in this remote audit; no dependency was upgraded or removed.

### Source dependency/impact graph

```mermaid
flowchart LR
  UI[Feature UI / Riverpod] --> CORE[Core models, API client, session]
  UI --> W[Shared widgets, PDF and printing]
  CORE --> HOST[Embedded server host]
  HOST --> ROUTES[Route registrars]
  ROUTES --> DB[SQLite AppDb and migrations]
  ROUTES --> AUTH[Password, session and role checks]
  ROUTES --> BACKUP[Backup/restore]
  HOST --> SYNC[Optional Firebase sync]
  DB --> SALES[Sales and POS records]
  DB --> STOCK[Stock, warehouses and batches]
  DB --> PROC[Purchases and supplier returns]
  DB --> FIN[Cash, receivables, payables and journals]
  SALES --> STOCK
  SALES --> FIN
  PROC --> STOCK
  PROC --> FIN
  STOCK --> FIN
```

### Highest-impact change points

| Change point | Directly affected areas | Required regression boundary |
|---|---|---|
| `db.dart` / migration list | All server route modules, backup/restore, every persisted feature | Legacy upgrade, fresh DB, FK/integrity, all domain API tests |
| `api_server.dart` / route registration | Every endpoint, auth, WebSocket and client API | Route reachability, auth matrix, API contract tests |
| Core models / payment method | POS, sales, purchases, customers, cash, accounting, reports, receipts | Serialization, tender, posting and print tests |
| Inventory/stock routes | Products, units, batches, warehouses, transfers, counts, returns, COGS | Quantity invariants, batch allocation, no-negative-stock, valuation |
| POS/sales routes | Inventory, cash, customers, returns, accounting, reports | Atomic sale, idempotency, cancellation/reversal, reconciliation |
| Purchase/supplier routes | Inventory, batches, supplier balance, cash and accounting | Receiving, returns, refund settlement and supplier subledger |
| Session/password/roles | All protected APIs and all screens | Negative authorization tests and session lifecycle |
| Backup/restore | Database, file attachments, configuration and startup | Restore rollback, integrity, attachment and ledger reconciliation |
| Firebase/outbox | Multi-branch and multi-device state | Retry, duplicate delivery, conflict resolution and offline recovery |

### Static evidence and limitations

- 13 feature folders, 23 screen-named Dart files and 19 server Dart files are present in the recursive tree.
- Server composition calls 12 registrars, including backup, reports, accounting, inventory, POS, stock, customers, services, shop, retail, organization and license.
- A previous static scan counted 102 literal route declarations (100 HTTP, one WebSocket and one catch-all); route authorization was not exhaustively proven.
- Full import graph, cycles, exact package usage, resolved dependency versions, transitive security advisories, endpoint-to-table lineage and SQL query plans require local tooling/parser execution. These remain unverified.
- The CI analyzer currently fails, so compile-time dependency consistency is not accepted.
