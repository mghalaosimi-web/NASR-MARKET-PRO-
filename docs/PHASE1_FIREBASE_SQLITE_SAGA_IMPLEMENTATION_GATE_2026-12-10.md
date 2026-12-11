# Firebase/SQLite saga implementation gate — 2026-12-10

**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Scope:** organization membership and inter-branch transfer consistency.

## Execution result

**No saga implementation was committed in this checkpoint.** The repository connector permits source inspection and Git writes, but this execution has no disposable checkout, Dart/Flutter runtime, local SQLite harness, Firebase Emulator process, or configured isolated Firebase project. Writing unexecuted state-machine code or a migration into this cross-resource path would create an unverified financial/inventory mutation boundary. The safe action is to keep cloud organization operations disabled and record the exact implementation gate rather than claim completion.

## Fresh source review

- `routes_org.dart` still implements create/join/leave and send/receive directly across Firebase and local SQLite. It has no durable local operation journal or idempotency key in these handlers.
- Create/join write remote documents before local `org_id` and audit updates; leave deletes the remote membership before clearing local state; send writes remote `sent` before local stock deduction; receive writes remote `received` before local stock posting.
- The Firebase configuration constants in `firebase_config.dart` are empty, so cloud integration is intentionally disabled in the checked-in configuration.
- `cloud_sync_disabled_test.dart` verifies only that local setup does not create cloud credentials. It is not a saga, adapter-failure, or remote integration test.
- The existing distributed-consistency plan records that the inspected Firebase adapter exposes get/set/delete/list document operations, without transaction, conditional update, precondition/ETag, or compare-and-set support. Therefore get-then-set must not be treated as CAS.
- Attempts to locate a checked-in rules file at repository root, `source/`, and `firebase/` returned 404. Prior source audit notes describe rules, but this run could not re-fetch a rules artifact by those paths. No claim is made that current deployed rules were inspected or tested.
- No Firebase Emulator configuration or running isolated emulator was demonstrated in the repository evidence retrieved for this run. Emulator tests were not added or run.

## Required implementation contract (still open)

1. Introduce a local durable operation journal with a unique caller-supplied idempotency key, operation type, immutable payload hash, actor, aggregate IDs, timestamps, attempt count, and explicit state.
2. Persist intent and audit atomically in SQLite before any remote I/O.
3. Derive deterministic remote operation/document IDs from the durable operation ID. A repeated key with a different payload hash must conflict; a repeated key with the same payload must resume/replay without duplicate effects.
4. Represent every remote acknowledgement and local posting separately. A timeout is an unknown outcome, not a failed write; resolve it by deterministic read-back and reconciliation.
5. For inventory transfers, reserve/deduct sender stock once in a local transaction and post receiver stock once in a separate local transaction, both tied to the immutable transfer ID and item snapshot. Never publish remote `received` before durable destination posting.
6. Implement compensations only with proven preconditions and their own idempotency/audit records. Failed compensation must remain `needs_reconciliation`, not be reported as success.
7. Add an owner-only reconciliation view/worker with bounded retry, lease/claim semantics, and explicit operator resolution for irreconcilable conflicts.
8. Extend the remote adapter with a genuinely conditional server-side operation (Firestore transaction/precondition or trusted backend). Do not emulate it using get-then-set.
9. Test with a fake adapter that can fail before persistence, persist then lose the response, fail local commit, fail compensation, and simulate restart at every state boundary. Add concurrent duplicate-send/receive and same-key/different-payload tests.
10. Only after the adapter and rules are present, run isolated Emulator tests for allowed and denied membership/transfer transitions. Never point tests at a production project.

## Gate decisions

| Gate | Decision | Evidence / reason |
|---|---|---|
| Local saga code | NOT IMPLEMENTED | No verified local checkout/runtime; no source change made. |
| Durable idempotency/state migration | NOT IMPLEMENTED | Requires migration design, disposable SQLite upgrade tests, and rollback evidence. |
| Fake adapter + fault injection | NOT IMPLEMENTED | No executable test harness available in this run. |
| Firebase conditional-write capability | BLOCKED | Existing adapter audit reports no CAS/transaction/precondition surface. |
| Firestore rules / Emulator | NOT VERIFIED | Rules path and isolated Emulator setup not established; no cloud calls made. |
| Live Firebase operations | PROHIBITED | Explicit task boundary; none performed. |
| Phase 1 | NOT ACCEPTED | Distributed saga, route contracts, resource authorization, logo recovery, and outbox delivery remain open. |
| Phases 7–9 | NOT STARTED / NOT ELIGIBLE | Earlier acceptance gates are not met. |

