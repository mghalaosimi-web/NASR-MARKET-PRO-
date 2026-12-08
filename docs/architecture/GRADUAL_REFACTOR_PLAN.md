# Gradual Refactoring Plan

This plan intentionally avoids a rewrite. Each slice must be independently testable and reviewed before the next.

## Stage 1 — Inventory and freeze contracts
- Enumerate every table, read/write SQL site and route endpoint.
- Record module owner, authoritative balance/source document, transaction boundary, audit action and outbox event.
- Generate dependency/import/part graph and identify cycles.
- Add architecture tests that prevent UI-to-database access and forbidden domain imports.
- Exit: reviewed ownership matrix and dependency graph; no unclassified writes.

## Stage 2 — Establish shared application primitives
- Introduce typed domain errors, request/correlation context, clock/ID abstractions and transaction coordinator.
- Keep existing HTTP response behavior through adapters.
- Add unit tests before changing route implementations.
- Exit: error and transaction contract tests pass; no endpoint behavior changes.

## Stage 3 — Extract low-risk read paths
- Extract query repositories for read-only lists/lookups, starting with reports/catalog.
- Keep SQL unchanged and compare old/new result shapes using tests.
- Exit: parity tests pass and UI contracts remain stable.

## Stage 4 — Extract one vertical write slice
- Start with a bounded operation (e.g. wallet transaction) only after mapping its cash/journal/audit effects.
- Move orchestration to one application use case and domain-owned repository methods.
- Add rollback, duplicate request, authorization and concurrent execution tests.
- Exit: atomicity and compatibility tests pass.

## Stage 5 — Extract financial/inventory workflows
- Migrate sale, purchase receipt, sale return, supplier refund, count approval one workflow at a time.
- Explicitly reconcile source documents, stock, cash/receivables/payables and journal entries.
- Never rewrite historical data without an approved, tested forward migration or documented compensating entries.
- Exit: invariants, trial balance, stock reconciliation and idempotency tests pass.

## Stage 6 — Harden integration delivery
- Audit current outbox consumers before adding dispatcher behavior.
- Implement claim/lease/retry/dead-letter/idempotent acknowledgement only with integration tests.
- Keep WebSocket invalidation independent from durable delivery.
- Exit: crash/retry/duplicate/concurrency scenarios pass.

## Stage 7 — Enforce boundaries
- Add package/lint/architecture checks for dependency direction and table ownership.
- Split files only after behavior extraction, avoiding mass moves.
- Exit: dependency graph has no forbidden cycles; ownership violations fail CI.

## Stop conditions

Stop a slice if existing behavior cannot be characterized, historical data semantics are unclear, transaction rollback is not proven, tests require production credentials/data, or a change would alter financial history without explicit approval.
