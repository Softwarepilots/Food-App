import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/storage/api_cache.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Garuda Partner logs in with Firebase Phone Auth (see FirebasePhoneAuthDataSource).
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Opened before the first frame so screens can show their last data straight away.
  final cache = await ApiCache.open();
  runApp(
    ProviderScope(
      overrides: [apiCacheProvider.overrideWithValue(cache)],
      child: const GarudaPartnerApp(),
    ),
  );
}
