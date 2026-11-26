import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kasir_lokal/data/db.dart';
import 'package:kasir_lokal/data/models.dart';
import 'package:kasir_lokal/data/repo.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Repo> freshRepo() async {
  final dir = await Directory.systemTemp.createTemp('kl_test');
  final db = await AppDb.openWith(databaseFactoryFfi, p.join(dir.path, 'test.db'));
  return Repo(db);
}

void main() {
  setUpAll(sqfliteFfiInit);

  late Repo repo;
  late String device;
  late Outlet outlet;
  late AppUser owner;

  setUp(() async {
    repo = await freshRepo();
    device = await repo.deviceId();
    await repo.initialSetup(shopName: 'Warung Uji', ownerName: 'Budi', pin: '1234', deviceId: device, sampleData: true);
    outlet = await repo.activeOutlet();
    owner = (await repo.users()).first;
  });

  Product byName(List<Product> list, String name) => list.firstWhere((x) => x.name == name);

  test('setup creates owner, outlet and sample products', () async {
    expect(owner.isOwner, isTrue);
    expect(await repo.verifyPin(owner.id, '1234'), isTrue);
    expect(await repo.verifyPin(owner.id, '0000'), isFalse);
    final products = await repo.products(outlet.id);
    expect(products.length, 8);
    expect(byName(products, 'Kopi Susu').stock, 24);
  });

  test('cash sale lowers stock and shows in report', () async {
    var products = await repo.products(outlet.id);
    final kopi = byName(products, 'Kopi Susu');
    final nasi = byName(products, 'Nasi Goreng');
    final sale = await repo.checkout(
      outlet: outlet,
      user: owner,
      deviceId: device,
      lines: [CartLine(kopi, 2), CartLine(nasi, 1)],
      method: PayMethod.tunai,
      paid: 100000,
    );
    expect(sale.total, 58000);
    expect(sale.change, 42000);
    expect(sale.profit, (18000 - 7000) * 2 + (22000 - 9000));

    products = await repo.products(outlet.id);
    expect(byName(products, 'Kopi Susu').stock, 22);

    final r = await repo.report(outlet.id);
    expect(r.omzet, 58000);
    expect(r.count, 1);
    expect(r.topProducts.first.name, 'Kopi Susu');
    expect(r.byMethod[PayMethod.tunai], 58000);
  });

  test('rejects short cash and too little stock', () async {
    final products = await repo.products(outlet.id);
    final teh = byName(products, 'Teh Botol'); // stock 8
    expect(
      () => repo.checkout(
          outlet: outlet, user: owner, deviceId: device, lines: [CartLine(teh, 1)], method: PayMethod.tunai, paid: 1000),
      throwsA(isA<UserError>()),
    );
    expect(
      () => repo.checkout(
          outlet: outlet, user: owner, deviceId: device, lines: [CartLine(teh, 9)], method: PayMethod.qris, paid: 0),
      throwsA(isA<UserError>()),
    );
  });

  test('kasbon sale, partial payment, then void', () async {
    final products = await repo.products(outlet.id);
    final mie = byName(products, 'Mie Goreng');
    final sale = await repo.checkout(
      outlet: outlet,
      user: owner,
      deviceId: device,
      lines: [CartLine(mie, 2)],
      method: PayMethod.kasbon,
      paid: 0,
      customerName: ' Bu Sri ',
    );
    var balances = await repo.kasbonBalances(outlet.id);
    expect(balances.single.balance, 30000);

    await repo.payKasbon(outlet.id, 'bu sri', 10000, owner.id, device);
    balances = await repo.kasbonBalances(outlet.id);
    expect(balances.single.balance, 20000, reason: 'name match is case-insensitive');

    await repo.voidSale(sale, owner, device);
    balances = await repo.kasbonBalances(outlet.id);
    expect(balances.single.balance, -10000, reason: 'paid 10k for a cancelled 30k sale = credit');

    final r = await repo.report(outlet.id);
    expect(r.omzet, 0);
    expect(r.count, 0);

    final sales = await repo.sales(outlet.id);
    expect(sales.single.voided, isTrue);
    expect(() => repo.voidSale(sale, owner, device), throwsA(isA<UserError>()));
  });

  test('void returns stock', () async {
    var products = await repo.products(outlet.id);
    final kopi = byName(products, 'Kopi Susu');
    final sale = await repo.checkout(
        outlet: outlet, user: owner, deviceId: device, lines: [CartLine(kopi, 3)], method: PayMethod.qris, paid: 0);
    await repo.voidSale(sale, owner, device);
    products = await repo.products(outlet.id);
    expect(byName(products, 'Kopi Susu').stock, 24);
  });

  test('backup round trip keeps data and own device id', () async {
    final products = await repo.products(outlet.id);
    await repo.checkout(
      outlet: outlet,
      user: owner,
      deviceId: device,
      lines: [CartLine(byName(products, 'Kerupuk'), 5)],
      method: PayMethod.tunai,
      paid: 10000,
    );
    final backup = await repo.exportAll();

    final other = await freshRepo();
    final otherDevice = await other.deviceId();
    await other.importAll(backup);
    expect(await other.deviceId(), otherDevice);
    expect((await other.report(outlet.id)).omzet, 10000);
    expect(await other.verifyPin(owner.id, '1234'), isTrue);

    expect(() => other.importAll({'app': 'lain'}), throwsA(isA<UserError>()));
  });

  test('csv escapes commas', () {
    final csv = Repo.salesCsv([
      Sale(
        id: '1',
        no: 'TRX-1',
        outletId: 'o',
        userId: 'u',
        userName: 'Rina',
        method: PayMethod.tunai,
        total: 5000,
        paid: 5000,
        change: 0,
        profit: 1000,
        createdAt: DateTime(2026, 11, 26, 8),
        items: const [SaleItem(productId: 'p', name: 'Teh, manis', qty: 1, price: 5000, cost: 4000)],
      ),
    ]);
    expect(csv, contains('"1× Teh, manis"'));
  });
}
