import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/shift_model.dart';

/// Gigs P1-P4. The server keeps `booked_count` (a DB trigger); the app never sends it.
class ShiftRemoteDataSource {
  ShiftRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  /// The last P1 / P2 lists; null when nothing is saved.
  List<ShiftModel>? cachedUpcomingShifts() =>
      _cache.read(ApiEndpoints.shifts, (body) => _list(body['data']));
  List<ShiftModel>? cachedMyShifts() =>
      _cache.read(ApiEndpoints.myShifts, (body) => _list(body['data']));

  /// P1 GET /delivery/shifts/ → slots that haven't ended, soonest first.
  // ponytail: one page of 100 (the API max); page through if there are ever more slots.
  Future<PaginatedResult<ShiftModel>> getUpcomingShifts() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.shifts,
      queryParameters: {'page_size': 100},
    );
    _cache.write(ApiEndpoints.shifts, res.data);
    final items = _list(res.data!['data']);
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

  /// P2 GET /delivery/shifts/mine/ → the rider's upcoming booked slots.
  Future<PaginatedResult<ShiftModel>> getMyShifts() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.myShifts);
    _cache.write(ApiEndpoints.myShifts, res.data);
    return PaginatedResult.single(_list(res.data!['data']));
  });

  /// P3 POST /delivery/shifts/{id}/book/ → the slot. Full or already booked → 409.
  Future<ShiftModel> bookShift(String shiftId) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.bookShift(shiftId),
    );
    return ShiftModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// P4 POST /delivery/shifts/{id}/cancel/ → the slot with the place freed.
  Future<ShiftModel> cancelShift(String shiftId) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.cancelShift(shiftId),
    );
    return ShiftModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  static List<ShiftModel> _list(dynamic data) => (data as List<dynamic>)
      .map((json) => ShiftModel.fromJson(json as Map<String, dynamic>))
      .toList();
}
