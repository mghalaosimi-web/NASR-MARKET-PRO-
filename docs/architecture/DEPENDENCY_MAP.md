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
