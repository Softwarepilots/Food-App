import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/storage/api_cache.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Opened before the first frame so screens can show their last data straight away.
  final cache = await ApiCache.open();
  runApp(
    ProviderScope(
      overrides: [apiCacheProvider.overrideWithValue(cache)],
      child: const GarudaAdminApp(),
    ),
  );
}
