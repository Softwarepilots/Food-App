import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

double? _parseNullableDecimal(dynamic value) =>
    value == null ? null : _parseDecimal(value);

DateTime? _parseDate(dynamic value) =>
    value is String ? DateTime.tryParse(value) : null;

/// The two discount kinds; [apiValue] is the exact `discount_type` string.
enum DiscountType {
  percentage('percentage', 'Percentage Discount'),
  flat('flat', 'Flat Discount');

  const DiscountType(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static DiscountType fromApi(String? value) =>
      value == 'flat' ? DiscountType.flat : DiscountType.percentage;
}

/// A restaurant offer: a coupon (#99-#101) with `restaurant_id` set, so it is only
/// accepted on this restaurant's orders. Money comes as decimal strings.
class CouponModel extends Equatable {
  final String id;
  final String code;
  final String? description;
  final DiscountType discountType;
  final double discountValue;

  /// Caps a percentage discount; null = no cap.
  final double? maxDiscountAmount;
  final double minOrderValue;
  final int? usageLimit;
  final int timesUsed;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool isActive;
  final DateTime? createdAt;
  final String? restaurantId;

  const CouponModel({
    required this.id,
    required this.code,
    this.description,
    required this.discountType,
    required this.discountValue,
    this.maxDiscountAmount,
    required this.minOrderValue,
    this.usageLimit,
    this.timesUsed = 0,
    this.validFrom,
    this.validUntil,
    required this.isActive,
    this.createdAt,
    this.restaurantId,
  });

  factory CouponModel.fromJson(Map<String, dynamic> json) => CouponModel(
    id: json['id'] as String,
    code: json['code'] as String? ?? '',
    description: json['description'] as String?,
    discountType: DiscountType.fromApi(json['discount_type'] as String?),
    discountValue: _parseDecimal(json['discount_value']),
    maxDiscountAmount: _parseNullableDecimal(json['max_discount_amount']),
    minOrderValue: _parseDecimal(json['min_order_value']),
    usageLimit: json['usage_limit'] as int?,
    timesUsed: json['times_used'] as int? ?? 0,
    validFrom: _parseDate(json['valid_from']),
    validUntil: _parseDate(json['valid_until']),
    isActive: json['is_active'] as bool? ?? false,
    createdAt: _parseDate(json['created_at']),
    restaurantId: json['restaurant_id'] as String?,
  );

  /// Past its end date: customers can't use it even while switched on.
  bool isExpired(DateTime now) =>
      validUntil != null && validUntil!.isBefore(now);

  CouponModel copyWith({bool? isActive}) => CouponModel(
    id: id,
    code: code,
    description: description,
    discountType: discountType,
    discountValue: discountValue,
    maxDiscountAmount: maxDiscountAmount,
    minOrderValue: minOrderValue,
    usageLimit: usageLimit,
    timesUsed: timesUsed,
    validFrom: validFrom,
    validUntil: validUntil,
    isActive: isActive ?? this.isActive,
    createdAt: createdAt,
    restaurantId: restaurantId,
  );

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
    restaurantId,
  ];
}

/// What Create Offer sends to #100. Amounts are sent as 2-decimal strings (the columns are
/// numeric(10,2)) so doubles never add noise.
class CouponDraft extends Equatable {
  final String code;
  final String? description;
  final DiscountType discountType;
  final double discountValue;
  final double? maxDiscountAmount;
  final double minOrderValue;

  /// The last day the offer works (a calendar date; the whole day counts).
  final DateTime? validUntilDate;

  const CouponDraft({
    required this.code,
    this.description,
    required this.discountType,
    required this.discountValue,
    this.maxDiscountAmount,
    this.minOrderValue = 0,
    this.validUntilDate,
  });

  /// The end of [validUntilDate] in India time (Garuda only runs in Karaikal), so "valid
  /// till 31 Dec" lasts the whole of 31 Dec whatever the phone's time zone is.
  static String endOfDayIst(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}T23:59:59+05:30';
  }

  Map<String, dynamic> toJson() => {
    'code': code,
    if (description != null && description!.isNotEmpty)
      'description': description,
    'discount_type': discountType.apiValue,
    'discount_value': discountValue.toStringAsFixed(2),
    // A cap only means something on a percentage discount.
    if (discountType == DiscountType.percentage && maxDiscountAmount != null)
      'max_discount_amount': maxDiscountAmount!.toStringAsFixed(2),
    'min_order_value': minOrderValue.toStringAsFixed(2),
    if (validUntilDate != null) 'valid_until': endOfDayIst(validUntilDate!),
  };

  @override
  List<Object?> get props => [
    code,
    description,
    discountType,
    discountValue,
    maxDiscountAmount,
    minOrderValue,
    validUntilDate,
  ];
}
