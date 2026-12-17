import '../../data/models/coupon_model.dart';

abstract class CouponRepository {
  Future<List<CouponModel>> getActiveCoupons();

  Future<CouponValidationResult> validateCoupon({
    required String code,
    required double subtotal,
  });
}
