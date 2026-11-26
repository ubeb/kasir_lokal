import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Local SQLite database. Everything lives on the device; no server.
class AppDb {
  static const int version = 2;
  static const String fileName = 'kasirlokal.db';

  /// Tables in dependency order (used by backup/restore).
  static const List<String> tables = [
    'meta',
    'outlets',
    'users',
    'products',
    'stock',
    'stock_moves',
    'transactions',
    'transaction_items',
    'kasbon_entries',
  ];

  static Future<Database> open() async {
    final dir = await getApplicationSupportDirectory();
    final path = p.join(dir.path, fileName);
    return openDatabase(path, version: version, onCreate: onCreate, onUpgrade: onUpgrade, onConfigure: _configure);
  }

  /// Used by tests with sqflite_common_ffi.
  static Future<Database> openWith(DatabaseFactory factory, String path) {
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onCreate: onCreate,
        onUpgrade: onUpgrade,
        onConfigure: _configure,
      ),
    );
  }

  static Future<void> _configure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> onCreate(Database db, int version) async {
    await createV1(db);
    await _toV2(db);
  }

  /// The original schema. Kept separate so upgrades can be tested.
  static Future<void> createV1(Database db) async {
    final batch = db.batch();
    batch.execute('CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT)');
    batch.execute('''CREATE TABLE outlets(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, address TEXT NOT NULL DEFAULT '',
      receipt_footer TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
    batch.execute('''CREATE TABLE users(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, role TEXT NOT NULL,
      pin_hash TEXT NOT NULL, pin_salt TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
    batch.execute('''CREATE TABLE products(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, category TEXT NOT NULL,
      price INTEGER NOT NULL, cost INTEGER NOT NULL DEFAULT 0,
      track_stock INTEGER NOT NULL DEFAULT 1, active INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
    // Current stock per outlet (a cache of stock_moves).
    batch.execute('''CREATE TABLE stock(
      product_id TEXT NOT NULL, outlet_id TEXT NOT NULL, qty INTEGER NOT NULL DEFAULT 0,
      updated_at INTEGER NOT NULL, PRIMARY KEY(product_id, outlet_id))''');
    // Append-only stock ledger: sale, void, adjust, restock, initial.
    batch.execute('''CREATE TABLE stock_moves(
      id TEXT PRIMARY KEY, product_id TEXT NOT NULL, outlet_id TEXT NOT NULL,
      delta INTEGER NOT NULL, reason TEXT NOT NULL, ref_id TEXT,
      user_id TEXT, device_id TEXT NOT NULL, created_at INTEGER NOT NULL)''');
    // Append-only. A cancelled sale gets a second row with negative
    // amounts and void_of = original id. Nothing is edited or deleted.
    batch.execute('''CREATE TABLE transactions(
      id TEXT PRIMARY KEY, no TEXT NOT NULL, outlet_id TEXT NOT NULL,
      device_id TEXT NOT NULL, user_id TEXT NOT NULL, method TEXT NOT NULL,
      customer_name TEXT, total INTEGER NOT NULL, paid INTEGER NOT NULL,
      change_amount INTEGER NOT NULL, profit INTEGER NOT NULL, void_of TEXT,
      created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
    batch.execute('''CREATE TABLE transaction_items(
      id TEXT PRIMARY KEY, transaction_id TEXT NOT NULL, product_id TEXT NOT NULL,
      name TEXT NOT NULL, qty INTEGER NOT NULL, price INTEGER NOT NULL, cost INTEGER NOT NULL)''');
    // Kasbon ledger: + debt, - payment. Balance = SUM(amount).
    batch.execute('''CREATE TABLE kasbon_entries(
      id TEXT PRIMARY KEY, outlet_id TEXT NOT NULL, customer_key TEXT NOT NULL,
      customer_name TEXT NOT NULL, amount INTEGER NOT NULL, note TEXT NOT NULL DEFAULT '',
      ref_tx_id TEXT, user_id TEXT NOT NULL, device_id TEXT NOT NULL, created_at INTEGER NOT NULL)''');
    batch.execute('CREATE INDEX idx_tx_outlet_time ON transactions(outlet_id, created_at)');
    batch.execute('CREATE INDEX idx_tx_void ON transactions(void_of)');
    batch.execute('CREATE INDEX idx_items_tx ON transaction_items(transaction_id)');
    batch.execute('CREATE INDEX idx_kasbon_outlet ON kasbon_entries(outlet_id, customer_key)');
    batch.execute('CREATE INDEX idx_moves_product ON stock_moves(product_id, outlet_id)');
    await batch.commit(noResult: true);
  }

  static Future<void> onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _toV2(db);
  }

  /// Version 2: cloud sync.
  /// - pushed_at marks rows already uploaded (NULL = not yet).
  /// - transactions.user_name keeps the cashier name, so merged reports
  ///   from other devices still show who sold.
  static Future<void> _toV2(Database db) async {
    final batch = db.batch();
    for (final t in syncTables) {
      batch.execute('ALTER TABLE $t ADD COLUMN pushed_at INTEGER');
    }
    batch.execute('ALTER TABLE transactions ADD COLUMN user_name TEXT');
    batch.execute('UPDATE transactions SET user_name = (SELECT name FROM users WHERE users.id = transactions.user_id)');
    batch.execute('CREATE INDEX idx_tx_pushed ON transactions(pushed_at)');
    batch.execute('CREATE INDEX idx_moves_pushed ON stock_moves(pushed_at)');
    batch.execute('CREATE INDEX idx_kasbon_pushed ON kasbon_entries(pushed_at)');
    await batch.commit(noResult: true);
  }

  /// Tables uploaded to the cloud. Users (and their PINs) never leave the device.
  static const List<String> syncTables = ['outlets', 'products', 'transactions', 'stock_moves', 'kasbon_entries'];
}
