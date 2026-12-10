# API error contract and local data-scope audit — 2026-12-10

**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Scope:** source inspection of the shared Shelf error middleware, JSON request parser, API client error handling, and SQLite schema. This is a contract baseline, not a complete per-endpoint DTO specification.

## 1. Current success and error envelope

### Success
- `_public` and `_authed` serialize ordinary handler return values as JSON with HTTP 200.
- A handler may return a Shelf `Response` directly (for example, file download); that response bypasses the ordinary JSON wrapper.
- No shared success envelope or response DTO version is imposed. Handlers return route-specific maps.

### Expected application errors
- Handlers throw `ApiError(status, message)`.
- Middleware serializes it as HTTP `status` with JSON body `{"error":"<Arabic message>"}`.
- The API client converts non-success responses to `ApiException(message, status: status)`; it has a boolean unauthorized convenience getter for 401.

### Unexpected server errors
- Any uncaught exception is logged server-side and returned as HTTP 500 with the generic Arabic message: `حدث خطأ في الخادم. يُرجى المحاولة مرة أخرى.`
- The raw exception is not returned to the client.

### Unknown route
- The catch-all route returns HTTP 404 with `{"error":"المسار غير موجود"}`.

### Request body parser
- Empty body becomes an empty map.
- Only a JSON object is accepted.
- Invalid JSON, arrays, scalars, and other non-object JSON produce HTTP 400 with `تعذّر فهم البيانات المرسلة`.
- The shared required-text validator trims input and rejects empty strings or values longer than 200 characters. Other validation is distributed among helpers and handlers.

## 2. Contract gaps

1. Error responses have no stable machine-readable `code`, only localized message text and HTTP status. Clients may become coupled to Arabic wording.
2. There is no common versioned request/response DTO registry or generated OpenAPI contract.
3. Success response shapes differ by handler; no schema validation at the serialization boundary was found.
4. The parser does not establish a uniform route-specific body schema, unknown-field policy, or content-type contract.
5. Status/error matrices for all 103 route registrations have not been completed.
6. Idempotency-key requirements and replay/error semantics are endpoint-specific rather than captured in one contract.

### Recommended contract evolution (not implemented)
- Add a stable `code` field while preserving the existing Arabic `error` message for backwards compatibility.
- Define request and response schemas per route, including nullability, numeric units, pagination, and enum values.
- Add an explicit API versioning/deprecation policy before changing response fields.
- Add contract tests for malformed body, unknown fields, boundary values, auth failures, not-found, conflict, validation, and unexpected exceptions.
- Do not change existing client-visible error payloads in this phase without a compatibility plan.

## 3. SQLite branch ownership and data scope

Schema inspection found:
- `users.branch_id` references `branches`.
- `tickets.branch_id` references `branches`.
- `register_sessions.branch_id` references `branches`; sales reference a register session through `session_id`.
- The inspected local schema does **not** define `branch_id` on `customers`, `products`, `sales`, `suppliers`, or `warehouses`.
- The corresponding local handlers issue shop-local queries; they do not apply a branch predicate to those tables.

### Interpretation and deployment boundary
The current local-server model is a single installed shop/branch database, so these tables currently behave as shop-local data rather than rows shared across several branches in one database. This is not evidence of a cross-branch leak in the current single-branch deployment.

However, the schema is **not ready for multiple branches sharing one SQLite database**. If that topology is introduced, products, customers, suppliers, warehouses, stock, and financial records need an explicit ownership model, migration/backfill, composite constraints/indexes, and mandatory branch-scoped query predicates. Sales branch ownership must be enforced through a validated register-session relationship, not assumed from the user session alone.

The Firebase organization feature is a separate cross-installation path and remains blocked pending the durable saga, remote authorization, and integration-test work in the distributed-consistency plan.

## 4. Acceptance status

- This document records observed shared behavior and explicit schema boundaries.
- It does not complete per-route DTO/error contracts or resource-level authorization.
- No schema, data, migration, Firebase configuration, or runtime behavior was changed for this audit.
- Phase 1 remains **NOT ACCEPTED**. Later phases remain blocked.
