# Cloud sync setup (Firebase)

Project: **digital-wardrobe-9e8c9** (number 235077277901)

Status (v1.1.0): **set up for Android.** The Android app
`id.aitron.kasir_lokal` is registered in the project and
`lib/firebase_options.dart` holds its settings. On Windows, iOS and macOS
the app works normally, fully offline, and the "Sinkron cloud" card in
Setelan says Firebase isn't set up yet. Linux has no Firebase SDK, so it
stays backup-file only.

## 1. Firebase Console (already done)

- **Authentication**: Email/Password sign-in is on.
- **Firestore**: uses the project's existing `(default)` database, which
  Digital Wardrobe also uses. Its location is **nam5 (United States)**,
  not Jakarta. The location can't be changed. Sync runs in the
  background, so the extra distance doesn't slow down the cashier.
- **Rules**: `firestore.rules` holds the **full** rules for the whole
  project: the Digital Wardrobe block (`/users/...`) and the KasirLokal
  block (`/businesses/...`). Always publish the whole file. Publishing
  only the KasirLokal block would lock Digital Wardrobe out of its data.

## 2. Adding another platform (Windows, iOS, macOS)

Register the app in Firebase Console, Project settings, Add app, and add
its options to `lib/firebase_options.dart`. Or run this on your PC, in the
kasir_lokal folder:

```powershell
# one time
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
# if "flutterfire" is not found, add %LOCALAPPDATA%\Pub\Cache\bin to PATH

flutterfire configure --project=digital-wardrobe-9e8c9 --platforms=android,windows
```

`flutterfire configure` rewrites `lib/firebase_options.dart`, so keep
`android` in the platform list. The first Windows build downloads the
Firebase C++ SDK, so it takes a while.

## 3. Use it

1. Log in as owner, open **Setelan**, then **Sinkron cloud**, then
   **Hubungkan akun cloud**.
2. On the first device, choose **Akun baru**: one email and password per
   business.
3. On every other device or outlet of the same business, choose **Masuk**
   with the same account.
4. In **Laporan**, chips appear for each outlet plus **Semua outlet** once
   more than one outlet has synced.

## How it works

- Sales are always saved on the device first. Upload happens 5 seconds
  after a change, every 10 minutes, and when you tap "Sinkron sekarang".
  With no internet it retries later and nothing is lost.
- Uploaded: outlets, products, transactions with items, stock moves, kasbon.
- Downloaded to each device: outlets, transactions, kasbon. That is enough
  for combined reports.
- Never uploaded: users and PINs.
- Firestore layout: `businesses/{ownerUid}/{collection}/{rowId}`. The rules
  only let an owner account see its own tree.
- Rows have UUIDs and the ledgers are append-only, so merging can't clash.
- A sale can only be cancelled on the device of its own outlet. That
  device owns the stock.

## Before selling this

- All your customers' data would live in **your** Firebase project. Above
  the free daily quota, Firestore bills you per read and write. That's why
  this fits as a paid yearly add-on.
- The project is named "digital wardrobe". It works, but consider a separate
  project (for example `kasirlokal`) for real customers. Switching means
  running `flutterfire configure` again with the new project id.
- The Android API key in `lib/firebase_options.dart` is shared with the
  Digital Wardrobe Android app. If you restrict it in Google Cloud Console
  (Credentials), add both apps' package names and SHA-1 fingerprints.
- If the app shows a Firestore error asking for an index, open the link in
  the message once. Firebase creates the index.
