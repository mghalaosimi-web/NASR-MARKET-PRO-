# ADR-0001: Keep a Modular Monolith

- **Status:** Accepted as target direction; implementation enforcement pending
- **Date:** 2026-12-08

## Context

The application is a Windows-first Flutter desktop client with an embedded Shelf service and one SQLite database. Domain route parts already group POS, inventory, accounting, purchasing/stock and services, but route handlers currently contain persistence and orchestration.

## Decision

Retain a **modular monolith**. Do not split into microservices or create a separate database per domain. Define domain modules with explicit public contracts and keep SQLite as the single transactional store for the local host.

## Consequences

- Local transactions can cover related inventory, sales, cash and accounting effects.
- Modules must not access another module's private implementation or tables directly without a documented contract.
- Cross-domain operations are coordinated by application use cases, not by UI code.
- Module boundaries are logical until imports, APIs and table writes are enforced.
- Future extraction into services is a separate decision requiring measured operational need.

## Rejected alternatives

- Microservices: adds network failure modes and distributed transactions without evidence of current scale need.
- One database per module: breaks local atomicity and complicates backup/restore.
