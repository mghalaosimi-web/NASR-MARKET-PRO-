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


## Task 3 execution checkpoint — Saga orchestration and reconciliation gate (2026-12-11)

### Verified repository state
- Repository: `mghalaosimi-web/NASR-MARKET-PRO-`.
- Permitted branch: `fix/supermarket-demo-catalog-and-branch-names`.
- Branch HEAD at start of this task: `6d181c4f8faddb3f39a0d1ac188f75f6ab36b146` (`docs: record fake Firebase test gate checkpoint`).
- Re-read `source/lib/src/server/routes_org.dart` at that HEAD. It still performs direct Firebase/SQLite sequencing for create, join, leave, transfer send, and transfer receive; there is no durable operation journal, operation status endpoint, compensation coordinator, or reconciliation worker in these handlers.
- The remote transfer is currently written as `sent` before sender stock is deducted locally. Receive currently writes remote `received` before destination stock posting. Organization create/join/leave similarly have remote/local split-commit windows.
- Re-read the existing Saga gate report and master status before appending. Both complete documents were fetched; this checkpoint is appended without replacing their earlier content.

### Saga orchestration contract — normative design, not implemented code

#### A. Required command envelope
Every mutating command (organization create/join/leave and transfer send/receive) must be accepted through a single application service, not independently orchestrated in route handlers. The command envelope must contain:
- authenticated actor ID derived server-side (never trusted from request JSON);
- operation type and aggregate scope (organization, membership, or transfer);
- caller idempotency key with a documented length/character policy;
- versioned canonical payload hash and immutable payload snapshot;
- stable operation ID generated once at acceptance;
- created/updated timestamps from an injectable clock;
- correlation/causation IDs for audit and tracing.

The route layer validates and authorizes, submits the envelope, and returns the operation result. It must not directly sequence cloud writes and inventory mutations.

#### B. Fail-closed remote capability gate
The remote adapter must publish explicit, testable capabilities, including server-side atomic conditional create/update/delete or transaction semantics for each required document transition. The gate is closed unless all of the following are demonstrated:
1. conditional primitive is enforced by the remote service, not simulated by client get-then-set;
2. precondition/version conflict behavior is specified and tested;
3. deterministic remote operation identity and replay semantics are supported;
4. authorization rules permit only the intended actor/role/aggregate transition;
5. emulator/rules tests prove both allowed and denied cases against an isolated project.

If any capability is absent or unknown, the mutating route must return a stable unavailable/blocked response before any remote or inventory mutation. Read-only local operation/status inspection may remain available. A client-side capability flag alone is not proof.

#### C. Operation state machine
Proposed durable states:
- `accepted`: validated intent and immutable payload persisted.
- `local_prepared`: local reservation/intent committed, where the domain operation requires it.
- `remote_pending`: remote conditional command dispatched with deterministic operation ID.
- `remote_confirmed`: authoritative remote acknowledgement/read-back confirms the exact expected version and payload.
- `local_committed`: local stock/membership projection and effect ledger committed atomically.
- `completed`: all required effects and audit records are durable.
- `outcome_unknown`: request may have reached remote service but authoritative outcome is not yet known.
- `compensation_pending`: a specifically defined inverse operation has been durably scheduled.
- `compensated`: compensation is confirmed and its local/remote effects are reconciled.
- `retry_wait`: transient failure with bounded next-attempt time.
- `needs_reconciliation`: automatic progress is unsafe; operator action is required.
- `failed_permanent`: terminal rejection only when no side effect remains, or a verified compensation has completed.

All state changes must use a transactional compare-expected-state update with an affected-row check, append-only transition event, actor/worker identity, and reason code. A worker lease must be checked in the same transaction as the transition. Terminal states cannot be reopened by an ordinary retry.

#### D. Domain-specific sequencing and compensation policy

