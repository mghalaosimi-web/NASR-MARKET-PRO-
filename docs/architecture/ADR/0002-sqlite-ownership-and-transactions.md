# ADR-0002: Single SQLite Store and Explicit Transaction Ownership

- **Status:** Accepted as target direction; current implementation partially conforms
- **Date:** 2026-12-08

## Context

`AppDb` owns SQLite connection setup, schema migrations and a transaction primitive. Domain route parts issue SQL directly and choose transaction boundaries.

## Decision

Keep one SQLite database per local shop host. Every business use case must declare its transaction owner and atomic write set. A transaction that changes a business document and its dependent stock, cash, journal, audit or outbox records must commit or roll back as one unit whenever those records describe the same operation.

The database layer owns connection lifecycle, pragmas, migration execution and transaction mechanics. Domain repositories own SQL for their own tables. Application use cases coordinate cross-domain writes through explicit interfaces.

## Consequences and rules

- No domain may open a second connection to the same active database for a related write workflow.
- Avoid nested transaction wrappers unless savepoint semantics are deliberately introduced and tested.
- Do not perform network I/O, file I/O or user interaction inside a SQLite write transaction.
- Audit/outbox writes that are part of a business operation must be in the same transaction.
- Reconciliation and derived-balance calculations must be reproducible from authoritative records.
- Existing migrations are immutable. Future schema changes use new versioned migrations and isolated upgrade tests.

## Risks

Long-running write transactions block competing writers. The current `BEGIN IMMEDIATE` behavior makes contention visible early; keep transaction bodies short and instrument lock/busy failures.
