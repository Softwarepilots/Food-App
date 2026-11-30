import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/dashboard_stats_model.dart';

class DashboardRemoteDataSource {
  DashboardRemoteDataSource(this._dio);

  final Dio _dio;

  /// #44 GET /dashboard/stats/ → `{ users, restaurants, orders, delivery }` (16 figures).
  Future<DashboardStatsModel> getStats() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.dashboardStats,
    );
    return DashboardStatsModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });
}
