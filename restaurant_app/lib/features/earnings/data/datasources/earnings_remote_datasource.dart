import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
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
  EarningsRemoteDataSource(this._dio, {ApiCache? cache}) : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static String _key(String restaurantId, EarningsPeriod period) =>
      '${ApiEndpoints.restaurantEarnings(restaurantId)}?period=${period.apiValue}';

  static EarningsModel _parse(Map<String, dynamic> body) => EarningsModel.fromJson(body['data'] as Map<String, dynamic>);

  /// The last #98 reply for this period; null when nothing is saved.
  EarningsModel? cachedEarnings(String restaurantId, EarningsPeriod period) =>
      _cache.read(_key(restaurantId, period), _parse);

  /// #98 GET /restaurants/{id}/earnings/?period= → payout for the period plus a 7-day
  /// trend. Computed by the server from delivered orders (never client-side).
  Future<EarningsModel> getEarnings(String restaurantId, EarningsPeriod period) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantEarnings(restaurantId),
      queryParameters: {'period': period.apiValue},
    );
    _cache.write(_key(restaurantId, period), res.data);
    return _parse(res.data!);
  });
}
