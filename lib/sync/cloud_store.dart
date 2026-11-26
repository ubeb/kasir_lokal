import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Position in a collection's change feed: server time + doc id.
/// Id breaks ties, because one batch shares one server timestamp.
class SyncCursor {
  const SyncCursor(this.micros, this.id);
  final int micros;
  final String id;

  static const start = SyncCursor(0, '');

  String encode() => '$micros|$id';

  static SyncCursor decode(String? s) {
    if (s == null || !s.contains('|')) return start;
    final i = s.indexOf('|');
    return SyncCursor(int.tryParse(s.substring(0, i)) ?? 0, s.substring(i + 1));
  }

  /// Steps back a little so commits that became visible late are not missed.
  /// Re-reading is safe: rows are saved insert-if-missing.
  SyncCursor rewind(Duration d) => micros == 0 ? this : SyncCursor(micros - d.inMicroseconds, '');
}

class RemoteDoc {
  const RemoteDoc(this.data, this.cursor);
  final Map<String, Object?> data;
  final SyncCursor cursor;
}

/// The cloud side of sync. Firestore in the app, an in-memory fake in tests.
abstract class CloudStore {
  /// Upload rows. Each map must have a string `id`. Same id = overwrite.
  Future<void> put(String collection, List<Map<String, Object?>> docs);

  /// Docs written after [after], oldest first.
  Future<List<RemoteDoc>> changedSince(String collection, SyncCursor after, {int limit = 500});
}

/// Layout: businesses/{ownerUid}/{collection}/{rowId}
/// Security rules only let the signed-in owner read/write their own tree.
class FirestoreCloudStore implements CloudStore {
  FirestoreCloudStore(this.firestore, this.uid);

  final FirebaseFirestore firestore;
  final String uid;

  static const _timeout = Duration(seconds: 25);

  CollectionReference<Map<String, dynamic>> _col(String c) =>
      firestore.collection('businesses').doc(uid).collection(c);

  @override
  Future<void> put(String collection, List<Map<String, Object?>> docs) async {
    // Firestore allows 500 writes per batch.
    for (var i = 0; i < docs.length; i += 400) {
      final batch = firestore.batch();
      for (final d in docs.skip(i).take(400)) {
        batch.set(_col(collection).doc(d['id']! as String), {...d, 'syncedAt': FieldValue.serverTimestamp()});
      }
      await batch.commit().timeout(_timeout);
    }
  }

  @override
  Future<List<RemoteDoc>> changedSince(String collection, SyncCursor after, {int limit = 500}) async {
    final ts = Timestamp.fromMicrosecondsSinceEpoch(after.micros);
    var query = _col(collection).orderBy('syncedAt').orderBy(FieldPath.documentId);
    if (after.id.isNotEmpty) {
      query = query.startAfter([ts, after.id]);
    } else if (after.micros > 0) {
      // Firestore rejects an empty document id in a cursor.
      query = query.startAt([ts]);
    }
    final snap = await query.limit(limit).get(const GetOptions(source: Source.server)).timeout(_timeout);
    return [
      for (final doc in snap.docs)
        if (doc.data()['syncedAt'] is Timestamp)
          RemoteDoc(
            Map<String, Object?>.from(doc.data())..remove('syncedAt'),
            SyncCursor((doc.data()['syncedAt'] as Timestamp).microsecondsSinceEpoch, doc.id),
          ),
    ];
  }
}