| Command | Required safe sequence | Compensation / unresolved outcome |
|---|---|---|
| Organization create | Persist operation + deterministic org ID; conditionally create org and owner membership under one remote transaction/batch; confirm; commit local `org_id` and audit in one SQLite transaction. | If remote transaction is atomic and local commit fails, retry local projection idempotently. If remote atomicity is unavailable, do not start. Never delete an org blindly as compensation. |
| Organization join | Persist invite snapshot and operation; conditionally validate invite expiry/usage and create membership in one remote transaction; confirm; commit local link/audit. | If invite consumption/membership outcome is uncertain, read authoritative versions; no second membership write without same operation identity. Conflicting membership => `needs_reconciliation`. |
| Organization leave | Persist operation; conditionally remove/mark membership with expected version; confirm; clear local link and audit atomically. | If remote removal succeeds but local commit fails, replay only local projection. If remote outcome unknown, retain local state as pending and reconcile; do not pretend still linked or fully left. |
| Transfer send | Persist immutable item snapshot; reserve/deduct sender stock and append inventory ledger + operation effect atomically; then conditionally create transfer in `sent` state with immutable transfer ID; confirm and complete sender side. | If remote create is definitively rejected, release reservation through an idempotent compensating ledger entry. If outcome unknown, do not rededuct or release until deterministic remote read-back resolves it. |
| Transfer receive | Persist receive operation; verify recipient, transfer version and status; post destination stock + inventory ledger + receive effect atomically while remote remains `sent`; then conditionally transition remote transfer to `received`; confirm and complete. | If remote transition definitively conflicts after local posting, create a compensating destination reversal only if no downstream consumption occurred and the reversal is itself idempotent/audited. Otherwise freeze and require reconciliation. Never publish `received` before local posting. |

Important: these are cross-resource workflows, not distributed ACID transactions. Compensation is a new business event, never deletion or silent rollback of historical ledger entries. Any irreversible downstream use, uncertain remote version, or failed compensation must move the operation to `needs_reconciliation`.

#### E. Durable reconciliation worker/queue
- Queue is derived from the durable operation journal; no in-memory-only queue is authoritative.
- Claim a bounded batch using an atomic lease claim (owner, expiry, attempt number, heartbeat). Claim and expected-state test must be one SQLite transaction.
- Worker execution is at-least-once. Every local effect and remote command must therefore be idempotent by stable operation/effect ID.
- Backoff applies only to classified transient failures; cap attempts and elapsed time. Unknown outcomes trigger read-only authoritative resolution before any retry.
- A stale lease holder must fail its state/effect commit. Worker crash leaves a reclaimable lease after expiry.
- Operator resolution requires an owner/admin permission check, reason, evidence snapshot, chosen action, and append-only audit record. Manual override must not erase the prior operation history.
- Expose counts and oldest age by state, last error category, next retry, and unresolved amount/quantity; do not expose secrets or another tenant's operation payload.

#### F. Crash-recovery matrix
| Crash/failure point | Recovery rule |
|---|---|
| Before journal commit | No accepted operation and no side effect; client may resubmit. |
| After journal commit, before remote dispatch | Resume same operation ID and immutable payload. |
| Remote rejected before persistence | Retry only if classified transient or mark permanent; local reserved stock may be released through one compensation ledger entry. |
| Remote persisted, response lost | Mark `outcome_unknown`; read back by deterministic ID/version; never blindly create again. |
| Remote confirmed, local projection not committed | Replay only the local transaction using unique effect key. |
| Local posting committed, worker crashes before state advance | Detect the existing effect ledger entry and advance state without applying stock twice. |
| Compensation requested, response lost | Resolve the compensation's own deterministic ID and state before retry. |
| Compensation fails or conflicts | Freeze as `needs_reconciliation`; no success response. |
| Lease expires while old worker is active | New worker claims atomically; old worker's lease/state guard prevents commit. |

#### G. API and operational behavior
- First accepted command: `202 Accepted` with `operationId`, current state, and an authorized status URL.
- Same key + same canonical payload: return the existing operation/result; never create a second effect.
- Same key + different payload hash: `409 Conflict`.
- Operation in progress or outcome unknown: return the same operation ID and a pending/reconciliation state; never return a false success.
- Capability gate closed: return a stable `503`/feature-unavailable response before side effects, with a safe reason code.
- Validation/authorization failure before journal acceptance: return 4xx and create no operation.
- Status/reconciliation endpoints must scope by tenant/aggregate and authorize actor/owner; never permit arbitrary operation-ID enumeration.

