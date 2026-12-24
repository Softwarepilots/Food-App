import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/api_cache.dart';
import '../storage/secure_storage_service.dart';

final secureStorageServiceProvider = Provider<SecureStorageService>((ref) {
  return SecureStorageService(cache: ref.watch(apiCacheProvider));
});
