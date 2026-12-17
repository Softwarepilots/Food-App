import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/coupon_model.dart';

class CouponAdminRemoteDataSource {
  CouponAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #55 GET /coupons/admin/all/ → every coupon, newest first.
  Future<PaginatedResult<CouponModel>> getCoupons() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.adminCoupons);
    final body = res.data!;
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