### Required test suite (specified, not run)
1. Model-based test covers every allowed and forbidden state transition.
2. Crash injection at every boundary in the recovery matrix, followed by process/database restart.
3. Duplicate concurrent create/join/leave/send/receive requests with same key and identical payload.
4. Same idempotency key with different payload, actor, or aggregate scope is rejected.
5. Remote conditional conflict and stale-version tests.
6. Remote persist-then-timeout followed by read-back; assert exactly one remote and local effect.
7. Local SQLite commit failure after remote confirmation; recovery applies local projection once.
8. Sender reservation release after definitive remote rejection; no release on unknown outcome.
9. Receiver posting followed by remote conflict; verify guarded reversal or `needs_reconciliation`.
10. Compensation timeout, compensation rejection, and repeated compensation.
11. Worker lease expiry, stale worker, competing workers, retry cap, and poison operation.
12. Owner-only reconciliation action, audit completeness, and cross-tenant isolation.
13. Isolated Firebase Emulator rules tests for both permitted and denied transitions, only after project/rules isolation is proven.
14. Fresh/historical SQLite migration, integrity, backup/restore, and inventory-ledger reconciliation drills.

### Task 3 execution result and exact validation evidence
- **Saga orchestration code: NOT IMPLEMENTED.**
- **Compensation code: NOT IMPLEMENTED.**
- **Durable reconciliation worker/queue: NOT IMPLEMENTED.**
- **Tests: NOT ADDED OR RUN.** No Dart/Flutter/SQLite executable checkout or isolated Firebase Emulator is available through the current GitHub connector. It would be unsafe to write uncompiled code across stock mutation boundaries.
- Exact source inspected: `source/lib/src/server/routes_org.dart`; no application source or test file changed.
- CI on exact starting HEAD `6d181c4f8faddb3f39a0d1ac188f75f6ab36b146`: Windows build and installer workflow run [48687890939](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48687890939) completed with conclusion `success`. This is a build/installer workflow only; it does not prove Saga correctness, tests, analyzer, or emulator behavior. Commit-scoped combined status returned no additional status entries.
- No new code commit was created in this task. The only current HEAD evidence is the starting documentation checkpoint above; this task appends documentation only.
- No production database was accessed or modified; no Firebase SDK/network operation, document mutation, Emulator run, migration, or rules deployment occurred. No merge, deployment, or release occurred.

### Final gate decisions
| Gate | Decision |
|---|---|
| Saga orchestration | NOT IMPLEMENTED |
| Compensation policy | SPECIFIED; NOT IMPLEMENTED |
| Durable reconciliation worker/queue | SPECIFIED; NOT IMPLEMENTED |
| Conditional remote transaction/write capability | NOT VERIFIED; fail closed |
| Firestore rules + isolated Emulator | NOT VERIFIED |
| Task 3 | DESIGN / DOCUMENTATION CHECKPOINT COMPLETE; ENGINEERING ACCEPTANCE BLOCKED |
| Phase 1 | **NOT ACCEPTED** |
| Phases 7–9 | **NOT STARTED / NOT ELIGIBLE** |

The next executable prerequisite is a disposable checkout of this exact branch with the declared Dart/Flutter toolchain, actual database wrapper/migration registry, and an isolated local SQLite harness. Remote mutations must remain disabled until server-enforced conditional semantics and isolated rules tests are proven.


## Organization Saga runtime-unblock reinspection (2026-12-11)

### Verified ref and execution limitation
- Permitted branch confirmed: `fix/supermarket-demo-catalog-and-branch-names`.
- Inspection began at HEAD `16041f8b8518e24c9e079ad750796e27cb0984ac`. The GitHub connector provides remote source inspection and documentation commits, not a disposable checkout or executable Dart/Flutter/SQLite runtime. Local `git status` / working-tree cleanliness therefore cannot be claimed.
- No source, test, schema, or migration code was changed; no tests or analyzer were run.

