import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';

/// Push registration (#123): tells the server which phone to send FCM pushes to. The token
/// comes from Firebase Messaging; signing out deletes it on the phone, so FCM rejects it
/// afterwards and the server stops using it (no call needed here).
class PushDeviceRemoteDataSource {
  PushDeviceRemoteDataSource(this._dio);

  final Dio _dio;

  /// #123 POST /notifications/devices/ `{ token, platform }` → `null`.
  Future<void> register({required String token, required String platform}) =>
      apiCall(() async {
        await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.pushDevices,
          data: {'token': token, 'platform': platform},
        );
      });
}
