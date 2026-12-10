# Phase 1 — Filesystem and Firebase/SQLite consistency remediation plan

**Date:** 2026-12-10  
**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Scope:** design and acceptance criteria only; no runtime mutation was made in this checkpoint.

## 1. Shop logo: filesystem + SQLite boundary

### Current observed behavior
- `PUT /api/shop/logo` decodes a PNG, writes directly to `dataDir/logo.png`, then inserts an audit row.
- The file write and SQLite audit insert are not one atomic resource transaction. A process crash, disk-full condition, or audit failure can leave the new logo installed without a matching audit record.
- `DELETE /api/shop/logo` deletes the file directly, emits a broadcast, and currently has no audit insert. It has the same crash/consistency class and an audit-coverage gap.

### Required protocol (do not implement partially)
Use a recoverable file-operation journal in SQLite plus same-filesystem staged files:
1. Validate PNG bytes and size before any mutation; compute SHA-256 and a unique operation ID.
2. Write the new bytes to a uniquely named staging file in `dataDir`; flush/close it and verify byte length + SHA-256.
3. In a short SQLite transaction, create a pending file-operation row containing operation ID, target, staged path, backup path, old hash (if any), new hash, actor, action, and state. Insert the audit event in that same transaction. The row must be idempotent and uniquely keyed by operation ID.
4. Apply the filesystem transition using same-volume atomic rename: preserve the previous logo as a backup, then rename the staged file to `logo.png`. Never overwrite the only recoverable copy.
5. Verify the target hash. In a second SQLite transaction, mark the operation committed and record the final hash. Only then remove the backup and emit the WebSocket broadcast.
6. On startup, before serving requests, reconcile pending operations deterministically:
   - target hash equals new hash: finish the commit record, then clean backup/staging;
   - target missing/old hash and staging hash equals new hash: retry the atomic promotion;
   - target is old and stage missing/corrupt: mark recoverable failure and preserve backup;
   - target is neither expected old nor new hash: quarantine artifacts and require owner-visible recovery; never silently overwrite.
7. Delete is a journaled operation too: rename the current target to a unique backup, commit the DB operation, then remove backup after commit. Recovery must distinguish “delete pending” from “upload pending”.

### Mandatory tests
- audit insert failure leaves target unchanged and no staged orphan;
- stage write failure leaves target unchanged;
- disk-full/flush/hash mismatch prevents promotion;
- crash simulation after journal insert, after backup rename, after target promotion, and before final commit;
- restart recovery is idempotent across repeated boots;
- backup cleanup happens only after committed state;
- delete follows the same recovery matrix;
- concurrent logo updates are serialized (per-target lock or compare-and-swap generation);
- path traversal is impossible (generated names only; fixed target);
- corrupt/unknown artifacts are preserved for inspection, not auto-deleted.

### Acceptance rule
Do not claim filesystem/SQLite atomicity merely because rename is atomic. The protocol is a recoverable saga with an explicit pending state, durable journal, startup recovery, and fault-injection evidence. No code should be merged until all crash windows are tested on disposable local storage.

## 2. Organization operations: Firebase + SQLite distributed consistency

### Current observed failure windows
- `orgCreate`: creates remote organization and member documents, then writes local `org_id` and audit. A local failure can orphan remote documents.
- `orgJoin`: creates remote membership, then writes local `org_id` and audit. A local failure can leave a remote member linked while the local branch is not.
- `orgLeave`: deletes remote membership before clearing local state and writing audit. A local failure can leave the branch locally linked but remotely removed.
- `orgSendTransfer`: writes a remote transfer as `sent` before deducting local stock. A local transaction failure can leave a transfer document for stock that was not deducted.
- `orgReceiveTransfer`: marks the remote transfer `received` before adding local stock. A local failure can mark it received while the destination has not received inventory.
- The current `FirebaseSync` surface used here exposes document get/list/set/delete calls; the inspected route does not demonstrate a cross-system transaction, conditional compare-and-set, remote idempotency key, or compensation workflow.

### Required saga protocol
Every distributed mutation must have a stable operation ID, explicit state machine, idempotent remote writes, local durable intent, and reconciliation:
- Persist local intent + audit event in one SQLite transaction before remote I/O.
- Use deterministic remote document IDs derived from operation ID; remote writes must be safe to retry.
- Record each remote acknowledgement and local step in durable local state.
- Never treat a timeout as proof that the remote write failed; read back by deterministic ID and reconcile.
- Apply local stock changes only after validating remote state and a durable reservation/transfer intent. Use a local unique constraint/idempotency record to prevent double posting.
- Use compensating actions only when their preconditions are proven; compensation itself must be idempotent and auditable.
- Keep operations in `pending`, `remote_applied`, `local_applied`, `completed`, or `needs_reconciliation` states; expose owner-only diagnostics and retry/recovery controls.
- For stock transfer, sender stock deduction and receiver stock addition must each be posted once, tied to the same immutable transfer ID and item snapshot. A received state must never precede confirmed local receipt posting.
- Membership create/join/leave must be reversible or reconcilable, including orphan org/member documents and local org_id mismatches.
- Add remote rules so only the authorized org owner/member and intended destination can advance each operation; client-side checks alone are insufficient.

