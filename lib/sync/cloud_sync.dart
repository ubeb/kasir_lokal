import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';
import '../state/app_state.dart';
import 'cloud_store.dart';
import 'sync_engine.dart';

enum CloudStatus {
  /// Platform has no Firebase SDK (Linux).
  unavailable,

  /// lib/firebase_options.dart is still the placeholder.
  notConfigured,
  signedOut,
  idle,
  syncing,
  error,
}

/// Optional cloud layer. The app never waits for it: sales are saved
/// locally first, then uploaded in the background when online.
class CloudSync extends ChangeNotifier {
  CloudSync(this.app);

  final AppState app;

  CloudStatus status = CloudStatus.unavailable;
  String? email;
  String? message;
  DateTime? lastSync;

  Timer? _timer;
  Timer? _debounce;

  bool get connected => status == CloudStatus.idle || status == CloudStatus.syncing || status == CloudStatus.error;

  static bool get platformSupported => !kIsWeb && defaultTargetPlatform != TargetPlatform.linux;

  Future<void> init() async {
    if (!platformSupported) {
      status = CloudStatus.unavailable;
      return;
    }
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } on UnsupportedError {
      status = CloudStatus.notConfigured;
      return;
    } catch (e) {
      status = CloudStatus.notConfigured;
      message = '$e';
      return;
    }
    // Our SQLite database is the source of truth; no second offline cache.
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: false);
    final last = await app.repo.getMeta('last_cloud_sync');
    lastSync = last == null ? null : DateTime.tryParse(last);
    app.onLocalChange = schedulePush;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      status = CloudStatus.signedOut;
    } else {
      email = user.email;
      status = CloudStatus.idle;
      _startTimers();
    }
  }

  /// Returns an error message, or null on success.
  Future<String?> signIn(String email, String password, {bool createAccount = false}) async {
    try {
      final auth = FirebaseAuth.instance;
      final cred = createAccount
          ? await auth.createUserWithEmailAndPassword(email: email.trim(), password: password)
          : await auth.signInWithEmailAndPassword(email: email.trim(), password: password);
      final uid = cred.user!.uid;
      // Switching to another account: upload everything again to the new one.
      if (await app.repo.getMeta('cloud_uid') != uid) {
        await app.repo.resetSyncState();
        await app.repo.setMeta('cloud_uid', uid);
      }
      this.email = cred.user!.email;
      status = CloudStatus.idle;
      message = null;
      notifyListeners();
      _startTimers();
      return null;
    } on FirebaseAuthException catch (e) {
      return _authMessage(e.code);
    } catch (e) {
      return 'Gagal masuk: $e';
    }
  }

  Future<void> signOut() async {
    _timer?.cancel();
    _debounce?.cancel();
    await FirebaseAuth.instance.signOut();
    email = null;
    message = null;
    status = CloudStatus.signedOut;
    notifyListeners();
  }

  /// Called after every local change. Uploads a few seconds later.
  void schedulePush() {
    if (!connected) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 5), () => syncNow(pull: false));
  }

  void _startTimers() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 10), (_) => syncNow());
    unawaited(syncNow());
  }

  Future<void> syncNow({bool manual = false, bool pull = true}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || status == CloudStatus.syncing) return;
    status = CloudStatus.syncing;
    if (manual) message = null;
    notifyListeners();
    try {
      final engine = SyncEngine(app.repo, FirestoreCloudStore(FirebaseFirestore.instance, user.uid));
      final r = await engine.run(pull: pull);
      lastSync = DateTime.now();
      await app.repo.setMeta('last_cloud_sync', lastSync!.toIso8601String());
      status = CloudStatus.idle;
      message = manual ? 'Terkirim ${r.pushed} data, diterima ${r.pulled} data' : null;
      if (r.pulled > 0) await app.refresh(local: false);
    } on FirebaseException catch (e) {
      status = CloudStatus.error;
      message = _storeMessage(e);
    } on TimeoutException {
      status = CloudStatus.error;
      message = 'Tidak ada internet. Data aman di perangkat dan akan dikirim nanti.';
    } catch (e) {
      status = CloudStatus.error;
      message = 'Sinkronisasi gagal: $e';
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  static String _authMessage(String code) => switch (code) {
        'invalid-email' => 'Format email salah',
        'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Email atau password salah',
        'email-already-in-use' => 'Email sudah terdaftar. Pilih "Masuk".',
        'weak-password' => 'Password minimal 6 karakter',
        'network-request-failed' => 'Tidak ada internet',
        'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi nanti.',
        'operation-not-allowed' => 'Login email belum diaktifkan di Firebase Console (Authentication).',
        _ => 'Gagal masuk ($code)',
      };

  static String _storeMessage(FirebaseException e) => switch (e.code) {
        'permission-denied' => 'Ditolak oleh Firestore. Cek Security Rules (lihat CLOUD_SETUP.md).',
        'unavailable' => 'Tidak ada internet. Data aman di perangkat dan akan dikirim nanti.',
        'not-found' || 'failed-precondition' => 'Database Firestore belum dibuat, atau butuh index: ${e.message}',
        _ => 'Sinkronisasi gagal (${e.code})',
      };
}
