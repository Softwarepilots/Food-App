import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../providers/core_providers.dart';
import 'api_endpoints.dart';
import 'auth_interceptor.dart';

/// The one HTTP client for the whole app. Datasources receive it through their constructor.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: ApiEndpoints.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      storage: ref.watch(secureStorageServiceProvider),
      // Read lazily: authProvider itself depends on this client.
      onSessionExpired: () => ref.read(authProvider.notifier).sessionExpired(),
    ),
  );
  return dio;
});
