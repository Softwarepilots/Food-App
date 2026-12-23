import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/earnings_model.dart';

/// The periods #98 accepts; the exact strings the server expects.
enum EarningsPeriod {
  today('today', 'Today'),
  week('week', 'This Week'),
  month('month', 'This Month');

  const EarningsPeriod(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

class EarningsRemoteDataSource {
  EarningsRemoteDataSource(this._dio);

  final Dio _dio;

  /// #98 GET /restaurants/{id}/earnings/?period= → payout for the period plus a 7-day
  /// trend. Computed by the server from delivered orders (never client-side).
  Future<EarningsModel> getEarnings(String restaurantId, EarningsPeriod period) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantEarnings(restaurantId),
      queryParameters: {'period': period.apiValue},
    );
    return EarningsModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
