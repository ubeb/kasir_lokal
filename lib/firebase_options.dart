// Firebase settings for KasirLokal.
//
// Project: digital-wardrobe-9e8c9 (number 235077277901)
// Registered app: Android "KasirLokal (android)", package id.aitron.kasir_lokal
//
// Only Android is registered. On other platforms this throws
// UnsupportedError, which CloudSync treats as "Firebase belum diatur",
// so the app keeps running offline there. To add Windows, iOS or macOS
// later, register the app in the Firebase Console (or run
// `flutterfire configure`) and add its options below.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Firebase belum diatur untuk web.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError('Firebase belum diatur untuk platform ini. Jalankan: flutterfire configure');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBk6cF42Hh91IoRaiQn6bawhGQClqK_RuU',
    appId: '1:235077277901:android:4588414019c0c479533184',
    messagingSenderId: '235077277901',
    projectId: 'digital-wardrobe-9e8c9',
    storageBucket: 'digital-wardrobe-9e8c9.firebasestorage.app',
  );
}
