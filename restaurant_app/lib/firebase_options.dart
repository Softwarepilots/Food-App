// Firebase config for Garuda Partner, written by hand in the FlutterFire CLI's format
// (the CLI isn't installed). Values are the project's public client config, the same as
// in android/app/google-services.json; they identify the app and are not secrets.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBQmUEBIJVUCCao57Jz7WQHGmiuYXK_404',
    appId: '1:851275274250:web:cc4f6f39601a100597a7f3',
    messagingSenderId: '851275274250',
    projectId: 'garuda-food-app-3bc01',
    authDomain: 'garuda-food-app-3bc01.firebaseapp.com',
    storageBucket: 'garuda-food-app-3bc01.firebasestorage.app',
  );

  /// The Firebase Android app registered for com.garuda.garuda_partner.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCq4Mpq3EjWhjDxkyyoY0jgIuG6ba3pdR0',
    appId: '1:851275274250:android:3f61bd30efab990197a7f3',
    messagingSenderId: '851275274250',
    projectId: 'garuda-food-app-3bc01',
    storageBucket: 'garuda-food-app-3bc01.firebasestorage.app',
  );

  // ponytail: no Firebase iOS app is registered for com.garuda.garudaPartner yet, so iOS
  // borrows the customer app's iOS registration (and its reCAPTCHA URL scheme in
  // Info.plist). Register the Partner iOS app in the Firebase console and swap these in.
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyC9rACHw7EZ9LIRs8jCdePe7os9ZVxG488',
    appId: '1:851275274250:ios:90b58013e74ccac397a7f3',
    messagingSenderId: '851275274250',
    projectId: 'garuda-food-app-3bc01',
    storageBucket: 'garuda-food-app-3bc01.firebasestorage.app',
    iosBundleId: 'com.foodapp.foodappCustomer',
  );
}
