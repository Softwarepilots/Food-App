import '../../data/models/coupon_model.dart';

abstract class CouponRepository {
  Future<List<CouponModel>> getCoupons({String? restaurantId});

  /// #121: every live coupon, for Home → Offers.
  Future<List<CouponModel>> getOffers();

  Future<CouponValidationResult> validate({
    required String code,
    required double subtotal,
    String? restaurantId,
  });
}
