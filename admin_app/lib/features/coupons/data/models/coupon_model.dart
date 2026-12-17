import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

double? _parseNullableDecimal(dynamic value) {
  if (value == null) return null;
  return _parseDecimal(value);
}

/// `Coupon` in docs/api-db/README.md section 2.10.
class CouponModel extends Equatable {
  final String id;
  final String code;
  final String? description;
  final String discountType; // 'percentage' | 'flat'
  final double discountValue;
  final double? maxDiscountAmount;
  final double minOrderValue;
  final int? usageLimit;
  final int timesUsed;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool isActive;
  final DateTime createdAt;

  const CouponModel({
    required this.id,
    required this.code,
    required this.description,
    required this.discountType,
    required this.discountValue,
    required this.maxDiscountAmount,
    required this.minOrderValue,
    required this.usageLimit,
    required this.timesUsed,
    required this.validFrom,
    required this.validUntil,
    required this.isActive,
    required this.createdAt,
  });

  factory CouponModel.fromJson(Map<String, dynamic> json) => CouponModel(
    id: json['id'] as String,
    code: json['code'] as String? ?? '',
    description: json['description'] as String?,
    discountType: json['discount_type'] as String? ?? 'percentage',
    discountValue: _parseDecimal(json['discount_value']),
    maxDiscountAmount: _parseNullableDecimal(json['max_discount_amount']),
    minOrderValue: _parseDecimal(json['min_order_value']),
    usageLimit: json['usage_limit'] as int?,
    timesUsed: json['times_used'] as int? ?? 0,
    validFrom: json['valid_from'] == null
        ? null
        : DateTime.parse(json['valid_from'] as String),
    validUntil: json['valid_until'] == null
        ? null
        : DateTime.parse(json['valid_until'] as String),
    isActive: json['is_active'] as bool? ?? true,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  bool get isPercentage => discountType == 'percentage';

  @override
  List<Object?> get props => [
    id,
    code,
    description,
    discountType,
    discountValue,
    maxDiscountAmount,
    minOrderValue,
    usageLimit,
    timesUsed,
    validFrom,
    validUntil,
    isActive,
    createdAt,
  ];
}
