import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

class CouponModel extends Equatable {
  final String id;
  final String code;
  final String description;
  final String discountType;
  final double discountValue;
  final double? maxDiscountAmount;
  final double minOrderValue;

  /// Set when the coupon is one restaurant's own offer; null for a platform coupon.
  final String? restaurantId;

  /// That restaurant's name and photo; only #121 (Offers) sends them.
  final String? restaurantName;
  final String? restaurantImageUrl;

  const CouponModel({
    required this.id,
    required this.code,
    required this.description,
    required this.discountType,
    required this.discountValue,
    this.maxDiscountAmount,
    required this.minOrderValue,
    this.restaurantId,
    this.restaurantName,
    this.restaurantImageUrl,
  });

  factory CouponModel.fromJson(Map<String, dynamic> json) {
    final restaurant = json['restaurant'] as Map<String, dynamic>?;
    return CouponModel(
      id: json['id'] as String,
      code: json['code'] as String,
      description: json['description'] as String? ?? '',
      discountType: json['discount_type'] as String? ?? 'flat',
      discountValue: _parseDecimal(json['discount_value']),
      maxDiscountAmount: json['max_discount_amount'] != null
          ? _parseDecimal(json['max_discount_amount'])
          : null,
      minOrderValue: _parseDecimal(json['min_order_value']),
      restaurantId: json['restaurant_id'] as String?,
      restaurantName: restaurant?['name'] as String?,
      restaurantImageUrl: restaurant?['image_url'] as String?,
    );
  }

  bool get isRestaurantOffer => restaurantId != null;

  /// How much more the cart needs before this coupon can apply (0 when it already
  /// qualifies). A display hint only; #54 is the real check.
  double shortfall(double subtotal) =>
      subtotal >= minOrderValue ? 0 : minOrderValue - subtotal;

  /// e.g. "50% off, up to ₹100" or "₹40 off"
  String get discountLabel {
    if (discountType == 'percentage') {
      final capped = maxDiscountAmount != null
          ? ' up to ₹${maxDiscountAmount!.toStringAsFixed(0)}'
          : '';
      return '${discountValue.toStringAsFixed(0)}% off$capped';
    }
    return '₹${discountValue.toStringAsFixed(0)} off';
  }

  @override
  List<Object?> get props => [
    id,
    code,
    description,
    discountType,
    discountValue,
    maxDiscountAmount,
    minOrderValue,
    restaurantId,
    restaurantName,
    restaurantImageUrl,
  ];
}

class CouponValidationResult extends Equatable {
  final CouponModel coupon;
  final double discountAmount;

  const CouponValidationResult({
    required this.coupon,
    required this.discountAmount,
  });

  factory CouponValidationResult.fromJson(Map<String, dynamic> json) =>
      CouponValidationResult(
        coupon: CouponModel.fromJson(json['coupon'] as Map<String, dynamic>),
        discountAmount: _parseDecimal(json['discount_amount']),
      );

  @override
  List<Object?> get props => [coupon, discountAmount];
}
