import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasir_lokal/app.dart';
import 'package:kasir_lokal/data/db.dart';
import 'package:kasir_lokal/data/repo.dart';
import 'package:kasir_lokal/state/app_state.dart';
import 'package:kasir_lokal/sync/cloud_sync.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Real database, real screens, several screen sizes.
/// Any RenderFlex overflow fails the test.
Future<AppState> loggedInOwner() async {
  final dir = await Directory.systemTemp.createTemp('kl_ui');
  final db = await AppDb.openWith(databaseFactoryFfi, p.join(dir.path, 'ui.db'));
  final st = AppState(Repo(db));
  await st.init();
  await st.completeSetup(shopName: 'Warung Kopi Pak Budi', ownerName: 'Budi', pin: '1234', sampleData: true);
  await st.login(st.users.first, '1234');
  return st;
}

/// Lets real database work finish, then pumps until frames stop
/// (or a spinner keeps animating, which pumpAndSettle can't handle).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) break;
  }
}

const sizes = <String, Size>{
  'small phone': Size(360, 720),
  'phone': Size(390, 844),
  'tablet portrait': Size(800, 1280),
  'tablet landscape': Size(1280, 800),
  'desktop': Size(1920, 1080),
};

/// Same providers as main.dart. CloudSync stays in "unavailable" state
/// because Firebase is not initialised in tests.
Widget app(AppState st) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: st),
        ChangeNotifierProvider(create: (_) => CloudSync(st)),
      ],
      child: const KasirApp(),
    );

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    await initializeDateFormatting('id_ID');
  });

  for (final entry in sizes.entries) {
    testWidgets('all screens fit: ${entry.key}', (tester) async {
      tester.view.physicalSize = entry.value;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final st = (await tester.runAsync(loggedInOwner))!;
      await tester.pumpWidget(app(st));
      await settle(tester);

      // Sell one Kopi Susu with exact cash.
      await tester.ensureVisible(find.text('Kopi Susu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kopi Susu'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bayar').last);
      await tester.pumpAndSettle();
      expect(find.text('Pembayaran'), findsOneWidget);
      await tester.tap(find.text('Uang pas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi'));
      await settle(tester);
      await settle(tester);
      expect(find.text('Transaksi berhasil'), findsOneWidget);
      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();

      for (final tab in ['Stok', 'Kasbon', 'Laporan', 'Setelan', 'Kasir']) {
        await tester.tap(find.text(tab).last);
        await settle(tester);
      }
    });
  }

  testWidgets('phone with large text', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final st = (await tester.runAsync(loggedInOwner))!;
    await tester.pumpWidget(app(st));
    await settle(tester);
    for (final tab in ['Stok', 'Kasbon', 'Laporan', 'Setelan', 'Kasir']) {
      await tester.tap(find.text(tab).last);
      await settle(tester);
    }
  });

  testWidgets('setup and login screens fit on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final st = (await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('kl_setup');
      final db = await AppDb.openWith(databaseFactoryFfi, p.join(dir.path, 's.db'));
      final s = AppState(Repo(db));
      await s.init();
      return s;
    }))!;
    await tester.pumpWidget(app(st));
    await settle(tester);
    expect(find.text('Siapkan toko kamu'), findsOneWidget);

    await tester.runAsync(
        () => st.completeSetup(shopName: 'Toko A', ownerName: 'Ani', pin: '4321', sampleData: false));
    await settle(tester);
    expect(find.text('Masuk sebagai'), findsOneWidget);

    for (final d in ['4', '3', '2', '1']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.tap(find.bySemanticsLabel('Masuk'));
    await settle(tester);
    await settle(tester);
    expect(find.text('Belum ada produk. Tambah di menu Stok.'), findsOneWidget);
  });

  for (final size in const [Size(360, 720), Size(1280, 800)]) {
    testWidgets('cloud card states and outlet chips fit at ${size.width.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final st = (await tester.runAsync(() async {
        final s = await loggedInOwner();
        final now = DateTime.now().millisecondsSinceEpoch;
        await s.repo.applyRemote('outlets', [
          {'id': 'remote-1', 'name': 'Outlet Kampus Universitas Negeri', 'address': '', 'receipt_footer': '',
           'created_at': now, 'updated_at': now},
        ]);
        await s.refresh(local: false);
        return s;
      }))!;
      final cloud = CloudSync(st)
        ..status = CloudStatus.error
        ..email = 'pemilik.warung.kopi.panjang@gmail.com'
        ..message = 'Tidak ada internet. Data aman di perangkat dan akan dikirim nanti.';
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: st),
          ChangeNotifierProvider.value(value: cloud),
        ],
        child: const KasirApp(),
      ));
      await settle(tester);

      await tester.tap(find.text('Laporan').last);
      await settle(tester);
      expect(find.text('Semua outlet'), findsOneWidget);
      await tester.tap(find.text('Semua outlet'));
      await settle(tester);

      await tester.tap(find.text('Setelan').last);
      await settle(tester);
      await tester.ensureVisible(find.text('Sinkron cloud'));
      await tester.pumpAndSettle();
      expect(find.text('Sinkron sekarang'), findsOneWidget);

      for (final status in [CloudStatus.signedOut, CloudStatus.notConfigured, CloudStatus.idle]) {
        cloud.status = status;
        cloud.notifyListeners();
        await settle(tester);
      }
    });
  }
}
