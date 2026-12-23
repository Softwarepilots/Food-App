import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/notification_model.dart';

/// In-app notifications (#94-#97). The server writes them (new order, cancelled, rider
/// picked up / delivered, approvals, welcome); the app only reads them and marks them read.
class NotificationRemoteDataSource {
  NotificationRemoteDataSource(this._dio);

  final Dio _dio;

  /// #94 GET /notifications/ → newest first, paged.
  Future<PaginatedResult<NotificationModel>> getNotifications({int page = 1}) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.notifications,
      queryParameters: {'page': page},
    );
    final items = (res.data!['data'] as List<dynamic>)
        .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = res.data!['meta'] as Map<String, dynamic>?;
    return PaginatedResult(
      items: items,
      meta: ApiMeta(
        count: meta?['count'] as int? ?? items.length,
        next: meta?['next'] as String?,
        previous: meta?['previous'] as String?,
      ),
    );
  });

  /// #95 GET /notifications/unread-count/ → `{ count }` (the bell badge).
  Future<int> getUnreadCount() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.notificationsUnreadCount);
    return (res.data!['data'] as Map<String, dynamic>)['count'] as int? ?? 0;
  });

  /// #96 POST /notifications/{id}/read/ → the updated notification.
  Future<NotificationModel> markRead(String id) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(ApiEndpoints.readNotification(id));
    return NotificationModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #97 POST /notifications/read-all/ → `{ updated }`.
  Future<void> markAllRead() => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(ApiEndpoints.readAllNotifications);
  });
}