### Exact adapter findings
- File: `source/lib/src/server/firebase_sync.dart` (blob `546aa6dbee44f899e63e2f2ac6fb37c171ce57d2`). The adapter has only `getDoc`, unconditional `setDoc` via Firestore REST PATCH, unconditional `deleteDoc`, and paginated `listDocs`. The PATCH request does not include Firestore `currentDocument.exists` or `currentDocument.updateTime` preconditions. There is no transaction/batch API, compare-and-set primitive, or idempotent operation endpoint. Do not claim CAS or cross-resource atomicity.
- File: `source/lib/src/server/db.dart`. `AppDb.transaction` uses SQLite `BEGIN IMMEDIATE` / COMMIT / ROLLBACK and the schema uses append-only versioned migrations in `_migrations`. This supports local transaction design, but no saga journal/effect ledger/lease queue was verified in the inspected source. Any migration must be additive and validated against fresh and historical DB fixtures before acceptance.
- File: `source/lib/src/server/routes_org.dart` (blob `55684d98afb56e43f4b3e7e6a9046f61c1380c15`).
  - `_orgCreate`: remote org write, remote owner-member write, then local `org_id` setting; crash between any pair leaves partial state.
  - `_orgJoin`: reads invite, writes member, then local `org_id`; no atomic invite consumption or operation identity.
  - `_orgLeave`: deletes remote member then clears local `org_id`; a crash can leave stale local membership.
  - `_orgSendTransfer`: writes remote transfer as `sent` before local stock deduction transaction; a timeout/crash makes the remote/local result ambiguous.
  - `_orgReceiveTransfer`: writes remote status `received` before local stock posting; crash can report received without destination stock.
- File: `source/lib/src/server/api_server.dart`: `FirebaseSync` is instantiated when `cloudSync` is enabled. No separately verified server-enforced conditional capability gate was found in the inspected route/adapter boundary.
- Existing test entry points include `source/test/cloud_sync_disabled_test.dart`, `source/test/server_test.dart`, and `source/test/db_migration_test.dart`; these were inspected by path only and not executed.

### Required implementation order when a safe runtime exists
1. Add an injected remote adapter interface and a fake implementation that records requests and supports fail-before-write, persist-then-timeout, conditional-conflict, and delete-timeout faults. Keep the production adapter capability false until server-side preconditions/transaction behavior and isolated rules tests prove it.
2. Add an additive SQLite migration for a durable saga operation journal, unique idempotency scope/key, canonical payload hash, immutable command snapshot, append-only transition events, unique local effect keys, lease owner/expiry, attempt count, next-attempt timestamp, and terminal/reconciliation states. Define indexes and migration rollback/backup compatibility tests.
3. Implement a single organization command service; route handlers must validate/authenticate and delegate, not sequence Firebase and SQLite themselves. Replays with same scope/key/hash return the same operation; changed hash returns conflict.
4. Exercise create/join/leave crash points with deterministic IDs. For ambiguous remote outcomes, perform authoritative read-only resolution before replay. Do not blindly delete an organization or clear local link as compensation.
5. Keep remote mutation disabled until the adapter has a server-enforced conditional create/update/delete or transaction primitive, explicit version conflict behavior, and Emulator/rules tests in an isolated Firebase project. A fake claiming CAS is not evidence about Firestore.
6. Run targeted fault tests, restart tests against the same temporary SQLite file, full test suite, formatter, analyzer, migration/integrity tests, and CI on the exact resulting HEAD. Capture exact command/exit status and run URL.

