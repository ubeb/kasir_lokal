import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'db.dart';
import 'models.dart';

/// Thrown for problems the cashier should see (not crashes).
class UserError implements Exception {
  UserError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Repo {
  Repo(this.db);

  final Database db;
  static const _uuid = Uuid();

  String newId() => _uuid.v4();
  int _now() => DateTime.now().millisecondsSinceEpoch;
  static DateTime _date(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);

  // ---------------------------------------------------------------- meta

  Future<String?> getMeta(String key, {DatabaseExecutor? ex}) async {
    final rows = await (ex ?? db).query('meta', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String value, {DatabaseExecutor? ex}) async {
    await (ex ?? db).insert('meta', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Stable id for this install. Stamped on every record.
  Future<String> deviceId() async {
    var id = await getMeta('device_id');
    if (id == null) {
      id = newId();
      await setMeta('device_id', id);
    }
    return id;
  }

  // ------------------------------------------------------------- setup

  Future<bool> hasUsers() async =>
      (Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM users')) ?? 0) > 0;

  Future<void> initialSetup({
    required String shopName,
    required String ownerName,
    required String pin,
    required String deviceId,
    bool sampleData = false,
  }) async {
    final t = _now();
    await db.transaction((tx) async {
      final outletId = newId();
      await tx.insert('outlets', {
        'id': outletId,
        'name': shopName.trim(),
        'address': '',
        'receipt_footer': 'Terima kasih, sampai jumpa lagi!',
        'created_at': t,
        'updated_at': t,
      });
      await setMeta('active_outlet_id', outletId, ex: tx);
      await _insertUser(tx, ownerName, Role.owner, pin);
      if (sampleData) {
        const samples = [
          ('Kopi Susu', 'Minuman', 18000, 7000, true, 24),
          ('Es Teh Manis', 'Minuman', 5000, 1500, true, 60),
          ('Teh Botol', 'Minuman', 6000, 4000, true, 8),
          ('Air Mineral', 'Minuman', 4000, 2500, true, 36),
          ('Nasi Goreng', 'Makanan', 22000, 9000, false, 0),
          ('Mie Goreng', 'Makanan', 15000, 6000, false, 0),
          ('Roti Bakar', 'Makanan', 14000, 5000, false, 0),
          ('Kerupuk', 'Snack', 2000, 800, true, 40),
        ];
        for (final s in samples) {
          final id = newId();
          await tx.insert('products', {
            'id': id,
            'name': s.$1,
            'category': s.$2,
            'price': s.$3,
            'cost': s.$4,
            'track_stock': s.$5 ? 1 : 0,
            'active': 1,
            'created_at': t,
            'updated_at': t,
          });
          if (s.$5) await _moveStock(tx, id, outletId, s.$6, 'initial', null, null, deviceId);
        }
      }
    });
  }

  // ------------------------------------------------------------- users

  static String _salt() => base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
  static String _hash(String pin, String salt) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<String> _insertUser(DatabaseExecutor ex, String name, Role role, String pin) async {
    final t = _now();
    final salt = _salt();
    final id = newId();
    await ex.insert('users', {
      'id': id,
      'name': name.trim(),
      'role': role.code,
      'pin_hash': _hash(pin, salt),
      'pin_salt': salt,
      'active': 1,
      'created_at': t,
      'updated_at': t,
    });
    return id;
  }

  Future<List<AppUser>> users({bool activeOnly = false}) async {
    final rows = await db.query(
      'users',
      where: activeOnly ? 'active = 1' : null,
      orderBy: "CASE role WHEN 'owner' THEN 0 ELSE 1 END, name",
    );
    return rows.map(AppUser.fromMap).toList();
  }

  Future<void> addUser(String name, Role role, String pin) => _insertUser(db, name, role, pin);

  Future<bool> verifyPin(String userId, String pin) async {
    final rows = await db.query('users', where: 'id = ? AND active = 1', whereArgs: [userId]);
    if (rows.isEmpty) return false;
    final r = rows.first;
    return _hash(pin, r['pin_salt'] as String) == r['pin_hash'];
  }

  Future<void> changePin(String userId, String newPin) async {
    final salt = _salt();
    await db.update(
      'users',
      {'pin_hash': _hash(newPin, salt), 'pin_salt': salt, 'updated_at': _now()},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  Future<void> setUserActive(String userId, bool active) async {
    await db.update('users', {'active': active ? 1 : 0, 'updated_at': _now()},
        where: 'id = ?', whereArgs: [userId]);
  }

  // ----------------------------------------------------------- outlets

  Future<Outlet> activeOutlet() async {
    final id = await getMeta('active_outlet_id');
    final rows = id == null
        ? await db.query('outlets', orderBy: 'created_at', limit: 1)
        : await db.query('outlets', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) throw StateError('Belum ada outlet');
    return Outlet.fromMap(rows.first);
  }

  Future<List<Outlet>> outlets() async {
    final rows = await db.query('outlets', orderBy: 'created_at');
    return rows.map(Outlet.fromMap).toList();
  }

  Future<void> updateOutlet(String id, {required String name, required String address, required String footer}) async {
    await db.update(
      'outlets',
      {'name': name.trim(), 'address': address.trim(), 'receipt_footer': footer.trim(), 'updated_at': _now()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------------------------------------------------- products

  Future<List<Product>> products(String outletId) async {
    final rows = await db.rawQuery('''
      SELECT p.*, COALESCE(s.qty, 0) AS stock
      FROM products p
      LEFT JOIN stock s ON s.product_id = p.id AND s.outlet_id = ?
      ORDER BY p.category COLLATE NOCASE, p.name COLLATE NOCASE''', [outletId]);
    return rows.map(Product.fromMap).toList();
  }

  Future<void> saveProduct({
    String? id,
    required String name,
    required String category,
    required int price,
    required int cost,
    required bool trackStock,
    required bool active,
    required int stockChange,
    required String outletId,
    required String userId,
    required String deviceId,
  }) async {
    final t = _now();
    await db.transaction((tx) async {
      final productId = id ?? newId();
      final data = {
        'name': name.trim(),
        'category': category.trim().isEmpty ? 'Lainnya' : category.trim(),
        'price': price,
        'cost': cost,
        'track_stock': trackStock ? 1 : 0,
        'active': active ? 1 : 0,
        'updated_at': t,
      };
      if (id == null) {
        await tx.insert('products', {...data, 'id': productId, 'created_at': t});
      } else {
        await tx.update('products', data, where: 'id = ?', whereArgs: [id]);
      }
      if (trackStock && stockChange != 0) {
        await _moveStock(tx, productId, outletId, stockChange, id == null ? 'initial' : 'restock', null, userId, deviceId);
      }
    });
  }

  Future<void> adjustStock(String productId, String outletId, int delta, String userId, String deviceId) async {
    await db.transaction((tx) async {
      final current = await _stockOf(tx, productId, outletId);
      if (current + delta < 0) throw UserError('Stok tidak boleh minus');
      await _moveStock(tx, productId, outletId, delta, 'adjust', null, userId, deviceId);
    });
  }

  Future<int> _stockOf(DatabaseExecutor ex, String productId, String outletId) async {
    final rows = await ex.query('stock',
        columns: ['qty'], where: 'product_id = ? AND outlet_id = ?', whereArgs: [productId, outletId]);
    return rows.isEmpty ? 0 : rows.first['qty'] as int;
  }

  /// Writes a ledger row and updates the cached stock. Avoids SQLite
  /// UPSERT so it runs on older Android versions too.
  Future<void> _moveStock(DatabaseExecutor ex, String productId, String outletId, int delta, String reason,
      String? refId, String? userId, String deviceId) async {
    final t = _now();
    final updated = await ex.rawUpdate(
      'UPDATE stock SET qty = qty + ?, updated_at = ? WHERE product_id = ? AND outlet_id = ?',
      [delta, t, productId, outletId],
    );
    if (updated == 0) {
      await ex.insert('stock', {'product_id': productId, 'outlet_id': outletId, 'qty': delta, 'updated_at': t});
    }
    await ex.insert('stock_moves', {
      'id': newId(),
      'product_id': productId,
      'outlet_id': outletId,
      'delta': delta,
      'reason': reason,
      'ref_id': refId,
      'user_id': userId,
      'device_id': deviceId,
      'created_at': t,
    });
  }

  // ------------------------------------------------------------- sales

  Future<Sale> checkout({
    required Outlet outlet,
    required AppUser user,
    required String deviceId,
    required List<CartLine> lines,
    required PayMethod method,
    required int paid,
    String? customerName,
  }) async {
    if (lines.isEmpty) throw UserError('Pesanan masih kosong');
    final total = lines.fold<int>(0, (a, l) => a + l.subtotal);
    if (method == PayMethod.tunai && paid < total) throw UserError('Uang yang diterima kurang');
    final customer = customerName?.trim() ?? '';
    if (method == PayMethod.kasbon && customer.isEmpty) throw UserError('Isi nama pelanggan untuk kasbon');

    final profit = lines.fold<int>(0, (a, l) => a + (l.product.price - l.product.cost) * l.qty);
    final t = _now();
    final saleId = newId();

    final no = await db.transaction((tx) async {
      for (final l in lines.where((l) => l.product.trackStock)) {
        final have = await _stockOf(tx, l.product.id, outlet.id);
        if (have < l.qty) throw UserError('Stok ${l.product.name} tinggal $have');
      }
      final counter = int.parse(await getMeta('tx_counter', ex: tx) ?? '0') + 1;
      await setMeta('tx_counter', '$counter', ex: tx);
      final no = 'TRX-${deviceId.substring(0, 4).toUpperCase()}-${counter.toString().padLeft(5, '0')}';

      await tx.insert('transactions', {
        'id': saleId,
        'no': no,
        'outlet_id': outlet.id,
        'device_id': deviceId,
        'user_id': user.id,
        'user_name': user.name,
        'method': method.code,
        'customer_name': customer.isEmpty ? null : customer,
        'total': total,
        'paid': method == PayMethod.tunai ? paid : total,
        'change_amount': method == PayMethod.tunai ? paid - total : 0,
        'profit': profit,
        'void_of': null,
        'created_at': t,
        'updated_at': t,
      });
      for (final l in lines) {
        await tx.insert('transaction_items', {
          'id': newId(),
          'transaction_id': saleId,
          'product_id': l.product.id,
          'name': l.product.name,
          'qty': l.qty,
          'price': l.product.price,
          'cost': l.product.cost,
        });
        if (l.product.trackStock) {
          await _moveStock(tx, l.product.id, outlet.id, -l.qty, 'sale', saleId, user.id, deviceId);
        }
      }
      if (method == PayMethod.kasbon) {
        await _kasbonEntry(tx, outlet.id, customer, total, 'Belanja $no', saleId, user.id, deviceId);
      }
      return no;
    });

    return Sale(
      id: saleId,
      no: no,
      outletId: outlet.id,
      userId: user.id,
      userName: user.name,
      method: method,
      customerName: customer.isEmpty ? null : customer,
      total: total,
      paid: method == PayMethod.tunai ? paid : total,
      change: method == PayMethod.tunai ? paid - total : 0,
      profit: profit,
      createdAt: _date(t),
      items: [
        for (final l in lines)
          SaleItem(productId: l.product.id, name: l.product.name, qty: l.qty, price: l.product.price, cost: l.product.cost),
      ],
    );
  }

  /// Cancels a sale by adding a mirror record. Stock and kasbon are
  /// returned. The original row stays untouched (append-only).
  Future<void> voidSale(Sale sale, AppUser user, String deviceId) async {
    final t = _now();
    await db.transaction((tx) async {
      final already = Sqflite.firstIntValue(
              await tx.rawQuery('SELECT COUNT(*) FROM transactions WHERE void_of = ?', [sale.id])) ??
          0;
      if (already > 0) throw UserError('Transaksi ini sudah dibatalkan');
      final voidId = newId();
      await tx.insert('transactions', {
        'id': voidId,
        'no': '${sale.no}-BATAL',
        'outlet_id': sale.outletId,
        'device_id': deviceId,
        'user_id': user.id,
        'user_name': user.name,
        'method': sale.method.code,
        'customer_name': sale.customerName,
        'total': -sale.total,
        'paid': -sale.paid,
        'change_amount': 0,
        'profit': -sale.profit,
        'void_of': sale.id,
        'created_at': t,
        'updated_at': t,
      });
      for (final i in sale.items) {
        await tx.insert('transaction_items', {
          'id': newId(),
          'transaction_id': voidId,
          'product_id': i.productId,
          'name': i.name,
          'qty': -i.qty,
          'price': i.price,
          'cost': i.cost,
        });
        final tracked = await tx.query('products',
            columns: ['track_stock'], where: 'id = ?', whereArgs: [i.productId]);
        if (tracked.isNotEmpty && tracked.first['track_stock'] == 1) {
          await _moveStock(tx, i.productId, sale.outletId, i.qty, 'void', voidId, user.id, deviceId);
        }
      }
      if (sale.method == PayMethod.kasbon && sale.customerName != null) {
        await _kasbonEntry(
            tx, sale.outletId, sale.customerName!, -sale.total, 'Batal ${sale.no}', voidId, user.id, deviceId);
      }
    });
  }

  /// Sales (not the void mirror rows) in a time range, newest first.
  /// [outletId] null = every outlet on this device (incl. synced ones).
  Future<List<Sale>> sales(String? outletId, {DateTime? from, DateTime? to, int limit = 300}) async {
    final where = StringBuffer('t.void_of IS NULL');
    final args = <Object?>[];
    if (outletId != null) {
      where.write(' AND t.outlet_id = ?');
      args.add(outletId);
    }
    if (from != null) {
      where.write(' AND t.created_at >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      where.write(' AND t.created_at < ?');
      args.add(to.millisecondsSinceEpoch);
    }
    final rows = await db.rawQuery('''
      SELECT t.*, COALESCE(t.user_name, u.name) AS user_name,
        EXISTS(SELECT 1 FROM transactions v WHERE v.void_of = t.id) AS voided
      FROM transactions t LEFT JOIN users u ON u.id = t.user_id
      WHERE $where ORDER BY t.created_at DESC LIMIT $limit''', args);
    if (rows.isEmpty) return [];

    final ids = rows.map((r) => r['id'] as String).toList();
    final items = <String, List<SaleItem>>{};
    final marks = List.filled(ids.length, '?').join(',');
    final itemRows = await db.rawQuery('SELECT * FROM transaction_items WHERE transaction_id IN ($marks)', ids);
    for (final r in itemRows) {
      items.putIfAbsent(r['transaction_id'] as String, () => []).add(SaleItem.fromMap(r));
    }
    return [
      for (final r in rows)
        Sale(
          id: r['id'] as String,
          no: r['no'] as String,
          outletId: r['outlet_id'] as String,
          userId: r['user_id'] as String,
          userName: r['user_name'] as String?,
          method: PayMethod.from(r['method'] as String),
          customerName: r['customer_name'] as String?,
          total: r['total'] as int,
          paid: r['paid'] as int,
          change: r['change_amount'] as int,
          profit: r['profit'] as int,
          createdAt: _date(r['created_at']),
          items: items[r['id']] ?? const [],
          voided: (r['voided'] as int) == 1,
        ),
    ];
  }

  /// Net numbers: void rows carry negative amounts, so plain sums work.
  Future<ReportSummary> report(String? outletId, {DateTime? from, DateTime? to}) async {
    final where = StringBuffer('1 = 1');
    final args = <Object?>[];
    if (outletId != null) {
      where.write(' AND t.outlet_id = ?');
      args.add(outletId);
    }
    if (from != null) {
      where.write(' AND t.created_at >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      where.write(' AND t.created_at < ?');
      args.add(to.millisecondsSinceEpoch);
    }
    final agg = (await db.rawQuery('''
      SELECT COALESCE(SUM(t.total), 0) AS omzet, COALESCE(SUM(t.profit), 0) AS profit,
        COALESCE(SUM(CASE WHEN t.void_of IS NULL THEN 1 ELSE -1 END), 0) AS cnt
      FROM transactions t WHERE $where''', args)).first;
    final top = await db.rawQuery('''
      SELECT MAX(i.name) AS name, SUM(i.qty) AS qty
      FROM transaction_items i JOIN transactions t ON t.id = i.transaction_id
      WHERE $where GROUP BY LOWER(i.name) HAVING SUM(i.qty) > 0
      ORDER BY qty DESC LIMIT 5''', args);
    final methods = await db.rawQuery('''
      SELECT t.method AS method, SUM(t.total) AS total FROM transactions t
      WHERE $where GROUP BY t.method''', args);
    return ReportSummary(
      omzet: agg['omzet'] as int,
      profit: agg['profit'] as int,
      count: agg['cnt'] as int,
      topProducts: [for (final r in top) (name: r['name'] as String, qty: r['qty'] as int)],
      byMethod: {for (final r in methods) PayMethod.from(r['method'] as String): r['total'] as int},
    );
  }

  // ------------------------------------------------------------ kasbon

  static String _customerKey(String name) => name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _kasbonEntry(DatabaseExecutor ex, String outletId, String name, int amount, String note,
      String? refTx, String userId, String deviceId) async {
    await ex.insert('kasbon_entries', {
      'id': newId(),
      'outlet_id': outletId,
      'customer_key': _customerKey(name),
      'customer_name': name.trim(),
      'amount': amount,
      'note': note,
      'ref_tx_id': refTx,
      'user_id': userId,
      'device_id': deviceId,
      'created_at': _now(),
    });
  }

  Future<List<KasbonBalance>> kasbonBalances(String outletId) async {
    final rows = await db.rawQuery('''
      SELECT customer_key, MAX(customer_name) AS name, SUM(amount) AS balance, MAX(created_at) AS last_at
      FROM kasbon_entries WHERE outlet_id = ?
      GROUP BY customer_key HAVING SUM(amount) <> 0
      ORDER BY last_at DESC''', [outletId]);
    return [
      for (final r in rows)
        KasbonBalance(
          key: r['customer_key'] as String,
          name: r['name'] as String,
          balance: r['balance'] as int,
          lastAt: _date(r['last_at']),
        ),
    ];
  }

  Future<List<KasbonEntry>> kasbonHistory(String outletId, String customerKey) async {
    final rows = await db.query('kasbon_entries',
        where: 'outlet_id = ? AND customer_key = ?', whereArgs: [outletId, customerKey], orderBy: 'created_at DESC');
    return [
      for (final r in rows)
        KasbonEntry(amount: r['amount'] as int, note: r['note'] as String, createdAt: _date(r['created_at'])),
    ];
  }

  Future<void> payKasbon(String outletId, String customerName, int amount, String userId, String deviceId) async {
    if (amount <= 0) throw UserError('Jumlah bayar harus lebih dari 0');
    await _kasbonEntry(db, outletId, customerName, -amount, 'Pembayaran', null, userId, deviceId);
  }

  // ------------------------------------------------------ backup / CSV

  Future<Map<String, Object?>> exportAll() async {
    final data = <String, Object?>{};
    for (final table in AppDb.tables) {
      data[table] = await db.query(table);
    }
    return {
      'app': 'kasirlokal',
      'format': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': data,
    };
  }

  /// Replaces all data with a backup. Keeps this device's own id.
  Future<void> importAll(Map<String, Object?> backup) async {
    if (backup['app'] != 'kasirlokal' || backup['format'] != 1) {
      throw UserError('File ini bukan backup KasirLokal');
    }
    final tables = backup['tables'];
    if (tables is! Map) throw UserError('Isi backup rusak');
    final myDevice = await deviceId();
    await db.transaction((tx) async {
      for (final table in AppDb.tables.reversed) {
        await tx.delete(table);
      }
      for (final table in AppDb.tables) {
        final rows = tables[table];
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is! Map) continue;
          final map = Map<String, Object?>.from(row);
          if (table == 'meta' && map['key'] == 'device_id') continue;
          await tx.insert(table, map);
        }
      }
      await setMeta('device_id', myDevice, ex: tx);
    });
  }

  // -------------------------------------------------------------- sync

  static bool _mutable(String table) => table == 'outlets' || table == 'products';

  /// Rows not uploaded yet. Transactions carry their items inline.
  Future<List<Map<String, Object?>>> unpushed(String table, {int limit = 400}) async {
    final rows = await db.query(
      table,
      where: _mutable(table) ? 'pushed_at IS NULL OR updated_at > pushed_at' : 'pushed_at IS NULL',
      orderBy: _mutable(table) ? 'updated_at' : 'created_at',
      limit: limit,
    );
    final out = [for (final r in rows) Map<String, Object?>.from(r)..remove('pushed_at')];
    if (table == 'transactions' && out.isNotEmpty) {
      final ids = out.map((r) => r['id'] as String).toList();
      final marks = List.filled(ids.length, '?').join(',');
      final items = await db.rawQuery('SELECT * FROM transaction_items WHERE transaction_id IN ($marks)', ids);
      final byTx = <String, List<Map<String, Object?>>>{};
      for (final i in items) {
        byTx.putIfAbsent(i['transaction_id'] as String, () => []).add(Map<String, Object?>.from(i));
      }
      for (final r in out) {
        r['items'] = byTx[r['id']] ?? const <Map<String, Object?>>[];
      }
    }
    return out;
  }

  /// Marks uploaded rows. Mutable rows remember the version they sent,
  /// so an edit made during the upload is sent next time.
  Future<void> markPushed(String table, List<Map<String, Object?>> rows) async {
    final batch = db.batch();
    final now = _now();
    for (final r in rows) {
      batch.update(table, {'pushed_at': _mutable(table) ? r['updated_at'] : now},
          where: 'id = ?', whereArgs: [r['id']]);
    }
    await batch.commit(noResult: true);
  }

  final Map<String, Set<String>> _columnCache = {};

  Future<Set<String>> _columns(DatabaseExecutor ex, String table) async {
    final cached = _columnCache[table];
    if (cached != null) return cached;
    final info = await ex.rawQuery('PRAGMA table_info($table)');
    return _columnCache[table] = {for (final c in info) c['name'] as String};
  }

  Map<String, Object?> _only(Map<String, Object?> doc, Set<String> cols) =>
      {for (final e in doc.entries) if (cols.contains(e.key)) e.key: e.value};

  /// Saves rows downloaded from other devices. Append-only tables are
  /// insert-if-missing; outlets keep the newest version. Returns new rows.
  Future<int> applyRemote(String table, List<Map<String, Object?>> docs) async {
    var added = 0;
    final now = _now();
    await db.transaction((tx) async {
      final cols = await _columns(tx, table);
      for (final doc in docs) {
        final id = doc['id'];
        if (id is! String) continue;
        final existing = await tx.query(table, columns: _mutable(table) ? ['updated_at'] : ['id'],
            where: 'id = ?', whereArgs: [id]);
        final row = _only(doc, cols);
        if (_mutable(table)) {
          final remoteAt = row['updated_at'] as int? ?? 0;
          if (existing.isEmpty) {
            await tx.insert(table, {...row, 'pushed_at': remoteAt});
            added++;
          } else if (remoteAt > (existing.first['updated_at'] as int? ?? 0)) {
            await tx.update(table, {...row, 'pushed_at': remoteAt}, where: 'id = ?', whereArgs: [id]);
            added++;
          }
          continue;
        }
        if (existing.isNotEmpty) continue;
        await tx.insert(table, {...row, 'pushed_at': now});
        added++;
        if (table == 'transactions') {
          final itemCols = await _columns(tx, 'transaction_items');
          final items = doc['items'];
          if (items is List) {
            for (final i in items) {
              if (i is! Map) continue;
              await tx.insert('transaction_items', _only(Map<String, Object?>.from(i), itemCols),
                  conflictAlgorithm: ConflictAlgorithm.ignore);
            }
          }
        }
      }
    });
    return added;
  }

  /// Forget upload/download progress (used when switching cloud accounts).
  Future<void> resetSyncState() async {
    await db.transaction((tx) async {
      for (final t in AppDb.syncTables) {
        await tx.update(t, {'pushed_at': null});
      }
      await tx.delete('meta', where: "key LIKE 'pull_mark_%'");
    });
  }

  static String salesCsv(List<Sale> sales) {
    String esc(Object? v) {
      final s = '${v ?? ''}';
      return s.contains(RegExp(r'[",\n;]')) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    final b = StringBuffer('No,Waktu,Kasir,Metode,Pelanggan,Item,Total,Laba,Status\n');
    for (final s in sales) {
      b.writeln([
        s.no,
        s.createdAt.toIso8601String(),
        s.userName,
        s.method.label,
        s.customerName,
        s.itemsSummary,
        s.total,
        s.profit,
        s.voided ? 'Dibatalkan' : 'Lunas',
      ].map(esc).join(','));
    }
    return b.toString();
  }
}
