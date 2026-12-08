# Phase 3 continuation — inventory count UI, FEFO and concurrency

Date: 2026-12-09
Branch: work/phase-3-inventory-implementation-2026-12-09

## Delivered in this continuation

### Inventory count detail API

Added owner-only GET /api/inventory/counts/<id>. It returns the count header, product lines, and the batch snapshot for batch-tracked products. This gives the client the exact server-side snapshot and avoids rebuilding lot membership from current stock.

### Inventory count application screen

Added InventoryCountScreen and InventoryCountDetailScreen:

- Owner-only entry in the home navigation and dashboard quick actions.
- Select an active warehouse before creating a count.
- List draft and approved count documents and show progress.
- Read each product's expected balance and each tracked lot's batch number and expiry date.
- Enter quantities as human-readable decimal base units (up to three fractional digits); the client converts them to integer milli-units before sending.
- Save partial progress as a draft without approving.
- Require complete product and batch quantities before approval.
- Approved documents become read-only.

### Product photo capture dependency repair

The inventory product form previously imported captureAndUploadPhoto from a deleted phone-repair screen. Added product_photo.dart, using the existing image_picker dependency and the existing /api/files endpoint. It supports camera/gallery selection, JPG/PNG validation, a 4 MiB file limit, and base64 upload. Updated the product form and image-freeze integration test to use the inventory photo helper instead of the removed phone module.

### FEFO and concurrency regression coverage

Added API tests for:

- Expired lots being excluded from FEFO allocation.
- Two concurrent sales being unable to oversell the same batch-tracked stock.
- Two concurrent warehouse transfers being unable to overdraw source batch stock.
- The new count detail API returning the correct batch snapshot.

Updated the cash-drawer POS test to use an actual cash sale as its opening cash movement instead of a call to the retired /api/tickets endpoint. The test now exercises supported sales, expense, close, and reconciliation behavior.

## Runtime evidence

Executed using Flutter 3.50.2 / Dart 3.14.2 in a disposable isolated environment.

| Suite | Result |
|---|---:|
| test/inventory_api_test.dart | 29 passed |
| test/stock_test.dart | 4 passed |
| test/inventory_schema_test.dart | 3 passed |
| test/db_migration_test.dart | 3 passed |
| test/pos_test.dart | 16 passed |
| **Total** | **55 passed** |

Fresh SQLite smoke:
- user_version=27
- PRAGMA integrity_check=ok
- PRAGMA foreign_key_check=0
- 47 tables

Focused Dart analysis across the new count screen, photo helper, navigation, dashboard, inventory routes and the two modified test files reports no errors; four informational deprecation notices remain for package:flutter/material.dart in files using the existing Flutter UI framework.

Repository-wide flutter analyze --no-pub still exits non-zero with 37 errors and 103 total diagnostics. The remaining errors are in the retired repair/ticket receipt models, license/messages screens, and cloud test APIs. They are outside the inventory-count implementation; no deleted feature modules were recreated to silence the analyzer.

## Scope and safety

- No production database was accessed.
- No production deployment or main merge was performed.
- Existing migrations v1–v26 were not edited.
- No historical stock, sale, return, or accounting records were deleted.
- The work remains on the isolated phase-3 branch.

## Acceptance status

The batch-aware count API, detail read model, client workflow, FEFO expiry exclusion, main-warehouse-only POS allocation, and transactional concurrency regressions now have focused runtime evidence. Phase 3 is not yet accepted as a whole: repository-wide analyzer errors remain, and a final end-to-end review of the inventory UI, transfer semantics, reconciliation edge cases, and FEFO across warehouse selection is still required. Phase 4 remains blocked.


### POS warehouse fulfilment rule

The POS screen does not yet expose a warehouse selector. The batch FEFO allocator now consumes only from the main warehouse, matching the existing non-batch sale movement path. A regression test proves stock held in a reserve warehouse cannot be sold from POS until it is transferred to the main warehouse; after transfer, the sale consumes the main-warehouse lot and reconciliation remains consistent.

The inventory API suite now has 29 passing tests; the five-suite total is 55.