## Safety record

No Firebase document was read or written, no rules were deployed, no production database was accessed, no migration was applied, no merge/deployment/release occurred, and no application behavior was changed. No tests or CI result are claimed by this report.

## Next executable step

Provide a disposable checkout pinned to the permitted branch HEAD with the project's Flutter/Dart toolchain and local SQLite test capability. First implement and test the local operation journal and fake-adapter saga independently of Firebase; then add the conditional remote adapter and isolated Emulator rules suite as a separate gated change.

## One-hour continuation — task tracking and CI recheck (2026-12-10)

### Current branch evidence
- Verified branch HEAD before this documentation update: `aef1d499825325e9b4670b7aad183e7f8568680d`.
- Windows build and installer workflow run [48620293719](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48620293719) completed successfully for that HEAD.
- The commit-scoped combined status endpoint returned no additional status entries. No pull-request workflow run was found for that SHA.
- After the master-status documentation update, current branch HEAD is `bdfe43b4e260a3eb24844e07d234cc4b13a4b9c2`. No push workflow run or combined status entry is available yet for this documentation-only commit. Do not transfer the earlier CI success to the newer SHA.

### Three execution tasks created (20-minute timeboxes)
1. [Issue #14 — Durable SQLite operation journal and idempotency contract](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/issues/14).
2. [Issue #15 — Fake Firebase adapter and deterministic fault-injection tests](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/issues/15).
3. [Issue #16 — Organization/transfer Saga boundaries and reconciliation gate](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/issues/16).

The issues define sequential work packages and acceptance criteria. Their creation is not implementation evidence.

### Work completed in this continuation
- Re-read the current organization route handlers, Firebase configuration, cloud-disabled test, server authorization tests, the distributed-consistency plan, and this gate report.
- Confirmed the known split-commit windows remain present: remote organization/member writes precede local linking/audit; remote transfer `sent` precedes local stock deduction; remote `received` precedes local destination stock posting.
- Updated `docs/EXECUTION_MASTER_STATUS.md` with the verified HEAD/CI distinction, three task links, and explicit gate decisions.
- No application source, tests, schema, or migration was changed because the available connector does not provide a disposable local checkout or executable Flutter/Dart/SQLite environment. No unexecuted implementation was committed.

### Current decisions
| Item | Decision |
|---|---|
| Documentation/task breakdown | COMPLETE |
| Windows workflow on prior HEAD `aef1d499...` | PASS |
| CI on documentation HEAD `bdfe43b4...` | NOT YET AVAILABLE |
| SQLite journal / idempotency implementation | NOT IMPLEMENTED |
| Fake adapter / fault-injection tests | NOT IMPLEMENTED |
| Compensation / reconciliation implementation | NOT IMPLEMENTED |
| Firestore rules / isolated Emulator | NOT VERIFIED |
| Phase 1 | NOT ACCEPTED |
| Phases 7–9 | NOT STARTED / NOT ELIGIBLE |

No live Firebase operations, production database access, migration execution, rules deployment, merge, deployment, or release occurred.


## Task 1 execution checkpoint — SQLite journal and idempotency (2026-12-11)

### Verified repository state
- Permitted branch exists: `fix/supermarket-demo-catalog-and-branch-names`.
- Branch HEAD observed at start of this run: `b2124ed143e8ad1d84cf9544120239d93f45eaed` (`docs: record saga task breakdown and CI evidence`).
- Inspected `source/lib/src/server/routes_org.dart`: organization create/join/leave and transfer handlers still directly sequence Firebase calls and local SQLite writes; no operation journal or idempotency contract is present in these handlers.
- Inspected `source/pubspec.yaml`: Dart SDK constraint is `^3.13.4`; `sqlite3: ^3.6.0`, `crypto: ^3.0.7`, and `uuid: ^4.6.0` are declared. Dependency declarations alone do not prove an available local runtime or the database migration API.
- The repository connector can read/write GitHub content but does not provide a disposable checkout, Dart/Flutter executable, or SQLite test harness in this run. The earlier attempt to resolve guessed database paths returned 404; no migration/schema path was inferred from that failure.

### Task 1 outcome
**Application implementation: NOT IMPLEMENTED. Migration: NOT CREATED. Tests: NOT RUN.** No source code or schema was changed. This avoids committing uncompiled/unexecuted persistence code into the inventory/financial mutation boundary. This is a tooling limitation, not a pass.

### Normative SQLite journal contract for implementation

#### 1. Operation identity and request contract
- Every mutating organization/transfer command must carry a caller-generated idempotency key with at least 128 bits of randomness. Scope uniqueness by authenticated actor and operation namespace: `UNIQUE(actor_id, operation_type, idempotency_key)`. Never accept the actor identity from the request body; derive it from the authenticated session.
- Persist a server-generated immutable `operation_id` (UUID) and stable aggregate identity (organization ID or transfer ID). Generate deterministic remote document/event identifiers from `operation_id`, not from retry timestamps.
- Store a canonical request representation and SHA-256 digest. Canonicalization must be specified and versioned: recursively sort object keys; preserve array order; normalize strings to Unicode NFC; encode integers/decimals without locale formatting; reject NaN/infinity; distinguish absent from explicit null; normalize timestamps to UTC ISO-8601 with fixed precision; exclude transport-only fields and the idempotency key itself. Persist `canonicalization_version` so future changes do not silently change equality semantics.
- Same actor + namespace + key + same hash returns the existing operation/result and resumes only if its state is resumable. Same key with a different hash returns HTTP 409 (`idempotency_key_reused`) and performs no side effect. Concurrent first submissions must be serialized by the unique constraint; do not implement check-then-insert in application code.

#### 2. Durable schema (additive migration only)
A candidate `operation_journal` table should contain: `operation_id TEXT PRIMARY KEY`, `actor_id TEXT NOT NULL`, `operation_type TEXT NOT NULL`, `idempotency_key TEXT NOT NULL`, `canonicalization_version INTEGER NOT NULL`, `payload_hash TEXT NOT NULL`, `payload_json TEXT NOT NULL`, `aggregate_type TEXT NOT NULL`, `aggregate_id TEXT NOT NULL`, `state TEXT NOT NULL`, `attempt_count INTEGER NOT NULL DEFAULT 0`, `created_at_utc TEXT NOT NULL`, `updated_at_utc TEXT NOT NULL`, `next_attempt_at_utc TEXT`, `lease_owner TEXT`, `lease_expires_at_utc TEXT`, `last_error_code TEXT`, `last_error_safe_message TEXT`, `remote_reference TEXT`, `result_json TEXT`, and `completed_at_utc TEXT`. Add the unique actor/operation/key index and indexes for `(state,next_attempt_at_utc)` and `(aggregate_type,aggregate_id,created_at_utc)`. Use CHECK constraints for known states and nonnegative counters where supported. Store no secrets or raw Firebase credentials in payload/error columns.
- Keep append-only `operation_journal_events` (event ID, operation ID, sequence, from/to state, event type, timestamp, safe metadata) for auditability; enforce `UNIQUE(operation_id,sequence)`. The journal row is the current projection; event rows are immutable history.
- This is a proposed contract, not a verified migration against the project's actual schema/versioning framework. Do not choose a migration number or table naming convention until the migration registry and database wrapper are inspected in a local checkout.

#### 3. State machine and legal transitions
- `accepted -> local_prepared -> remote_pending -> remote_confirmed -> local_committed -> completed`.
- `remote_pending -> outcome_unknown` on timeout/disconnect after request dispatch; never equate timeout with remote failure.
- `outcome_unknown -> remote_confirmed | remote_rejected | needs_reconciliation` only after authoritative read-back/conditional operation evidence.
- `local_prepared | remote_pending | outcome_unknown | remote_confirmed -> retry_wait` only for retryable conditions, preserving the same operation and remote IDs.
- `needs_reconciliation` is terminal for automatic mutation until an audited operator decision; `failed_permanent` is allowed only when no remote/local effect remains or a verified compensation completed.
- Every transition must be a compare-and-update within a SQLite transaction, checking the expected prior state and affected-row count. A stale worker must not advance a row after its lease expires.

#### 4. Atomic local boundaries
- Transaction A: insert journal row + initial event + immutable domain intent/snapshot + local audit intent; commit before any network I/O.
- Transaction B: apply local reservation/deduction/posting + record local mutation reference + append event + advance state; all in one SQLite transaction. Use unique references such as `UNIQUE(operation_id, effect_type)` on a dedicated effect ledger or existing domain tables where appropriate to prevent double application.
- Never hold a SQLite transaction open across network I/O. A process crash between transactions leaves a durable state that recovery can inspect.
- For transfers, persist an immutable line-item snapshot and quantities/units/cost/stock locations at acceptance. The operation must not re-read mutable cart/product values on retry.

#### 5. Recovery, leases, retries, and API behavior
- Startup/worker recovery scans due nonterminal states in bounded batches. Claim work with a single atomic UPDATE that sets lease owner/expiry only when state is eligible and lease is absent/expired; SQLite RETURNING may be used only after the project's SQLite version is verified. Otherwise check affected-row count within a transaction.
- Exponential backoff with jitter applies only to transient failures; cap attempts and elapsed time, then move to `needs_reconciliation`. Never retry a non-idempotent remote write unless the remote adapter offers an authoritative idempotency/conditional primitive.
- HTTP semantics: first accepted command returns 202 with `operationId`, `state`, and status URL; completed replay returns the stored canonical result; in-progress replay returns 202 and same operation ID; same key/different hash returns 409; permanent validation failure before journal acceptance returns 4xx without an operation; uncertain remote outcome returns a stable pending/reconciliation response, not success.
- Responses must not disclose remote credentials, internal exception traces, or another actor's operation. Status endpoint must authorize the actor/owner and scope every query.

#### 6. Minimum Task 1 acceptance tests (not run)
1. Fresh install and upgrade from every supported historical SQLite schema; verify migration is additive and preserves rows/indexes.
2. Same-key/same-payload sequential replay returns one operation and one local effect.
3. Same-key/different-payload returns 409 with zero second effects.
4. Two concurrent same-key submissions yield exactly one journal row.
5. Crash after journal commit but before network dispatch resumes the same operation.
6. Crash after local effect but before state update is prevented by one transaction or recovered by effect ledger.
7. Expired lease can be reclaimed; active lease cannot be stolen; stale worker cannot commit.
8. Canonicalization vectors cover reordered maps, Unicode NFC, null vs absent, decimal boundaries, array order, UTC timestamps, and canonicalization version.
9. Actor isolation prevents cross-user operation lookup/replay.
10. Integrity checks and migration rollback/backup-restore drills pass on disposable DB copies.

### Evidence and gate decision
| Item | Result |
|---|---|
| Branch existence / starting HEAD | VERIFIED: `fix/supermarket-demo-catalog-and-branch-names` / `b2124ed143e8ad1d84cf9544120239d93f45eaed` |
| Route handler inspection | DONE: `source/lib/src/server/routes_org.dart` |
| SDK/dependency declaration inspection | DONE: `source/pubspec.yaml` |
| Database wrapper / migration registry inspection | BLOCKED: no validated path/runtime available through connector |
| Journal implementation | NOT IMPLEMENTED |
| Migration | NOT CREATED |
| Tests / formatter / analyzer | NOT RUN |
| CI on resulting commit | NOT APPLICABLE: documentation-only change; no application validation |
| Phase 1 | NOT ACCEPTED |
| Phases 7–9 | NOT STARTED / NOT ELIGIBLE |

### Exact safety boundary
No database was opened or modified; no migration was executed; no Firebase document was read or written; no rules were deployed; no merge, deployment, or release occurred. Task 1 remains open pending a disposable checkout with the real database wrapper, migration registry, and Dart/Flutter/SQLite runtime. Task 2 and Task 3 were not performed in this run.


## Task 2 execution checkpoint — fake Firebase adapter and fault-injection design (2026-12-11)

### Verified starting state
- Permitted branch: `fix/supermarket-demo-catalog-and-branch-names`.
- Starting HEAD: `48db074900a87b66e43f787bc99672f5017415ed` (`docs: record task 1 SQLite journal gate result`).
- Re-read `source/lib/src/server/routes_org.dart`, `source/pubspec.yaml`, and `source/test/cloud_sync_disabled_test.dart` at that SHA.
- The route code calls the cloud surface through `uid()`, `getDoc(path)`, `setDoc(path, data)`, `deleteDoc(path)`, and `listDocs(path)`. The visible disabled-cloud test only proves local setup remains usable with cloud sync disabled; it does not exercise adapter faults.
- No executable disposable checkout, Dart/Flutter runtime, test runner, or isolated Firebase Emulator was available through the GitHub connector. Guessed adapter source paths returned 404; no adapter file location or API was inferred from that response.

### Fake adapter contract — normative, not implemented code
The fake must implement the exact production-facing cloud interface used by the application, while exposing test-only controls that production code cannot access:

1. **Document store semantics:** deterministic in-memory documents keyed by normalized path; deep-copy input/output so tests cannot mutate stored state by reference; deterministic list ordering; explicit not-found behavior; per-call operation log with sequence number, method, path, request fingerprint, and outcome.
2. **Capability declaration:** expose a read-only capability descriptor. Until a server-side conditional primitive is actually implemented and tested, `supportsConditionalWrites = false`. A client-side get followed by set is never represented as CAS. The fake may optionally model a conditional primitive only as a separately named operation with an atomic compare-and-write implementation.
3. **Fault plan:** queue deterministic faults by method + exact path (or wildcard) + occurrence number. Supported points: fail before persistence; persist then lose acknowledgement; delay beyond caller timeout; return a transient read/list error; reject a delete; and fail a configured compensation write. A fault is consumed exactly once and recorded in the operation log.
4. **Unknown outcomes:** persist-then-timeout must leave the document changed while the caller observes timeout. Tests must prove that retry/read-back discovers the already-applied effect and does not duplicate it.
5. **Duplicate delivery:** replay the same operation twice, including concurrent scheduling where the harness supports it. Verify one logical effect and stable result. Reusing the same idempotency key with a different canonical payload hash must produce a conflict without a remote write.
6. **Isolation:** the fake must not initialize Firebase SDKs, read Firebase credentials, open network sockets, or fall back to the live adapter. Test construction must inject the fake explicitly; no ambient/global adapter switching.
7. **Identity and determinism:** inject a fixed UID and clock; no random IDs or wall-clock dependence in assertions. Seed and reset must be explicit per test.

### Required deterministic fault matrix
| Case | Injected behavior | Required assertion |
|---|---|---|
| F1 | getDoc fails before response | Operation remains retryable; no local success is recorded. |
| F2 | setDoc fails before persistence | Remote state unchanged; retry may apply once. |
| F3 | setDoc persists then acknowledgement is lost | Caller treats outcome as unknown; deterministic read-back confirms one effect. |
| F4 | listDocs transient failure | No partial list is interpreted as complete membership. |
| F5 | deleteDoc fails before persistence | Membership remains; local state is not falsely cleared. |
| F6 | deleteDoc succeeds but response times out | Retry/read-back recognizes absence; no conflicting second effect. |
| F7 | duplicate identical delivery | One logical transfer/organization operation; stable operation result. |
| F8 | same key, changed payload | Conflict; zero second remote mutation. |
| F9 | compensation write fails | Operation enters `needs_reconciliation`; never reports compensated. |
| F10 | remote capability says no conditional writes | Any mutation requiring compare-and-set fails closed. |
| F11 | timeout during remote read-back | Durable state remains unknown/reconcilable; no blind replay. |
| F12 | adapter reset/restart between phases | Persisted fake fixture plus journal recovery yields deterministic replay decision. |

### Test organization and acceptance
- Keep adapter contract tests separate from route-level saga tests. Unit tests cover each fault point and operation log; route tests inject the fake at the composition boundary and exercise the HTTP endpoint with a fixed actor.
- Assert both positive and negative effects: document contents, local SQLite rows/stock ledger, journal state, audit record, number/order of remote calls, and absence of unapproved writes.
- Add restart tests by constructing a new server/database connection over the same temporary database and a rehydrated fake fixture. Do not simulate restart by merely reusing in-memory objects.
- Run targeted tests repeatedly with a fixed seed, then the full source test suite, formatter, analyzer, and CI on the exact resulting commit. Capture commands, exit codes, and run URLs.
- Emulator tests remain a separate later gate. Do not use Emulator unless its project ID, host endpoints, credentials, and rules are demonstrably isolated from production.

### Task 2 outcome
**Fake adapter code: NOT IMPLEMENTED. Fault-injection tests: NOT ADDED OR RUN.** This checkpoint adds only a testable interface/behavior contract and acceptance matrix. The connector provides GitHub source/file operations but no executable local toolchain or safe emulator, so committing speculative Dart test code would be unverifiable. No Firebase SDK initialization, remote document operation, Emulator connection, production access, or rules change occurred.

| Gate | Decision |
|---|---|
| Fake adapter implementation | NOT IMPLEMENTED |
| Fault injection / retry tests | NOT ADDED; NOT RUN |
| Duplicate-delivery / payload-conflict tests | SPECIFIED; NOT RUN |
| Conditional-write capability | NOT AVAILABLE / NOT VERIFIED; fail closed |
| Firebase Emulator isolation | NOT VERIFIED; not used |
| Task 2 | DOCUMENTED CONTRACT COMPLETE; ENGINEERING ACCEPTANCE BLOCKED |
| Phase 1 | NOT ACCEPTED |
| Phases 7–9 | NOT STARTED / NOT ELIGIBLE |

No application source, test source, schema, migration, production database, Firebase document, or published rules were changed. No merge, deployment, or release occurred. Task 3 was not performed in this run.
