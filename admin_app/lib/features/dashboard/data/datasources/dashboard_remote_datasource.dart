import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/dashboard_stats_model.dart';

class DashboardRemoteDataSource {
  DashboardRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static DashboardStatsModel _parse(Map<String, dynamic> body) =>
      DashboardStatsModel.fromJson(body['data'] as Map<String, dynamic>);

  /// The last #44 reply; null when nothing is saved.
  DashboardStatsModel? cachedStats() =>
      _cache.read(ApiEndpoints.dashboardStats, _parse);

  /// The saved copy lives in the browser's localStorage, so owners' phone numbers are
  /// left out of it (the Top Partners table shows them once the fresh reply lands).
  static Map<String, dynamic> _withoutPhones(Map<String, dynamic> body) {
    final data = Map<String, dynamic>.of(body['data'] as Map<String, dynamic>);
    final top = data['top_restaurants'];
    if (top is List) {
      data['top_restaurants'] = [
        for (final r in top)
          if (r is Map<String, dynamic>)
            (Map<String, dynamic>.of(r)..remove('owner_phone'))
          else
            r,
      ];
    }
    return {...body, 'data': data};
  }

  /// #44 GET /dashboard/stats/ → `{ users, restaurants, orders, delivery }` (16 figures).
  Future<DashboardStatsModel> getStats() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.dashboardStats,
    );
    _cache.write(ApiEndpoints.dashboardStats, _withoutPhones(res.data!));
    return _parse(res.data!);
  });
}
