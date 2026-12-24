import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/coupon_model.dart';

/// The owner's own offers: restaurant-scoped coupons (#99-#101). Admin (platform) coupons
/// are not listed here; they live in the admin app.
class OfferRemoteDataSource {
  OfferRemoteDataSource(this._dio);

  final Dio _dio;

  /// #99 GET /restaurants/{id}/coupons/ → every offer of the restaurant, active or not,
  /// newest first.
  Future<List<CouponModel>> getCoupons(String restaurantId) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.restaurantCoupons(restaurantId),
        );
        return (res.data!['data'] as List<dynamic>)
            .map((e) => CouponModel.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// #100 POST /restaurants/{id}/coupons/ → the new offer (201). A taken code or a
  /// percentage over 100 comes back as `validation_error` with field details.
  Future<CouponModel> createCoupon(String restaurantId, CouponDraft draft) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.restaurantCoupons(restaurantId),
          data: draft.toJson(),
        );
        return CouponModel.fromJson(res.data!['data'] as Map<String, dynamic>);
      });

  /// #101 PATCH /restaurants/{id}/coupons/{couponId}/ `{ is_active }` → the updated offer.
  Future<CouponModel> setActive(
    String restaurantId,
    String couponId, {
    required bool isActive,
  }) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.restaurantCoupon(restaurantId, couponId),
      data: {'is_active': isActive},
    );
    return CouponModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });
}
