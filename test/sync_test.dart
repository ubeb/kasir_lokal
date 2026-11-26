import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kasir_lokal/data/db.dart';
import 'package:kasir_lokal/data/models.dart';
import 'package:kasir_lokal/data/repo.dart';
import 'package:kasir_lokal/sync/cloud_store.dart';
import 'package:kasir_lokal/sync/sync_engine.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// In-memory stand-in for Firestore. One put() = one batch = one
/// server timestamp, like the real thing.
class FakeCloudStore implements CloudStore {
  final Map<String, Map<String, (Map<String, Object?>, SyncCursor)>> _data = {};
  int _clock = 1000000;
  int puts = 0;

  @override
  Future<void> put(String collection, List<Map<String, Object?>> docs) async {
    puts++;
    final ts = _clock += 1000;
    final col = _data.putIfAbsent(collection, () => {});
    for (final d in docs) {
      final id = d['id']! as String;
      // Round-trip through "JSON-like" copies, as Firestore would.
      col[id] = (_deepCopy(d), SyncCursor(ts, id));
    }
  }

  @override
  Future<List<RemoteDoc>> changedSince(String collection, SyncCursor after, {int limit = 500}) async {
    final all = (_data[collection]?.values.toList() ?? [])
      ..sort((a, b) => a.$2.micros != b.$2.micros ? a.$2.micros.compareTo(b.$2.micros) : a.$2.id.compareTo(b.$2.id));
    bool isAfter(SyncCursor c) =>
        after.id.isEmpty ? c.micros >= after.micros : (c.micros > after.micros || (c.micros == after.micros && c.id.compareTo(after.id) > 0));
    return all.where((e) => isAfter(e.$2)).take(limit).map((e) => RemoteDoc(_deepCopy(e.$1), e.$2)).toList();
  }

  int count(String collection) => _data[collection]?.length ?? 0;

  static Map<String, Object?> _deepCopy(Map<String, Object?> m) => {
        for (final e in m.entries)
          e.key: e.value is List
              ? [for (final x in e.value as List) x is Map ? _deepCopy(Map<String, Object?>.from(x)) : x]
              : e.value,
      };
}

class Device {
  Device(this.repo, this.deviceId, this.outlet, this.owner);
  final Repo repo;
  final String deviceId;
  final Outlet outlet;
  final AppUser owner;

  static Future<Device> create(String shop) async {
    final dir = await Directory.systemTemp.createTemp('kl_sync');
    final repo = Repo(await AppDb.openWith(databaseFactoryFfi, p.join(dir.path, 'd.db')));
    final id = await repo.deviceId();
    await repo.initialSetup(shopName: shop, ownerName: 'Budi', pin: '1234', deviceId: id, sampleData: true);
    return Device(repo, id, await repo.activeOutlet(), (await repo.users()).first);
  }

