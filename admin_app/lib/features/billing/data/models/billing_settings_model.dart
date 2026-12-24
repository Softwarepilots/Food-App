import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

/// One delivery fee step: orders up to [maxDistanceKm] (estimated road distance) pay [fee],
/// which already includes the service GST.
class DeliverySlabModel extends Equatable {
  final double maxDistanceKm;
  final double fee;

  const DeliverySlabModel({required this.maxDistanceKm, required this.fee});

  factory DeliverySlabModel.fromJson(Map<String, dynamic> json) =>
      DeliverySlabModel(
        maxDistanceKm: _parseDecimal(json['max_distance_km']),
        fee: _parseDecimal(json['fee']),
      );

  Map<String, dynamic> toJson() => {
    'max_distance_km': maxDistanceKm,
    'fee': fee,
  };

  @override
  List<Object?> get props => [maxDistanceKm, fee];
}

/// #108 / #109 billing settings: the single rates row plus the delivery slabs.
class BillingSettingsModel extends Equatable {
  /// Most slabs #109 accepts.
  static const int maxSlabs = 10;

  final double minimumOrder;
  final double foodGstPercent;
  final double serviceGstPercent;
  final double riderBasePay;
  final double riderBaseDistanceKm;
  final double riderPerKm;

  /// Cash a rider may hold from COD orders before #41 refuses another cash order (0–50,000).
  final double riderCashLimit;
  final List<DeliverySlabModel> slabs;
  final DateTime? updatedAt;

  const BillingSettingsModel({
    required this.minimumOrder,
    required this.foodGstPercent,
    required this.serviceGstPercent,
    required this.riderBasePay,
    required this.riderBaseDistanceKm,
    required this.riderPerKm,
    required this.riderCashLimit,
    required this.slabs,
    this.updatedAt,
  });

  factory BillingSettingsModel.fromJson(Map<String, dynamic> json) =>
      BillingSettingsModel(
        minimumOrder: _parseDecimal(json['minimum_order']),
        foodGstPercent: _parseDecimal(json['food_gst_percent']),
        serviceGstPercent: _parseDecimal(json['service_gst_percent']),
        riderBasePay: _parseDecimal(json['rider_base_pay']),
        riderBaseDistanceKm: _parseDecimal(json['rider_base_distance_km']),
        riderPerKm: _parseDecimal(json['rider_per_km']),
        // 2000 is migration 0012's default, used until the API sends the field.
        riderCashLimit: _parseDecimal(json['rider_cash_limit'], fallback: 2000),
        slabs: (json['slabs'] as List<dynamic>? ?? [])
            .map((e) => DeliverySlabModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        updatedAt: json['updated_at'] == null
            ? null
            : DateTime.tryParse(json['updated_at'].toString()),
      );

  /// #109 body: same shape as #108 without `updated_at`.
  Map<String, dynamic> toJson() => {
    'minimum_order': minimumOrder,
    'food_gst_percent': foodGstPercent,
    'service_gst_percent': serviceGstPercent,
    'rider_base_pay': riderBasePay,
    'rider_base_distance_km': riderBaseDistanceKm,
    'rider_per_km': riderPerKm,
    'rider_cash_limit': riderCashLimit,
    'slabs': [for (final s in slabs) s.toJson()],
  };

  /// Mirrors #109's server checks so the admin sees mistakes before saving. `null` means the
  /// field wasn't a number. Keys are the API's field names, so client and server errors render
  /// the same way; slab problems all go under `slabs`.
  static Map<String, List<String>> validate({
    required double? minimumOrder,
    required double? foodGstPercent,
    required double? serviceGstPercent,
    required double? riderBasePay,
    required double? riderBaseDistanceKm,
    required double? riderPerKm,
    required double? riderCashLimit,
    required List<(double?, double?)> slabs,
  }) {
    final errors = <String, List<String>>{};
    void add(String field, String message) =>
        errors.putIfAbsent(field, () => []).add(message);

    void range(String field, double? value, double min, double? max) {
      if (value == null) {
        add(field, 'Enter a number.');
      } else if (value < min || (max != null && value > max)) {
        add(
          field,
          max == null
              ? 'Can\'t be negative.'
              : 'Must be between ${_n(min)} and ${_n(max)}.',
        );
      }
    }

    range('minimum_order', minimumOrder, 0, 5000);
    range('food_gst_percent', foodGstPercent, 0, 28);
    range('service_gst_percent', serviceGstPercent, 0, 28);
    range('rider_base_pay', riderBasePay, 0, null);
    range('rider_base_distance_km', riderBaseDistanceKm, 0, null);
    range('rider_per_km', riderPerKm, 0, null);
    range('rider_cash_limit', riderCashLimit, 0, 50000);

    if (slabs.isEmpty) add('slabs', 'Add at least one delivery slab.');
    if (slabs.length > maxSlabs) {
      add('slabs', 'At most $maxSlabs delivery slabs.');
    }
    for (var i = 0; i < slabs.length; i++) {
      final (km, fee) = slabs[i];
      final row = 'Row ${i + 1}';
      if (km == null || km < 0.5 || km > 50) {
        add('slabs', '$row: distance must be between 0.5 and 50 km.');
      }
      if (fee == null || fee < 0) add('slabs', '$row: fee must be ₹0 or more.');
      if (i == 0) continue;
      final (prevKm, prevFee) = slabs[i - 1];
      if (km != null && prevKm != null && km <= prevKm) {
        add('slabs', '$row: distance must be more than the row above.');
      }
      if (fee != null && prevFee != null && fee < prevFee) {
        add('slabs', '$row: fee can\'t be less than the row above.');
      }
    }
    return errors;
  }

  static String _n(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  List<Object?> get props => [
    minimumOrder,
    foodGstPercent,
    serviceGstPercent,
    riderBasePay,
    riderBaseDistanceKm,
    riderPerKm,
    riderCashLimit,
    slabs,
    updatedAt,
  ];
}
