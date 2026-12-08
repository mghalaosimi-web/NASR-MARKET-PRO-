# ADR-0003: Separate Audit, Realtime Notifications and Durable Outbox

- **Status:** Accepted as target contract; implementation verification pending
- **Date:** 2026-12-08

## Decision

Treat three mechanisms as distinct:

1. **Audit log:** immutable business/security evidence of who performed an action, on which entity, and when. It is not an integration queue.
2. **Realtime WebSocket topics:** best-effort invalidation hints for connected clients. They contain no authoritative business payload; clients re-query the API.
3. **Transactional outbox:** durable integration intent written in the same transaction as the originating state change. Delivery is asynchronous and at-least-once; consumers must be idempotent.

## Outbox lifecycle required before claiming delivery readiness

- Pending event creation with stable event ID and schema version.
- Atomic claim with lease/claim token and expiry.
- Retry count, next-attempt timestamp and bounded exponential backoff.
- Terminal/dead-letter state and operator-visible last error.
- Consumer idempotency keyed by event ID.
- Payload versioning and compatibility policy.
- Metrics/logging for queue depth, age, attempts and terminal failures.
- Tests for crash between claim and acknowledgement, duplicate delivery, retry and concurrent workers.

The current schema/helper evidence establishes enqueue capability, not this complete lifecycle. Existing outbox behavior must be audited before implementing a dispatcher.
