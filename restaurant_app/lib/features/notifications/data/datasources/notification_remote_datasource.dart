import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/notification_model.dart';

/// In-app notifications (#94-#97). The server writes them (new order, cancelled, rider
/// picked up / delivered, approvals, welcome); the app only reads them and marks them read.
class NotificationRemoteDataSource {
  NotificationRemoteDataSource(this._dio, {ApiCache? cache}) : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static PaginatedResult<NotificationModel> _parsePage(Map<String, dynamic> body) {
    final items = (body['data'] as List<dynamic>)
        .map((e) => NotificationModel.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = body['meta'] as Map<String, dynamic>?;
    return PaginatedResult(
      items: items,
      meta: ApiMeta(
        count: meta?['count'] as int? ?? items.length,
        next: meta?['next'] as String?,
        previous: meta?['previous'] as String?,
      ),
    );
  }

  static int _parseCount(Map<String, dynamic> body) => (body['data'] as Map<String, dynamic>)['count'] as int? ?? 0;

  /// The last first page of #94; null when nothing is saved.
  PaginatedResult<NotificationModel>? cachedNotifications() => _cache.read(ApiEndpoints.notifications, _parsePage);

  /// The last #95 count; null when nothing is saved.
  int? cachedUnreadCount() => _cache.read(ApiEndpoints.notificationsUnreadCount, _parseCount);

  /// #94 GET /notifications/ → newest first, paged.
  Future<PaginatedResult<NotificationModel>> getNotifications({int page = 1}) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.notifications,
      queryParameters: {'page': page},
    );
    if (page == 1) _cache.write(ApiEndpoints.notifications, res.data);
    return _parsePage(res.data!);
  });

  /// #95 GET /notifications/unread-count/ → `{ count }` (the bell badge).
  Future<int> getUnreadCount() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.notificationsUnreadCount);
    _cache.write(ApiEndpoints.notificationsUnreadCount, res.data);
    return _parseCount(res.data!);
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
