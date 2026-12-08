# Development Rules — NASR MARKET PRO

1. Preserve the modular-monolith architecture and the single SQLite transactional store.
2. No UI widget or Riverpod provider may issue SQL or own accounting/inventory business rules.
3. Shelf route handlers perform transport work only; move business decisions incrementally behind use-case interfaces.
4. A domain owns its tables and invariants. Cross-domain writes require an explicit application use case and documented transaction write set.
5. Do not expose raw SQLite maps as public API DTOs.
6. Use parameterized SQL. Never interpolate user-provided values into SQL identifiers or values.
7. Use integer minor currency units and explicit quantity precision; do not introduce floating-point money.
8. Every document number and state transition must be protected against concurrent requests.
9. Every retryable mutation must have idempotency semantics; reject same key with a different normalized request fingerprint.
10. Related source document, stock, cash, journal, audit and outbox writes must be atomic.
11. Journal entries are immutable after posting. Corrections use linked reversal entries; never delete posted history.
12. Audit is append-only and must not contain credentials or excessive PII.
13. Realtime is cache invalidation only; re-fetch authoritative state over the API.
14. Outbox delivery must be idempotent and observable; do not claim delivery from enqueue success.
15. Domain errors are typed and transport-independent; HTTP adapters map them to stable error codes.
16. No network/file/UI wait inside a database write transaction.
17. New schema changes require a new migration and fresh + upgrade + preservation tests. Never edit an applied migration or use destructive schema sync.
18. Tests use temporary databases and deterministic clocks/IDs where practical. Never point tests at production data.
19. For each change, document business invariant, transaction boundary, authorization, audit impact, idempotency, migration and rollback.
20. Run `flutter analyze` and `flutter test --reporter expanded` from `source/`; report actual output and platform limitations.
21. Keep Windows x64 as the supported release target until platform acceptance explicitly changes.
22. Avoid unrelated refactors, dependency upgrades and mass file moves.
