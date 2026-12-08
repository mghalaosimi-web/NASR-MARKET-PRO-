# Integration Contracts — Phase 1

These contracts describe the intended boundaries. They are not an OpenAPI specification and do not claim every endpoint has been exhaustively documented.

## 1. HTTP boundary

- Route handlers are transport adapters: parse input, authenticate/authorize, call a use case, map result/error to HTTP.
- JSON request/response DTOs must be versionable and must not expose SQLite row maps directly.
- Validate identifiers, amounts, quantities, enum values, ownership scope and state transitions at the server boundary and again in domain invariants where needed.
- Mutations that may be retried by clients must accept an idempotency key and return the original outcome for the same key + request fingerprint.
- Use consistent status mapping: 400 invalid input/state, 401 unauthenticated, 403 unauthorized, 404 missing resource, 409 conflict/idempotency mismatch, 422 domain rule failure where adopted, 429 throttling, 5xx unexpected infrastructure failure. Preserve current API compatibility while introducing this contract.

## 2. Error model

Target error envelope:

```json
{
  "error": {
    "code": "inventory.insufficient_stock",
    "message": "Insufficient available stock",
    "details": {},
    "requestId": "..."
  }
}
```

Domain code must not depend on Shelf `Response` or status constants. The HTTP adapter maps typed domain errors to the envelope. Do not leak SQL, file paths, tokens, stack traces or secrets to clients; retain sanitized diagnostic detail server-side.

## 3. Transaction contract

- A use case declares its write set and owns one transaction.
- The transaction coordinator supplies the same database unit-of-work to participating repositories.
- All related document, stock, cash, journal, audit and outbox rows commit atomically.
- Never hold a write transaction across network calls or UI waits.
- Concurrency-sensitive operations (stock issue, return quantity, register close, document numbering) must be serialized or protected by database constraints and tested with concurrent requests.

## 4. Audit contract

Audit entries are append-only evidence. Include actor, action code, entity type/id, timestamp, request/correlation ID and safe details. Do not put passwords, access tokens, secret patterns, full payment credentials or unnecessary customer PII in details. Audit writes for a committed operation are atomic with that operation.

## 5. Realtime contract

WebSocket events are invalidation hints only: `{ "type": "changed", "topic": "sales" }`. They are best-effort, may be missed during disconnect, and must never be used as the sole source for financial or stock state. Reconnect triggers refresh; clients re-fetch through authenticated HTTP APIs.

## 6. Outbox contract

Outbox event envelope should include `eventId`, `eventType`, `schemaVersion`, `occurredAt`, `aggregateType`, `aggregateId`, `correlationId` and payload. Write it in the originating transaction. Delivery is at-least-once; consumers deduplicate by event ID. Never equate WebSocket broadcast with outbox delivery.

## 7. Module API contract

Each domain exposes use cases and DTOs, not arbitrary SQL helpers. Cross-domain calls are explicit interfaces owned by the providing domain. Avoid circular imports by moving shared primitives to a dependency-light kernel only when they are genuinely cross-cutting.
