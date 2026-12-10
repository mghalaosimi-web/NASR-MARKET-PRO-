# Logo filesystem recovery and sync outbox audit — 2026-12-10

**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Branch inspected:** `fix/supermarket-demo-catalog-and-branch-names`  
**Scope:** source-level inspection of shop-logo handlers, SQLite transaction primitives, the durable outbox schema, and the Firebase sync part. This is an evidence-limited audit; no runtime or disposable checkout was available in this run.

## Repository and CI evidence

- The permitted branch exists.
- The branch comparison against `main` reports 224 commits ahead and 0 behind at inspection time. No merge was performed.
- The known security regression commit `610f9cf7995ecc038d3b57e8406c595247a56bed` has a completed successful GitHub Actions run `48600105722` (workflow: Windows build and installer).
- That CI result is evidence for that exact commit only. It does not validate the logo/outbox changes discussed here; no code changes were made in this run.

## Logo operations: confirmed defects

Source inspected: `source/lib/src/server/routes_shop.dart`.

- `PUT /api/shop/logo` decodes and minimally checks the PNG, then writes directly to `logo.png` with `writeAsBytesSync`. It writes an audit event only after the file write.
- `DELETE /api/shop/logo` directly deletes `logo.png` and then broadcasts. It has no durable operation record and no audit event in the route shown.
- A process crash, disk-full condition, or I/O error during replacement can leave a truncated/partially replaced file. An audit failure after the file write can report failure although the logo has already changed.
- Delete has no backup/restore window: after deletion there is no recovery copy.
- Neither route has a durable state machine for startup recovery.

The SQLite wrapper in `source/lib/src/server/db.dart` supports `BEGIN IMMEDIATE` transactions and migrations, but that cannot make a filesystem rename and a SQLite commit one atomic transaction.

## Safe protocol required before implementation

A recoverable implementation should use a durable operation journal and a deterministic recovery policy, not simply add a temporary file:

1. Validate the PNG completely before creating an operation; write bytes to a unique staging file in the same directory as the destination, flush and close it.
2. In a SQLite transaction, insert a durable operation row with a unique operation ID, kind (replace/delete), expected current-file fingerprint, staged path, backup path, target path, and state. Commit before the filesystem swap.
3. Preserve the previous target as a backup without overwriting an existing recovery artifact. Use same-filesystem atomic rename operations; do not silently fall back to a cross-device copy.
4. Atomically rename the staged file into place for replacement, or move the target into the operation backup for deletion. Flush directory metadata where the platform permits it.
5. Commit the terminal filesystem-applied state and audit event in SQLite. Only then broadcast the new shop state.
6. On startup, inspect non-terminal operations and reconcile target/stage/backup fingerprints. Recovery must be idempotent and must never overwrite an unexpected file. Ambiguous combinations should remain quarantined and surface a health diagnostic rather than guessing.
7. Retain backups until a later cleanup policy proves the operation terminal and the retention window has elapsed.

Required fault-injection windows include: staging create/write/flush failure; journal insert/commit failure; backup rename failure; stage-to-target rename failure; crash after each rename but before journal update; final journal/audit transaction failure; broadcast failure; startup recovery repeated twice; and unexpected target contents. Tests must assert both file bytes and journal state after every injected failure.

**Implementation decision:** Not implemented in this run. The available repository connector can read and commit text files, but it does not provide a disposable working tree or Dart/Flutter execution environment. Implementing filesystem semantics through unexecuted remote source edits would be unsafe, especially across Windows and POSIX rename/flush behavior. No real shop logo or user data was written.

## sync_outbox: observed boundary

Source inspected: migration v14 in `source/lib/src/server/db.dart`.

- `sync_outbox` is a durable local table with `pending`, `processing`, `synced`, and `failed` states, attempts, last_error, timestamps, and uniqueness on `(event_type, entity_id)`.
- The schema does not itself define a lease owner, lease expiry, claim token, retry schedule, or a consumer acknowledgement protocol.
- The inspected Firebase sync part did not expose a verified dispatcher/consumer contract that claims rows, delivers them, and acknowledges them transactionally. No end-to-end external delivery proof was found.
- Therefore enqueueing a row proves only that a local event was recorded. It does not prove that Firebase or any other remote system received or durably applied it.

A safe future dispatcher requires atomic claim with a lease token and expiry, bounded retry/backoff, lease reclamation after process death, acknowledgement conditional on the current claim token, and remote idempotency keyed by the stable outbox event ID. Delivery is necessarily at-least-once unless the remote sink supports an idempotent transaction or deduplication key. Poison events need an explicit dead-letter/manual-reconciliation state and operational visibility. A lease alone cannot guarantee exactly-once delivery.

**Implementation decision:** No dispatcher was added. The transport adapter, remote idempotency semantics, and integration-test boundary are not sufficiently established to implement and claim safe delivery. No Firebase project was contacted and no cloud rules/configuration were changed.

## Verification and limitations

- Source reads completed for `routes_shop.dart`, `db.dart`, `api_server.dart`, and `firebase_sync.dart`.
- CI run `48600105722` was verified as successful for commit `610f9cf...`; it is not a test of this audit.
- No Flutter/Dart tests, SQLite recovery drills, filesystem fault-injection tests, or outbox transport tests were run in this run.
- No source code, migration, database, Firebase resource, logo file, deployment, release, or merge was changed.
- Phase 1 remains **NOT ACCEPTED**. This audit does not satisfy any prior phase gate.

## Resume criteria

Implement the logo journal/recovery state machine on an isolated disposable checkout, add platform-aware fault injection for every listed window, and run the targeted tests on supported Windows and POSIX environments. Separately identify the actual remote outbox consumer and its sink contract; then add claim/lease/ack/retry and duplicate-delivery tests against an isolated fake transport before enabling any live transport.