  Future<Sale> sell(String product, int qty, {PayMethod method = PayMethod.qris, String? customer}) async {
    final p = (await repo.products(outlet.id)).firstWhere((x) => x.name == product);
    return repo.checkout(
      outlet: outlet,
      user: owner,
      deviceId: deviceId,
      lines: [CartLine(p, qty)],
      method: method,
      paid: 0,
      customerName: customer,
    );
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  test('two outlets push; owner device sees combined report', () async {
    final cloud = FakeCloudStore();
    final a = await Device.create('Outlet Pasar');
    final b = await Device.create('Outlet Kampus');

    await a.sell('Kopi Susu', 2); // 36.000
    await b.sell('Nasi Goreng', 1); // 22.000
    await b.sell('Es Teh Manis', 3); // 15.000

    final ea = SyncEngine(a.repo, cloud);
    final eb = SyncEngine(b.repo, cloud);
    await eb.run();
    final r = await ea.run();
    expect(r.pulled, greaterThan(0));

    // Device A: own outlet unchanged, all outlets combined.
    expect((await a.repo.report(a.outlet.id)).omzet, 36000);
    expect((await a.repo.report(null)).omzet, 36000 + 22000 + 15000);
    expect((await a.repo.report(b.outlet.id)).count, 2);
    expect((await a.repo.outlets()).map((o) => o.name), containsAll(['Outlet Pasar', 'Outlet Kampus']));

    // Merged sales keep the cashier name and their items.
    final bSales = await a.repo.sales(b.outlet.id);
    expect(bSales.map((s) => s.userName).toSet(), {'Budi'});
    expect(bSales.expand((s) => s.items).map((i) => i.name), containsAll(['Nasi Goreng', 'Es Teh Manis']));

    // B's products do not leak into A's product list / kasir grid.
    expect((await a.repo.products(a.outlet.id)).length, 8);

    // Users and PINs never go to the cloud.
    expect(cloud.count('users'), 0);
  });

  test('sync is idempotent and only sends new rows', () async {
    final cloud = FakeCloudStore();
    final a = await Device.create('A');
    final e = SyncEngine(a.repo, cloud);
    await a.sell('Kerupuk', 2);
    final first = await e.push();
    expect(first, greaterThan(0));
    expect(await e.push(), 0, reason: 'nothing new');

    await a.sell('Kerupuk', 1);
    final second = await e.push();
    expect(second, 2, reason: '1 transaction + 1 stock move');

    // Pulling our own rows back changes nothing.
    await e.pull();
    await e.pull();
    expect((await a.repo.report(null)).omzet, 6000);
    expect((await a.repo.sales(null)).length, 2);
  });

  test('voids and kasbon travel too', () async {
    final cloud = FakeCloudStore();
    final a = await Device.create('A');
    final b = await Device.create('B');
    final sale = await b.sell('Mie Goreng', 2, method: PayMethod.kasbon, customer: 'Bu Sri');
    await SyncEngine(b.repo, cloud).run();
    await b.repo.voidSale(sale, b.owner, b.deviceId);
    await SyncEngine(b.repo, cloud).run();
    await SyncEngine(a.repo, cloud).run();

    expect((await a.repo.report(b.outlet.id)).omzet, 0);
    expect((await a.repo.sales(b.outlet.id)).single.voided, isTrue);
    expect(cloud.count('kasbon_entries'), 2);
    // A's own kasbon screen only shows A's customers.
    expect(await a.repo.kasbonBalances(a.outlet.id), isEmpty);
  });

  test('paging works when one batch is bigger than a page', () async {
    final cloud = FakeCloudStore();
    final a = await Device.create('A');
    final b = await Device.create('B');
    for (var i = 0; i < 7; i++) {
      await b.sell('Es Teh Manis', 1);
    }
    // B uploads everything in one batch; A downloads 3 at a time.
    await SyncEngine(b.repo, cloud, pageSize: 50).push();
    final pulled = await SyncEngine(a.repo, cloud, pageSize: 3).pull();
    expect(pulled, greaterThanOrEqualTo(7));
    expect((await a.repo.report(b.outlet.id)).count, 7);
  });

  test('edited outlet and product are sent again', () async {
    final cloud = FakeCloudStore();
    final a = await Device.create('Lama');
    final e = SyncEngine(a.repo, cloud);
    await e.push();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await a.repo.updateOutlet(a.outlet.id, name: 'Baru', address: '', footer: '');
    expect(await e.push(), 1);

    final b = await Device.create('B');
    await SyncEngine(b.repo, cloud).pull();
    expect((await b.repo.outlets()).map((o) => o.name), contains('Baru'));
  });

  test('switching account re-sends everything', () async {
    final a = await Device.create('A');
    await a.sell('Kerupuk', 1);
    await SyncEngine(a.repo, FakeCloudStore()).push();
    await a.repo.resetSyncState();
    final fresh = FakeCloudStore();
    await SyncEngine(a.repo, fresh).push();
    expect(fresh.count('transactions'), 1);
    expect(fresh.count('products'), 8);
  });

  test('database upgrade from version 1 keeps data and fills cashier name', () async {
    final dir = await Directory.systemTemp.createTemp('kl_up');
    final path = p.join(dir.path, 'old.db');
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(version: 1, onCreate: (db, _) => AppDb.createV1(db)));
    final now = DateTime.now().millisecondsSinceEpoch;
    await old.insert('users', {
      'id': 'u1', 'name': 'Rina', 'role': 'kasir', 'pin_hash': 'x', 'pin_salt': 'y',
      'active': 1, 'created_at': now, 'updated_at': now,
    });
    await old.insert('transactions', {
      'id': 't1', 'no': 'TRX-1', 'outlet_id': 'o1', 'device_id': 'd', 'user_id': 'u1', 'method': 'tunai',
      'total': 5000, 'paid': 5000, 'change_amount': 0, 'profit': 1000, 'created_at': now, 'updated_at': now,
    });
    await old.close();

    final repo = Repo(await AppDb.openWith(databaseFactoryFfi, path));
    final sales = await repo.sales('o1');
    expect(sales.single.userName, 'Rina');
    expect((await repo.unpushed('transactions')).single['user_name'], 'Rina');
  });
}
