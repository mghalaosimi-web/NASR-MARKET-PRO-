# NASR MARKET PRO

**نظام إدارة السوبر ماركت والمبيعات والمخزون — Windows x64**

NASR MARKET PRO is an offline-first supermarket management application based on Flutter, SQLite and a local shop server. It reuses the original project's POS, barcode, inventory, purchasing, customer, cash-drawer, reporting, user-permission and backup foundations while replacing the phone-shop navigation and product presets with supermarket workflows.

## Main modules
- Point of sale with barcode scanning, invoices, returns and cash-drawer sessions.
- Product catalogue, categories, stock quantities, low-stock alerts and spreadsheet import.
- Purchases, suppliers, customer accounts and payment tracking.
- Sales, inventory and financial reports.
- Multiple users, roles, audit history, backup and restore.

## Build (Windows 10/11 x64)
Requirements: Flutter stable SDK matching `source/pubspec.yaml`, Visual Studio 2022 Build Tools with Desktop development with C++, and Inno Setup 6.

```powershell
cd source
flutter doctor -v
powershell -ExecutionPolicy Bypass -File .\tool\build_release.ps1
```

The release script runs package resolution, static analysis and tests, builds the Windows x64 application and produces a `NASR-MARKET-PRO-Setup-<version>.exe` installer.

## Current scope and limitations
The inherited database and API still contain internal repair-related tables and routes, but the supermarket navigation and dashboard do not expose those workflows. Perishable-item batches, expiry-date alerts, weighing-scale integration, purchase-order receiving by batch and tax/e-invoice localization are not yet implemented and must not be assumed available.

Cloud synchronization remains disabled by default. Keep the local server on a trusted shop LAN and do not expose it directly to the public internet. Review `SECURITY.md` and `LICENSE_STATUS.md` before deployment or redistribution.
