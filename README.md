# KasirLokal — offline POS (Flutter)

A fully local cashier app. No server, no API, no monthly cost to run.
All data lives in SQLite on the device. UI text is Indonesian.

**Latest release: [v1.1.0](../../releases/tag/v1.1.0)** — cloud sync works on Android.
v1.1.0 is source only. The newest ready-made APK and Windows builds are in
[v1.0.0](../../releases/tag/v1.0.0). See all versions on the [Releases page](../../releases).

## Download

Ready-to-install builds are attached to each release under **Assets**.

| Platform | File | How to install |
|---|---|---|
| Android 7.0+ | `app-release.apk` | Open the file on the phone. Allow "Install unknown apps" for your browser or file manager when asked. |
| Windows 10/11 | `kasir_lokal-windows.zip` | Extract the zip and run `kasir_lokal.exe`. Keep the other files in the same folder. |
| iOS, macOS, Linux | — | Build from source (see below). |

On first launch the app asks for your shop name, owner name and owner PIN.
All data stays on the device, so make a backup from **Setelan** regularly.

> **Updating:** install the new version over the old one. Your data is kept.
> v1.0.0 is signed with a development key. If a later version switches to a
> release key (for example, for the Play Store), you may need to make a backup,
> uninstall, install the new version, then restore.

## Build from source

Needs Flutter 3.38 or newer (Dart 3.10). Tested on Flutter 3.38.0.
The Android build uses AGP 8.13.1, Kotlin 2.3.21, Gradle 8.14 and Java 17.

```bash
flutter pub get
flutter run            # Android / iOS / Windows / macOS / Linux
flutter test           # 23 tests: data logic, cloud sync, layouts at 5 screen sizes
```

Web is not supported (SQLite is local-file based).

Release builds:

```bash
flutter build apk --release       # build/app/outputs/flutter-apk/app-release.apk
flutter build windows --release   # build/windows/x64/runner/Release/
```

## Features

- **First-run setup**: shop name, owner name, owner PIN. No default password.
- **PIN login** for each user, with a keypad. Hardware keyboards work too.
  After 5 wrong PINs, login locks for 30 seconds.
- **Roles**:
  - Pemilik (owner) can do everything.
  - Kasir can sell, record kasbon and view stock. Laporan is hidden, and a
    kasir can't edit products or users.
- **Kasir**:
  - Product grid with search and category chips.
  - Cart with quantity steppers.
  - Payment by Tunai (quick-cash chips and change), QRIS (static sticker,
    manual confirm) or Kasbon (customer name).
  - Receipt you can share as text.
- **Stok**:
  - Products with price, cost and a "track stock" switch. Turn it off for
    cooked-to-order menu items.
  - Quick +/− buttons, restock, deactivate.
  - Low-stock filter (5 or fewer).
- **Kasbon**: balance per customer, partial payments, history.
- **Laporan**:
  - Today / 7 days / 30 days / all time.
  - Omzet, transaction count, gross profit, average sale, top products,
    totals per payment method.
  - Transaction list with cancel (owner only).
  - CSV export (opens in Excel).
- **Setelan**:
  - Shop data and receipt footer.
  - Users: add, deactivate, change PIN.
  - Backup to a JSON file. Share it to Google Drive, WhatsApp, etc.
  - Restore from file.

## Optional cloud sync (Firebase)

- Each device uploads its sales, stock moves and kasbon.
- The owner sees combined reports for all outlets: Laporan, then
  "Semua outlet".
- The app stays offline-first.
- Configured for **Android** (Firebase project `digital-wardrobe-9e8c9`).
  Windows, iOS and macOS run without the cloud until they are registered.
  Setup notes are in **CLOUD_SETUP.md**.
- Code: `lib/sync/`. Tests with a fake cloud: `test/sync_test.dart`.

## Responsive layout

| Width | Navigation | Kasir screen | Forms |
|---|---|---|---|
| < 600 (phone) | bottom bar | grid + cart bar, cart opens as sheet | bottom sheets |
| 600–1023 (tablet) | rail with labels | grid + cart side panel when ≥ 860 | dialogs |
| ≥ 1024 (desktop / landscape tablet) | extended rail | grid + 400 px cart panel | dialogs |

- Product grid, stat cards and settings cards use `maxCrossAxisExtent` /
  `ResponsiveGrid`, so the column count follows the width.
- The stock list becomes a table at 720 px and wider.
- `test/responsive_test.dart` runs a full sale and opens every tab at
  360×720, 390×844, 800×1280, 1280×800 and 1920×1080, plus a phone with
  1.3× text. Any overflow fails the test.

## Data rules (ready for multi-device / multi-outlet later)

- Every record has a UUID id, never an auto-increment number.
- Rows carry `outlet_id`, `device_id` and `user_id` stamps.
- `transactions`, `stock_moves` and `kasbon_entries` are append-only.
  Cancelling a sale adds a mirror row with negative amounts and
  `void_of = <original id>`. Nothing is edited or deleted, so data from
  several devices can be merged by adding rows.
- Stock is stored per outlet. The product list is shared.
- Receipt numbers include the device code (`TRX-A1B2-00012`), so two
  devices never produce the same number.
- No SQLite UPSERT, so it works on older Android SQLite versions.

## Code map

```
lib/
  main.dart              startup, SQLite FFI on Windows/Linux
  app.dart               theme, setup → login → shell routing
  core/                  rupiah format, breakpoints, receipt text
  data/db.dart           schema
  data/repo.dart         all queries: sale, void, stock, kasbon, report, backup
  data/models.dart
  sync/                  cloud store (Firestore), push/pull engine, CloudSync state
  firebase_options.dart  Firebase settings (Android only for now)
  state/app_state.dart   session, cart, refresh (ChangeNotifier + provider)
  ui/                    screens; ui/kasir/ = grid, cart, payment, receipt
test/
  repo_test.dart         sale, stock, kasbon, void, backup, CSV
  sync_test.dart         two outlets via fake cloud, paging, upgrade from DB v1
  responsive_test.dart   layouts at 5 sizes
```

## Not built yet

- Bluetooth thermal printing. `core/receipt.dart` already makes 32-column
  text. Add an ESC/POS printer package to send it.
- License activation. The Setelan card is a placeholder.
- LAN sync for several cashier devices in one shop. Cloud sync merges
  sales, but stock is still kept per device.
- Product photos and barcode scanning.
- Discounts and tax.

## Changelog

### v1.1.0 — cloud sync on Android
- Firebase cloud sync is set up for Android. Connect an owner account in
  Setelan → Sinkron cloud. Sales, stock moves and kasbon upload in the
  background, and the owner sees combined reports for all outlets
- Added the internet permission for Android release builds
- `firestore.rules` now holds the full rules for the shared Firebase project
- Windows, iOS and macOS stay offline-only for now
- Source-only release: no new APK or Windows build

Full notes: [v1.1.0 release](../../releases/tag/v1.1.0).

### v1.0.0 — first release
- Kasir with Tunai, QRIS and Kasbon payments, and shareable text receipts
- Stok with low-stock filter and a per-product "track stock" switch
- Kasbon balances, partial payments and history
- Laporan with omzet, gross profit, top products, per-method totals and CSV export
- PIN login with Pemilik and Kasir roles
- Backup and restore to a JSON file
- Responsive layout for phone, tablet and desktop
- Optional Firebase cloud sync for multi-outlet reports (off until configured)

Full notes: [v1.0.0 release](../../releases/tag/v1.0.0).