### Result for this reinspection
- Organization orchestration code: NOT IMPLEMENTED.
- Fail-closed route guard: NOT ADDED in this run because no safe checkout/runtime exists to compile and validate the route changes; remote organization mutations must be treated as blocked by the acceptance gate, not as proven safe.
- Compensation and durable reconciliation: SPECIFIED, NOT IMPLEMENTED.
- Tests: NOT ADDED OR RUN.
- CI for exact resulting HEAD: NOT CHECKED in this run. Older workflow evidence on `6d181c4f8faddb3f39a0d1ac188f75f6ab36b146` does not apply to later commits.
- Documentation changed only; no production database, Firebase document, published rules, merge, deployment, or release was touched.
- Phase 1: **NOT ACCEPTED**. Phases 7–9: **NOT STARTED / NOT ELIGIBLE**.


## Operational gate checkpoint — 2026-12-11 18:44 Asia/Aden

### Repository verification
- Repository: `mghalaosimi-web/NASR-MARKET-PRO-`.
- Permitted branch verified through GitHub branch and git-ref endpoints: `fix/supermarket-demo-catalog-and-branch-names`.
- Exact starting branch HEAD: `67f20b748233e14f35ebb707e763b7f942319e5b`.
- HEAD commit message: `docs: add source-grounded organization saga blocker review`.
- Working-tree status: **NOT VERIFIABLE**. The available GitHub API exposes committed tree state, not a local checkout/index/worktree. No clean-tree claim is made.
- Recursive tree at starting HEAD: complete (not truncated); relevant blobs include `docs/EXECUTION_MASTER_STATUS.md` (`0aa996b48300bb52fdca0dc1aa8dac036f00b0b7`), `docs/PHASE1_FIREBASE_SQLITE_SAGA_IMPLEMENTATION_GATE_2026-12-10.md` (`109446a75c0a0a8d03a1912f44aee88a337e7adb`), `source/lib/src/server/db.dart` (`7941fb81c62cfd3d327f1f096690c50238910fc4`), `source/lib/src/server/firebase_sync.dart` (`546aa6dbee44f899e63e2f2ac6fb37c171ce57d2`), and `source/test/stock_test.dart` (`7a4f938735e4b17035e39d6784f1910e05de8e84`).

### Operational-gate review
- `routes_org.dart` still performs organization create/join/leave and stock-transfer send/receive through direct Firebase/local SQLite sequences. The observed send path writes remote `sent` before local stock deduction; receive writes remote `received` before local destination stock posting. These are split-commit windows, not distributed transactions.
- The inspected adapter surface exposes document get/set/delete/list operations; no server-enforced conditional update, transaction, precondition, or CAS guarantee was demonstrated. Read-then-write is not CAS. Remote mutation capability therefore remains **DISABLED / FAIL CLOSED**.
- Operational gate must reject remote execution unless adapter capability is positively attested by an implementation-level contract and isolated tests proving server-side preconditions under concurrent writers. Missing, unknown, or downgraded capability must fail closed.
- Operator intervention must expose operation/aggregate IDs, immutable payload hash, current and last-known remote state, attempts, lease/fencing token, error classification, timestamps, and audit history. Conflicts and unknown outcomes require explicit resolution; no blind retry.
- Operator replay must require authorized role, reason, explicit target operation, unchanged idempotency identity/payload hash, proof that the previous effect is absent or idempotently recognized, and a new append-only replay authorization/audit event. Replay must be denied for unknown remote outcomes until reconciled.
- Required observability: counters by operation/state/error class; queue depth and oldest age; retry and dead-letter counts; expired-lease reclaim count; stale-fencing rejection count; unknown-outcome and compensation-failure gauges; structured logs keyed by operation/aggregate/correlation IDs with secrets and customer data redacted.

### Acceptance criteria (not yet met)
1. Local journal transitions and claims are atomic under SQLite transactions; competing workers cannot own the same live lease.
2. Lease expiry increments fencing generation; stale workers cannot commit journal results or local effects.
3. Retries are bounded, jittered/backed off, and classified; poison operations are isolated; exhaustion reaches a terminal dead-letter state.
4. Restart recovery deterministically resumes eligible work without duplicating local or remote effects.
5. Unknown remote outcomes remain quarantined until deterministic read-back or authoritative operator resolution.
6. Compensation is independently idempotent/audited; failed compensation enters manual reconciliation.
7. Operator resolve/replay is permission-checked, reasoned, append-only audited, and cannot change immutable request identity.
8. Fake-adapter fault injection covers success, transient retry, exhaustion, stale lease, conflicting state, duplicate effects, restart recovery, unknown outcomes, and compensation failure.
9. Isolated adapter tests prove server-enforced conditional-write/transaction semantics before any remote mutation capability is enabled. No production Firebase or published rules are used.
10. Formatter, analyzer, migration tests, focused tests, full relevant suite, and CI are recorded against the exact final commit SHA.

