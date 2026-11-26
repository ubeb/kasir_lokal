# Cloud sync setup (Firebase)

Project: **digital-wardrobe-9e8c9** (number 235077277901)

Cloud sync is optional. Without these steps the app works normally,
fully offline. The "Sinkron cloud" card in Setelan says Firebase isn't
set up yet.

Supported platforms: Android, iOS, macOS, Windows.
Linux has no Firebase SDK, so it stays backup-file only.

## 1. Firebase Console (browser)

1. **Authentication**: click Get started, open Sign-in method, then turn on
   **Email/Password**.
2. **Firestore Database**: click Create database.
   - Location: `asia-southeast2 (Jakarta)`. You can't change it later.
   - Start in **production mode**.
3. In Firestore, open the **Rules** tab, paste the contents of
   `firestore.rules` and click **Publish**.

## 2. Connect the app (your PC, in the project folder)

```powershell
# one time
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
# if "flutterfire" is not found, add %LOCALAPPDATA%\Pub\Cache\bin to PATH

# in the kasir_lokal folder
flutterfire configure --project=digital-wardrobe-9e8c9 --platforms=android,ios,macos,windows
```

This replaces the placeholder `lib/firebase_options.dart` with the real
keys and registers the Android, iOS, macOS and Windows apps in your project.

Then run `flutter run`. The first Windows build downloads the Firebase
C++ SDK, so it takes a while.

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
- If the app shows a Firestore error asking for an index, open the link in
  the message once. Firebase creates the index.
