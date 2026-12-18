import 'package:dio/dio.dart';

import '../storage/secure_storage_service.dart';
import 'api_endpoints.dart';

/// Adds `Authorization: Bearer <access>` and silently renews an expired access token.
///
/// On a 401 it calls `POST /auth/token/refresh/` once, saves BOTH new tokens (refresh tokens
/// rotate: each works exactly once on the server) and retries the request once. If the
/// refresh fails, storage is cleared and [onSessionExpired] logs the user out.
///
/// [QueuedInterceptor] handles errors one at a time, so when several requests fail with 401
/// together, only the first refreshes; the rest see the new token and just retry. Refreshing
/// twice with the same token would look like token theft to the server and revoke the session.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required Dio dio,
    required SecureStorageService storage,
    required void Function() onSessionExpired,
  }) : _dio = dio,
       _storage = storage,
       _onSessionExpired = onSessionExpired,
       // A bare client (no interceptors) for the refresh call, so it can't loop back here.
       _refreshDio = Dio(dio.options);

  final Dio _dio;
  final Dio _refreshDio;
  final SecureStorageService _storage;
  final void Function() _onSessionExpired;

  static const _retriedKey = 'auth_retried';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!ApiEndpoints.public.contains(options.path)) {
      final token = await _storage.accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final request = err.requestOptions;
    final shouldRefresh =
        err.response?.statusCode == 401 &&
        !ApiEndpoints.public.contains(request.path) &&
        request.extra[_retriedKey] != true;
    if (!shouldRefresh) return handler.next(err);

    final sentToken = (request.headers['Authorization'] as String?)
        ?.replaceFirst('Bearer ', '');
    final currentToken = await _storage.accessToken;

    // Another queued request already refreshed: retry with the new token, don't refresh again.
    final newToken = (currentToken != null && currentToken != sentToken)
        ? currentToken
        : await _refresh();
    if (newToken == null) {
      await _storage.clear();
      _onSessionExpired();
      return handler.next(err);
    }

    try {
      request.headers['Authorization'] = 'Bearer $newToken';
      request.extra[_retriedKey] = true;
      // A multipart body is a one-shot stream: the first attempt consumed it, so send a fresh copy.
      if (request.data is FormData) request.data = (request.data as FormData).clone();
      // Logout's body names the refresh token to revoke, and the refresh above just rotated
      // it. Retrying with the old one would revoke nothing and leave the new token live.
      if (request.path == ApiEndpoints.logout) {
        request.data = {'refresh': await _storage.refreshToken};
      }
      handler.resolve(await _dio.fetch<dynamic>(request));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  /// Returns the new access token, or null if the session can't be renewed.
  Future<String?> _refresh() async {
    final refreshToken = await _storage.refreshToken;
    if (refreshToken == null) return null;
    try {
      final res = await _refreshDio.post<Map<String, dynamic>>(
        ApiEndpoints.tokenRefresh,
        data: {'refresh': refreshToken},
      );
      final data = res.data!['data'] as Map<String, dynamic>;
      final access = data['access'] as String;
      await _storage.saveTokens(
        accessToken: access,
        refreshToken: data['refresh'] as String,
      );
      return access;
    } on DioException {
      return null;
    }
  }
}
