import '../../data/models/coupon_model.dart';

abstract class CouponRepository {
  Future<List<CouponModel>> getCoupons({String? restaurantId});

  Future<CouponValidationResult> validate({
    required String code,
    required double subtotal,
    String? restaurantId,
  });
}
