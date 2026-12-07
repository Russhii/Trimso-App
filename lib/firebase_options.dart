import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBRW_VW_TJE-da64qRsRyeWCo_Sp_rnFEI',
    appId: '1:294768462523:web:999eb582b4e4d542f7b79e',
    messagingSenderId: '294768462523',
    projectId: 'barber-app-d342a',
    authDomain: 'barber-app-d342a.firebaseapp.com',
    storageBucket: 'barber-app-d342a.firebasestorage.app',
    measurementId: 'G-CKWKZBE8Y9',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAjz39I37hd2OIpbh8qX55hDD_KTVmi0X0',
    appId: '1:294768462523:android:8bc190deba2d49ccf7b79e',
    messagingSenderId: '294768462523',
    projectId: 'barber-app-d342a',
    storageBucket: 'barber-app-d342a.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAeqzdyl112JBdWeaeImFp3wx2p2UyrYcc',
    appId: '1:294768462523:ios:dd6b265a76baab8df7b79e',
    messagingSenderId: '294768462523',
    projectId: 'barber-app-d342a',
    storageBucket: 'barber-app-d342a.firebasestorage.app',
    androidClientId:
        '294768462523-5rqog6m47niq6u0d5qgs74gvsvivgbah.apps.googleusercontent.com',
    iosBundleId: 'com.example.test1',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyAeqzdyl112JBdWeaeImFp3wx2p2UyrYcc',
    appId: '1:294768462523:ios:dd6b265a76baab8df7b79e',
    messagingSenderId: '294768462523',
    projectId: 'barber-app-d342a',
    storageBucket: 'barber-app-d342a.firebasestorage.app',
    androidClientId:
        '294768462523-5rqog6m47niq6u0d5qgs74gvsvivgbah.apps.googleusercontent.com',
    iosBundleId: 'com.example.test1',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBRW_VW_TJE-da64qRsRyeWCo_Sp_rnFEI',
    appId: '1:294768462523:web:a90a63361a80674af7b79e',
    messagingSenderId: '294768462523',
    projectId: 'barber-app-d342a',
    authDomain: 'barber-app-d342a.firebaseapp.com',
    storageBucket: 'barber-app-d342a.firebasestorage.app',
    measurementId: 'G-5ZTEKPC3YF',
  );
}
