# Phase 2 — Source-derived migration register and validation gates

**Date:** 2026-12-10  
**Repository:** `mghalaosimi-web/NASR-MARKET-PRO-`  
**Branch:** `fix/supermarket-demo-catalog-and-branch-names`  
**Source:** `source/lib/src/server/db.dart` (Git blob `7941fb81c62cfd3d327f1f096690c50238910fc4` at the source audit checkpoint)  
**Scope:** static migration inventory plus automated disposable-database tests; not a production database audit.

## 1. Migration register

The migration runner contains 27 sequential scripts (v1–v27). The source comments and major intent are recorded below. Existing entries must remain byte-for-byte stable; only additive future versions may be appended.

| Version | Source comment / primary intent |
|---:|---|
| 1 | Shop, branches, users, sessions, settings and audit log |
| 2 | Customers, legacy devices/tickets, events and payments |
| 3 | Messaging and queued/sent WhatsApp/SMS records |
| 4 | Customer approval, promised pickup and tracking-page sync |
| 5 | Product catalogue, stock movements, sales, returns, cash and customer collections |
| 6 | Serialized/IMEI units, suppliers, purchases, wallets and services |
| 7 | Repair warranty, repair returns, parts, technician commissions and reminders |
| 8 | Product/device images |
| 9 | Historical Saudi phone-number normalization |
| 10 | Multiple units, batches, warehouses and safe legacy stock-balance migration |
| 11 | Chart of accounts and immutable double-entry journal foundation |
| 12 | Base quantities and batch allocations consumed by sales/returns |
| 13 | Separate sold-unit and returned-base quantities for fractional/package sales |
| 14 | Idempotency keys and durable local outbox |
| 15 | Base quantity and cost on multi-unit purchase lines |
| 16 | Warehouse transfer documents and lines |
| 17 | Physical inventory-count documents with stale-snapshot protection |
| 18 | Purchase-return documents linked to purchase lines/suppliers |
| 19 | SQLite-level barcode uniqueness across products and package units |
| 20 | Sale-return documents and idempotency |
| 21 | Backfill aggregate historical sale returns into explicit documents |
| 22 | Supplier refund settlement after purchase returns |
| 23 | Unified idempotency records for financial/stock API mutations |
| 24 | Owner withdrawals counterpart account for manual cash-drawer withdrawals |
| 25 | Cash kept outside the POS drawer separated from daily drawer balance |
| 26 | Legacy repair-service revenue and customer-advance ledger accounts/backfill |
| 27 | Batch-level physical inventory count lines, preserving historical count documents |

### Source-derived object totals

A static scan of the migration source at the recorded blob found:
- 46 distinct `CREATE TABLE` targets.
- 40 `ALTER TABLE` operations across 9 distinct table names.
- 63 index declarations.
- 7 trigger declarations.

These are source declarations, not a live SQLite schema dump or a count of objects in any customer database. Some DDL and data backfills are part of the same migration script.

## 2. Migration identity and compatibility guard

Implemented on this branch:
- The migration runner now refuses to open a database when `PRAGMA user_version` exceeds the current supported migration count. It closes the just-opened SQLite handle and throws a `StateError`; it does not silently continue with an older binary.
- A regression test creates a disposable database, marks it as one schema version newer than the application, and checks that opening fails while the version and sentinel data remain unchanged.
- `AppDb.integrity()` retains the lightweight `quick_check` behavior for normal server startup. Calling `integrity(full: true)` runs full `PRAGMA integrity_check` and `PRAGMA foreign_key_check`; a foreign-key violation cannot be reported as `ok`.
- Regression tests verify both a valid full check and detection of an intentionally inserted orphan reference in a disposable database.

The source change does not edit migration v1–v27 and does not change any database filename, schema version, encryption derivation label or compatibility identifier.

## 3. Historical migration tests — current limitation

Existing `source/test/db_migration_test.dart` includes:
- Current database reopen and customer phone-record preservation.
- A simulated v19 upgrade that starts from a current schema and drops selected v20+ objects before setting `user_version=19`.
- A simulated v25 upgrade that starts from a current schema and drops selected v26+ objects before setting `user_version=25`, then checks repair payment/refund/delivery journal backfill and balanced debit/credit totals.

These are useful regression tests, but they are **not authentic archived database files from released v19/v25 builds**. They do not establish that every historical migration works on every real customer database. The next acceptance step is to obtain sanitized, owner-authorized historical database fixtures or reproduce authentic fixtures from tagged release source and verify their provenance/checksums. Do not use production data without a separate explicit authorization.

