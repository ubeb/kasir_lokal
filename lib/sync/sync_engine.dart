import '../data/repo.dart';
import 'cloud_store.dart';

class SyncResult {
  const SyncResult(this.pushed, this.pulled);
  final int pushed;
  final int pulled;
}

/// Push local rows up, pull other devices' rows down.
///
/// Every row has a UUID and the ledgers are append-only, so merging is
/// just "insert if missing". Nothing can clash.
class SyncEngine {
  SyncEngine(this.repo, this.store, {this.pageSize = 400});

  final Repo repo;
  final CloudStore store;
  final int pageSize;

  /// Products are pushed (for a future shared catalog) but not pulled:
  /// each outlet keeps its own product list on its own device.
  static const pushTables = ['outlets', 'products', 'transactions', 'stock_moves', 'kasbon_entries'];

  /// What the owner needs for combined reports.
  static const pullTables = ['outlets', 'transactions', 'kasbon_entries'];

  Future<int> push() async {
    var total = 0;
    for (final table in pushTables) {
      while (true) {
        final rows = await repo.unpushed(table, limit: pageSize);
        if (rows.isEmpty) break;
        await store.put(table, rows);
        await repo.markPushed(table, rows);
        total += rows.length;
        if (rows.length < pageSize) break;
      }
    }
    return total;
  }

  Future<int> pull() async {
    var total = 0;
    for (final table in pullTables) {
      final key = 'pull_mark_$table';
      var cursor = SyncCursor.decode(await repo.getMeta(key)).rewind(const Duration(minutes: 2));
      while (true) {
        final docs = await store.changedSince(table, cursor, limit: pageSize);
        if (docs.isEmpty) break;
        total += await repo.applyRemote(table, [for (final d in docs) d.data]);
        cursor = docs.last.cursor;
        await repo.setMeta(key, cursor.encode());
        if (docs.length < pageSize) break;
      }
    }
    return total;
  }

  Future<SyncResult> run({bool pull = true}) async {
    final pushed = await push();
    final pulled = pull ? await this.pull() : 0;
    return SyncResult(pushed, pulled);
  }
}