### Commands and evidence
- GitHub GET branch endpoint and GET git-ref endpoint: PASS; both resolve the permitted branch to starting SHA `67f20b748233e14f35ebb707e763b7f942319e5b`.
- GitHub GET recursive tree for tree `0cf7715f85fc6983207b0ae30e77789047b8e1ae`: PASS; `truncated=false`.
- GitHub Actions runs for exact starting SHA (push event): 0 runs.
- Commit check-runs for exact starting SHA: `total_count=0`.
- Combined commit status for exact starting SHA: no status entries; legacy status endpoint reports `pending` with `total_count=0`. This is **no CI evidence**, not a pass.
- Local commands `dart format`, `flutter analyze`, `flutter test`, and disposable SQLite migration/fault-injection tests: **NOT RUN**; no checkout or Flutter/Dart/SQLite runtime is available in this execution.
- No application code, migration, test, production database, Firebase document, or published Firebase rule was changed or accessed.

### Gate decisions
- Operational gate: **BLOCKED** pending executable implementation and evidence above.
- Phase 1: **NOT ACCEPTED**.
- Phases 7–9: **NOT STARTED / NOT ELIGIBLE**.
- Merge, deploy, release: **NOT PERFORMED**.


## Remote execution checkpoint — 2026-12-11 20:37 Asia/Aden

### Scope and repository identity
- Repository: `mghalaosimi-web/NASR-MARKET-PRO-`.
- Permitted branch: `fix/supermarket-demo-catalog-and-branch-names`.
- Exact verified starting HEAD: `9ba29edaf6712c85861ff19347c68559c1d987e0` (git ref and commit listing both resolve to this SHA).
- Starting commit message: `docs: record operational saga gate evidence`.
- Starting commit tree: `f12dcd8b18c4d0d23d75af38b6e515a096823f14`.
- The GitHub repository connector is available for committed-tree reads and Git-object writes. It does not expose a local checkout, Git index, or worktree. Consequently `git status --porcelain`, `git rev-parse HEAD`, and any claim of a clean/dirty local working tree were **NOT RUN / NOT VERIFIABLE**. The SHA above is the remote branch HEAD, not a locally checked-out HEAD.
- PR #7 is historical context only: its API record reports closed/merged at `f8605fb120aeb1073f5a83c6e6e382a920e2c07d` on 2026-12-08. No merge action was performed in this checkpoint.

### Committed-tree and source review
- Re-read the complete committed contents of both status reports before appending; their existing contents were retained without replacement or truncation.
- Re-read the source files at the exact starting SHA. Blob identities:
  - `source/lib/src/server/firebase_sync.dart`: `546aa6dbee44f899e63e2f2ac6fb37c171ce57d2`.
  - `source/lib/src/server/routes_org.dart`: `55684d98afb56e43f4b3e7e6a9046f61c1380c15`.
  - `source/lib/src/server/db.dart`: `7941fb81c62cfd3d327f1f096690c50238910fc4`.
  - `source/lib/src/server/api_server.dart`: `39da1ff0b8858d0358e5754a2c166b86516da5b1`.