## 4. Backup and restore test coverage

The current `source/test/backup_restore_test.dart` defines disposable tests for:
- Complete archive preflight.
- Newer unsupported schema rejection.
- Corrupt archive rejection without replacing active data.
- Database and asset restore while retaining a pre-restore safety snapshot.
- ZIP path traversal rejection.
- Rollback when asset replacement fails after database replacement.

The suite was included in the full test run previously observed on source commit `f0766b8c931b9e061575cfc7ecf754add0edec65`, where the overall test job passed. This is test-environment evidence only. It is not a restore drill against a real shop backup, production DB, or customer attachment archive.

## 5. Per-migration SQL fingerprints

Added `source/test/migration_inventory_test.dart` to:
1. Parse every numbered migration script from `db.dart`.
2. Assert that the versions are contiguous from 1 through `AppDb.currentSchemaVersion`.
3. Emit a SHA-256 fingerprint and source description for every migration to CI logs.

The exact-head CI result and emitted fingerprints must be captured before treating the register as complete. Fingerprints are a review aid; they do not replace immutable Git history or a signed schema release manifest.

## 6. Remaining Phase 2 acceptance gates

- Exact-HEAD CI must pass the new future-schema, full-integrity/FK and migration-fingerprint tests.
- Capture all 27 emitted per-migration SHA-256 values into a checked-in register and tie them to the immutable source commit.
- Obtain/construct and checksum authentic historical fixtures; execute every applicable upgrade path in disposable copies.
- For each fixture, record source version, row counts by critical table, migration exit code, target version, integrity_check, foreign_key_check, and before/after preservation results.
- Perform a real restore rehearsal using a disposable shop backup containing both database and referenced files; verify attachment hashes, row counts, ledger balance and stock reconciliation before/after restore.
- Reconcile general ledger to sales, returns, supplier/customer balances, cash and wallet subledgers after fresh install and historical upgrade.
- Capture EXPLAIN QUERY PLAN for high-volume POS, stock and ledger queries on representative disposable data.
- Do not connect to production or mutate production data.

**Phase 2 decision: NOT ACCEPTED yet.** The fail-closed schema guard and full integrity/FK verification path are implemented with regression coverage pending exact-HEAD CI. The migration register and backup/restore test inventory are documented. Authentic historical fixtures, per-migration fingerprints in the report, restore rehearsal and financial reconciliation remain open.


## 7. Verified SHA-256 fingerprints and CI execution

The fingerprint test passed on GitHub Actions run `48573139716`, source commit `4777febabc1cc8df27caa7ddd75ff2ce5d1b4ee1`. The test parsed 27 migration scripts, verified contiguous versions 1–27 against `AppDb.currentSchemaVersion`, and emitted the following SHA-256 values over the exact SQL string body (UTF-8, including source whitespace):

