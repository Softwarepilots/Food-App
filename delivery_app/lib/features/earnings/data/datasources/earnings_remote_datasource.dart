import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/earnings_model.dart';

/// The periods #93 accepts; the exact strings the server expects.
enum EarningsPeriod {
  today('today', 'Today'),
  week('week', 'This Week'),
  month('month', 'This Month');

  const EarningsPeriod(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

class EarningsRemoteDataSource {
  EarningsRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static String _key(EarningsPeriod period) =>
      '${ApiEndpoints.myEarnings}?period=${period.apiValue}';

  static EarningsModel _parse(Map<String, dynamic> body) =>
      EarningsModel.fromJson(body['data'] as Map<String, dynamic>);

  /// The last #93 reply for [period]; null when nothing is saved.
  EarningsModel? cachedEarnings(EarningsPeriod period) =>
      _cache.read(_key(period), _parse);

  /// #93 GET /delivery/partners/me/earnings/?period= → totals for the period plus a
  /// 7-day trend. Computed by the server from delivered orders (never client-side).
  Future<EarningsModel> getEarnings(EarningsPeriod period) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.myEarnings,
      queryParameters: {'period': period.apiValue},
    );
    _cache.write(_key(period), res.data);
    return _parse(res.data!);
  });
}