### Required Firebase capability gate
Before implementation, inspect and test the actual `FirebaseSync` adapter and Firestore rules for:
- deterministic document IDs;
- transactional/batched writes or conditional updates (if supported);
- server timestamps and type stability;
- authorization/rules for create, join, leave, transfer send/receive;
- timeout/unknown-outcome behavior;
- offline and retry semantics.

If conditional update/transaction support is absent, do not simulate compare-and-set with get-then-set; use a trusted server-side callable/Cloud Function or redesign around an append-only operation log with deterministic IDs and rules that enforce transitions.

### Mandatory tests
- remote write succeeds but response is lost;
- remote write fails before persistence;
- remote write persists but local DB commit fails;
- process exits after each saga state transition;
- repeated request with same operation ID;
- two concurrent receive attempts;
- two concurrent sends against the same stock;
- sender stock changes between validation and posting;
- transfer document tampering or wrong destination;
- duplicate/orphan member/org documents;
- retry/reconciliation after app restart and after prolonged offline period;
- audit failure before any remote mutation;
- compensation failure leaves explicit recoverable state, never a false success.

## 3. Outbox lifecycle — separate but related requirement
The current outbox enqueue/list implementation is not an event-delivery system. Before enabling external delivery, specify:
- event schema/version, aggregate ID, sequence and idempotency key;
- atomic enqueue with business transaction;
- worker claim using lease expiry and owner token;
- bounded exponential retry with jitter and attempt cap;
- ack only after consumer confirmation;
- dead-letter/reconciliation view;
- consumer-side deduplication and ordering policy;
- metrics for pending age, attempts, failures and oldest undelivered event.

Do not mark an event delivered merely because it was read or sent over a socket. The consumer must acknowledge durable processing.

## 4. Execution order and gate
1. Finish the mutation/write-site inventory and DTO/error/authorization contract map.
2. Implement and test logo file-operation journal/recovery on disposable storage.
3. Specify Firebase security rules and saga transitions; prove adapter capabilities before code changes.
4. Implement membership sagas, then transfer sagas, each with deterministic IDs and fault injection.
5. Implement the outbox worker only after the event contract and consumer are defined.
6. Run full CI and inspect all logs; retain exact commit/run evidence.

**Decision:** Phase 1 remains **NOT ACCEPTED**. This plan is not implementation evidence and does not authorize Phase 2–9 work, merge, deployment, release, or production database access. Main remains untouched.


## 5. Additional adapter and Firestore-rules inspection — 2026-12-10

The follow-up inspection narrows the implementation constraints:

- `source/lib/src/core/firebase_config.dart` currently has empty `firebaseProjectId`, `firebaseApiKey`, and `trackingSiteUrl`. Cloud sync is intentionally disabled in the checked-in configuration; the active cloud organization flow is therefore not integration-testable against a configured project from this repository state.
- The only current cloud test, `cloud_sync_disabled_test.dart`, verifies that local setup does not create cloud credentials. It does not exercise organization create/join/leave or transfer operations. The former `test_cloud/org_test.dart` is absent from the current tree.
- `FirebaseSync` currently exposes REST `getDoc`, `setDoc`, `deleteDoc`, and `listDocs`. The inspected adapter has no transaction, batch-write, update-mask, precondition/ETag, or compare-and-set method. A normal PATCH call is not evidence of a conditional state transition.
- Firestore rules currently permit a member to update their own member document without restricting changed fields. The transfer update rule checks the old destination and new status/items, but does not explicitly freeze all immutable transfer fields (such as `fromUid`, `toUid`, organization identity, operation ID, and item metadata). These are rule-hardening requirements, not proof that an exploit has occurred.
- The rules file defines org access, but because the project config is blank and no configured Firebase integration suite was run, deployed-rule parity and runtime enforcement remain unverified.

### Updated hard gate
Do not enable or test live organization mutations until a dedicated non-production Firebase project is configured with reviewed rules and isolated test identities. Before implementation, add emulator or disposable-project tests for every allowed/denied rule transition, and extend the adapter with an explicitly conditional operation mechanism (or a trusted backend). Never substitute client-side get-then-set for compare-and-set.