| Version | SHA-256 |
|---:|---|
| v1 | `5da052cdc8452a941af5cc22082e8f7357ab0b455e7a2ff0fa34346fcebdf283` |
| v2 | `07077c46477e022648c882a6d24a1137fbf444caded0dc363f8b2644b4b3b9cb` |
| v3 | `9bbb9abd8053f812149a2cbff0406ba9bdabd475b185d8bd702ce3c211f81fea` |
| v4 | `a50654b174a37559ce99d154faca05e37b135d22df6ee771644408a4c799f01a` |
| v5 | `5931d8e8e312c1152776bbf9c3138726f536a556b3700e7db13714004311f433` |
| v6 | `0540840661913b5bbd25447f2917a3ebf2aa94574c13c9d804457fa528479e47` |
| v7 | `f72faa5f5a4c84c8614af76238ec7ed242adece1635b4427ffb6e796062742bf` |
| v8 | `1ac6bc9466d3e5e9e4ac898a956132ca03a0193481f36ce173538838880ff561` |
| v9 | `3b409835c9e56de6aa70698418b377d9015eab5532c890d9173001358fd86b7f` |
| v10 | `56497a8e151ac9bc05d83123582542f009106d8cd9c4144ac82a8e4ec9c847ce` |
| v11 | `f27ab61e3bfebaed5d853c2640aef95c3a441ebe162bb08b716e867a85e8dffc` |
| v12 | `88938f635a2d8e273188ab8c0ec08e5b5c96f3ba54a6540b344751f8c423f334` |
| v13 | `0b9de3988af87df78925d4a25aa1baade402f19001c56d1aede50f85bd463a48` |
| v14 | `1a42011a031b23072817319dd835ffc6170d01054ce1da22890ca7a91aa546ba` |
| v15 | `8d2746e4fc163ef4d333ab5cb1144d79bafc87f20aca40708ed8d5a7e60fc3db` |
| v16 | `6088feea2d0a413426d91d78e85b52e13fa093e7f571768437dab06e05a8bddc` |
| v17 | `602e464d6c0834d59041ede8003628cb8ac1f14c5b4ecb3ed7179273b65c4670` |
| v18 | `85c754f9e8fe48e20de5937dc6f8ba9493094403956273fa653f034cdcf8b2b9` |
| v19 | `1ed3e8a68dbcdc633330ecd54d4df479de52abd2353d6c03cf10d1dee39dd221` |
| v20 | `ec4ff62239fa3442b08cab9f611956233df35d1ad5642414e8ac63f181537c90` |
| v21 | `acffe2879bf2c486e064f2e5fb35b76a2bdc6a908ac252cf2dc31985052049f9` |
| v22 | `b1296cd00076dbeba075f04df63c2b60037a6f7f17df78ba36cee9b0ed819253` |
| v23 | `6e940633cc0d4cbe1089d0d4ad5cf0d67733708b4ad8a9c8869dae9693987f4b` |
| v24 | `ea7601a1aa92199cfeb8c17b720792cdad679f91d2272a38421933e0b950bacb` |
| v25 | `7d9c360aa35e3745f9284c76ada2e4b3a15d61dd0e18640d283646c5b764dfbd` |
| v26 | `f9bf18f7d38e94c3d31817b941bd44b6748ac97ada7685aec830f80e7d3c28bb` |
| v27 | `c5dc301dbba04af331b7c5c779e600542afe95463a40e46090750109d6cd91da` |

Run evidence:
- `flutter analyze --no-fatal-infos`: command succeeded; 65 info-level diagnostics were reported.
- Full `flutter test`: **127 passed**.
- Visual preview suite: **13 passed**.
- Visual artifact: [run 48573139716](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48573139716/artifacts/16419290589).
- The rewritten v19 and v25 tests now create disposable databases by replaying the exact historical migration scripts only through their target versions, seed representative legacy records, then run the actual forward migration chain to v27. This replaces the previous current-schema/drop-table simulation. These remain source-replayed fixtures, not customer-supplied archived production database files.

The database guard, full integrity/FK test and migration fingerprint test are now execution-backed on the recorded source commit. A later run is required for the latest changes to the backup archive foreign-key preflight and full-schema restore/asset test.


## 8. Full-schema restore and archive preflight execution

Source commit `deb0c5d28a034206ec23f982f65fe3e112162732`, GitHub Actions run `48573603903`, completed successfully:
- `flutter analyze --no-fatal-infos`: exit success; 65 info-level diagnostics.
- Full test job: **130 passed**.
- Visual preview suite: **13 passed**.
- Backup tests explicitly passed:
  - complete archive preflight;
  - newer unsupported schema rejection;
  - foreign-key-violating archive rejection;
  - corrupt archive rejection without active DB replacement;
  - database/assets restore with pre-restore snapshot;
  - full current-schema shop DB restore, followed by full integrity/FK validation and byte-for-byte logo/product-asset checks;
  - path traversal rejection;
  - rollback when an asset swap fails after DB replacement.
- Visual artifact: [run 48573603903](https://github.com/mghalaosimi-web/NASR-MARKET-PRO-/actions/runs/48573603903/artifacts/16417423883).

This is an executed disposable test drill using a full application schema and generated assets. It is not a production/customer backup restore and no production database was accessed or modified.

### Updated Phase 2 decision

Migration register/fingerprints, source-replayed v19/v25 upgrade paths, future-schema refusal, full integrity/FK checks, full-schema disposable restore, asset verification and restore rollback now have green CI evidence. The only unavailable evidence is a sanitized real-customer archived database snapshot from a released build; the migration fixture is instead built by replaying the exact historical migration scripts and seeding representative legacy records.

**Phase 2 technical test gate: PASS on the recorded source commit, with the historical-fixture provenance limitation above. Formal Phase 2 acceptance remains BLOCKED until Phase 1 is accepted under the project dependency order.** Do not access production to fill the fixture gap.
