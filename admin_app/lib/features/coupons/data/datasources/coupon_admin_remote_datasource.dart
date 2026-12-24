import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/coupon_model.dart';

class CouponAdminRemoteDataSource {
  CouponAdminRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static PaginatedResult<CouponModel> _parsePage(Map<String, dynamic> body) {
    final items = (body['data'] as List<dynamic>)
        .map((json) => CouponModel.fromJson(json as Map<String, dynamic>))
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

  /// The last #55 reply; null when nothing is saved.
  PaginatedResult<CouponModel>? cachedCoupons() =>
      _cache.read(ApiEndpoints.adminCoupons, _parsePage);

  /// #55 GET /coupons/admin/all/ → every coupon, newest first.
  Future<PaginatedResult<CouponModel>> getCoupons() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.adminCoupons);
    _cache.write(ApiEndpoints.adminCoupons, res.data);
    return _parsePage(res.data!);
  });

  /// #56 POST /coupons/admin/ → the new coupon.
  Future<CouponModel> create(Map<String, dynamic> body) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.createCoupon,
      data: body,
    );
    return CouponModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #57 PATCH /coupons/admin/{id}/ → the updated coupon. Only sent fields change.
  Future<CouponModel> update(String couponId, Map<String, dynamic> body) =>
      apiCall(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          ApiEndpoints.adminCoupon(couponId),
          data: body,
        );
        return CouponModel.fromJson(res.data!['data'] as Map<String, dynamic>);
      });
}