- Adapter review: `FirebaseSync` exposes `getDoc`, unconditional `setDoc` (Firestore REST PATCH with body `fields` only), `deleteDoc`, and `listDocs`. No Firestore `currentDocument` precondition, updateTime/exists guard, transaction, batch, compare-and-set primitive, or idempotent operation endpoint is implemented in this adapter. A local read followed by a remote write is not server-enforced conditional-write semantics.
- Route review: organization create/join/leave and transfer send/receive handlers directly sequence remote Firestore calls with local SQLite writes. The send path can persist remote `sent` before local stock deduction; receive can persist remote `received` before local destination posting. These remain split-commit / ambiguous-outcome windows.
- Local database review: `AppDb.transaction` uses SQLite `BEGIN IMMEDIATE` / `COMMIT` / `ROLLBACK`; migrations are applied from the append-only `_migrations` list. This proves a local transaction primitive only; it does not make the cross-resource Firebase + SQLite workflow atomic.
- `api_server.dart` keeps `cloudSync` opt-in, but the inspected organization route boundary does not demonstrate a separately enforced server capability attestation that blocks every remote mutation when conditional semantics are absent.

### Commands / queries and actual results
- GitHub GET repository metadata: PASS; repository identity and read/push permissions returned.
- GitHub branch search for exact branch: PASS; exact branch name returned.
- GitHub GET `git/ref/heads/fix/supermarket-demo-catalog-and-branch-names`: PASS; resolved to starting SHA `9ba29edaf6712c85861ff19347c68559c1d987e0` immediately before documentation write.
- GitHub GET commit metadata/diff for starting SHA: PASS; parent and tree metadata returned.
- GitHub GET recursive tree `f12dcd8b18c4d0d23d75af38b6e515a096823f14`: PASS; tree response was complete (`truncated=false`); relevant report/source blobs matched the identities listed above.
- GitHub GET source files at ref `9ba29edaf6712c85861ff19347c68559c1d987e0`: PASS; four source files above were read and reviewed.
- GitHub Actions workflow runs for exact starting SHA, event `push`: 0.
- GitHub Actions workflow runs for exact starting SHA, event `pull_request`: 0.
- GitHub commit check-runs for exact starting SHA: `total_count=0`.
- Combined commit status for exact starting SHA: no status entries. This is **no CI evidence**, not a pass.
- Local commands `git status --porcelain`, `git rev-parse HEAD`, `dart format --output=none --set-exit-if-changed source/lib source/test`, `flutter analyze`, `flutter test`, SQLite fresh/historical migration tests, integrity/foreign-key checks, backup/restore drills, and fake-adapter fault-injection/restart/concurrency tests: **NOT RUN** because no checkout or executable Dart/Flutter/SQLite runtime is exposed in this execution. No test outcome is inferred from test source files.

### Exact change scope and resulting revision
- Only documentation append operations are permitted in this checkpoint; no application source, tests, schema, migration, Firebase configuration, or rules were changed.
- Intended changed paths in this documentation commit: `docs/EXECUTION_MASTER_STATUS.md` and `docs/PHASE1_FIREBASE_SQLITE_SAGA_IMPLEMENTATION_GATE_2026-12-10.md` only.
- The final resulting commit SHA and its exact changed-file list are recorded by the follow-up verification immediately after this append commit is created. This section deliberately does not guess that SHA.

### Operational acceptance / blockers
- Firebase remote mutations: **DISABLED / FAIL CLOSED** for organization and transfer workflows until server-enforced conditional-write/transaction semantics are implemented and proven by isolated tests. Do not use production Firebase, perform real remote writes/deletes, or change published rules.
- Saga journal, effect ledger, compensation execution, durable reconciliation worker/leases/fencing, operator resolution/replay, and comprehensive fault injection remain **NOT IMPLEMENTED / NOT ACCEPTED** unless a later exact-SHA evidence record proves otherwise.
- Formatter: NOT RUN. Analyzer: NOT RUN. Unit tests: NOT RUN. Migration/integrity tests: NOT RUN. Fault-injection tests: NOT RUN. CI for this checkpoint's resulting SHA: to be queried after commit; no prior run may be attributed to a newer SHA.
- Operational gate: **BLOCKED**. No engineering acceptance is granted by this documentation update.
- Phase 1: **NOT ACCEPTED**.
- Phases 7–9: **NOT STARTED / NOT ELIGIBLE**.
- No merge, deploy, release, production database access, real Firebase mutation, or published Firebase rules change was performed.
