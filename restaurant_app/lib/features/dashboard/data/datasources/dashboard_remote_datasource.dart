import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/dashboard_model.dart';

class DashboardRemoteDataSource {
  DashboardRemoteDataSource(this._dio);

  final Dio _dio;

  /// #33 GET /restaurants/{id}/dashboard/ → today's figures (Asia/Kolkata day).
  /// The server reads the `restaurant_today_stats` view (`restaurants` + today's `orders`)
  /// for the owner's own restaurant only; another owner's id gives 404.
  Future<DashboardModel> getDashboard(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.restaurantDashboard(restaurantId));
    return DashboardModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
