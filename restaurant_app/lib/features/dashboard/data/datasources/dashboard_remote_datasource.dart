import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/dashboard_model.dart';

class DashboardRemoteDataSource {
  DashboardRemoteDataSource(this._dio, {ApiCache? cache}) : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static DashboardModel _parse(Map<String, dynamic> body) => DashboardModel.fromJson(body['data'] as Map<String, dynamic>);

  /// The last #33 reply for [restaurantId]; null when nothing is saved.
  DashboardModel? cachedDashboard(String restaurantId) => _cache.read(ApiEndpoints.restaurantDashboard(restaurantId), _parse);

  /// #33 GET /restaurants/{id}/dashboard/ → today's figures (Asia/Kolkata day).
  /// The server reads the `restaurant_today_stats` view (`restaurants` + today's `orders`)
  /// for the owner's own restaurant only; another owner's id gives 404.
  Future<DashboardModel> getDashboard(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.restaurantDashboard(restaurantId));
    _cache.write(ApiEndpoints.restaurantDashboard(restaurantId), res.data);
    return _parse(res.data!);
  });
}
