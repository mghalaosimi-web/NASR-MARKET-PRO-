# NASR MARKET PRO

**Supermarket sales and inventory management — Windows x64**

NASR MARKET PRO is an offline-first desktop application built with Flutter and SQLite, with a local shop server intended for a trusted LAN. The current branch adapts inherited POS, barcode, inventory, purchasing, customer, cash-drawer, reporting, permissions, and backup foundations to a supermarket-oriented product.

## Intended supermarket modules

- Point of sale, barcode lookup, invoices, returns, and cash-drawer sessions.
- Product catalogue, categories, stock quantities, and low-stock alerts.
- Purchases, suppliers, customer accounts, and payment tracking.
- Sales, inventory, and financial reporting.
- Users, roles, audit history, backup, and restore.

## Current conversion status — not supermarket-only yet

This repository is still in the conversion stage from a phone-shop application. The supermarket-facing demo fixtures and some visible UI/test scenarios have been adapted, but legacy repair and phone workflows remain in application code. In particular, repair screens and domain models, repair API registrations, ticket-linked shop endpoints, POS/purchasing IMEI and serialized-device behavior, repair-related cash/accounting entries, and repair metrics in reports have not all been removed or isolated.

The current branch must therefore **not** be represented or distributed as a fully supermarket-only product. The detailed source inventory, shared dependencies, data-preservation rules, and safe separation sequence are documented in [SUPERMARKET_SCOPE_AUDIT.md](SUPERMARKET_SCOPE_AUDIT.md).

## Data compatibility and preservation

Legacy repair/IMEI tables, historical migrations, and records must remain intact during application-surface removal. Do not drop tables, rewrite historical migrations, or erase records as part of the conversion. Keep generic customer and supplier contact numbers, product barcodes, fractional quantities, packaging units, ordinary stock movements, and supermarket accounting intact. Any future archival or schema retirement requires a separately reviewed plan and successful backup/restore and compatibility tests on disposable copies of representative legacy databases.

## Known supermarket capabilities still requiring implementation or acceptance

Perishable-product batch and expiry-date management, expiry alerts, receiving purchases by batch, weighing-scale integration, and locally appropriate tax/e-invoice behavior are not established as completed features. Multi-branch synchronization, licensing/white-label controls, and production security also require separate verification; do not infer readiness from the supermarket demo fixtures.

## Build (Windows 10/11 x64)

Requirements: Flutter stable SDK matching `source/pubspec.yaml`, Visual Studio 2022 Build Tools with Desktop development with C++, and Inno Setup 6.

```powershell
cd source
flutter doctor -v
powershell -ExecutionPolicy Bypass -File .\\tool\\build_release.ps1
```

The release script restores packages, runs analysis and tests, builds the Windows x64 application, and produces a `NASR-MARKET-PRO-Setup-<version>.exe` installer. Run release builds only through an explicitly approved release process.

## Network and security

Cloud synchronization remains disabled by default. Keep the local server on a trusted, access-controlled shop LAN and do not expose it directly to the public internet. Review [SECURITY.md](SECURITY.md) and [LICENSE_STATUS.md](LICENSE_STATUS.md) before deployment or redistribution.
