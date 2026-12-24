import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/analytics_model.dart';

/// The windows #102 accepts; [apiValue] is the exact `range` string.
enum AnalyticsRange {
  week('7d', '7 Days'),
  month('30d', '30 Days'),
  quarter('90d', '3 Months');

  const AnalyticsRange(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

class AnalyticsRemoteDataSource {
  AnalyticsRemoteDataSource(this._dio);

  final Dio _dio;

  /// #102 GET /restaurants/{id}/analytics/?range= → totals, change vs the previous window
  /// and the bars. All computed by the server from delivered orders.
  Future<AnalyticsModel> getAnalytics(
    String restaurantId,
    AnalyticsRange range,
  ) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantAnalytics(restaurantId),
      queryParameters: {'range': range.apiValue},
    );
    return AnalyticsModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
