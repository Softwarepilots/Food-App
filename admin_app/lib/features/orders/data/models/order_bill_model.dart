import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

/// The frozen `Bill` an order was priced with (#24). `null` on orders placed before the
/// GST + distance-slab billing existed.
class OrderBillModel extends Equatable {
  final double? distanceKm;
  final double itemTotal;
  final double packingCharge;
  final double restaurantDiscount;
  final double foodTaxable;
  final double foodGst;
  final double foodCgst;
  final double foodSgst;
  final double foodGstPercent;

  /// The slab fee incl. GST: what the customer saw as "Delivery fee".
  final double deliveryFeeTotal;
  final double deliveryFee;
  final double deliveryGst;
  final double deliveryCgst;
  final double deliverySgst;
  final double serviceGstPercent;

  /// Migration 0018, GST included (0 on older bills); feesGst is the GST inside both.
  final double platformFee;
  final double smallOrderFee;
  final double feesGst;
  final double platformDiscount;
  final String? couponCode;
  final double total;
  final double roundOff;
  final double payable;

  const OrderBillModel({
    this.distanceKm,
    required this.itemTotal,
    required this.packingCharge,
    required this.restaurantDiscount,
    required this.foodTaxable,
    required this.foodGst,
    required this.foodCgst,
    required this.foodSgst,
    required this.foodGstPercent,
    required this.deliveryFeeTotal,
    required this.deliveryFee,
    required this.deliveryGst,
    required this.deliveryCgst,
    required this.deliverySgst,
    required this.serviceGstPercent,
    this.platformFee = 0,
    this.smallOrderFee = 0,
    this.feesGst = 0,
    required this.platformDiscount,
    this.couponCode,
    required this.total,
    required this.roundOff,
    required this.payable,
  });

  factory OrderBillModel.fromJson(Map<String, dynamic> json) => OrderBillModel(
    distanceKm: json['distance_km'] == null
        ? null
        : _parseDecimal(json['distance_km']),
    itemTotal: _parseDecimal(json['item_total']),
    packingCharge: _parseDecimal(json['packing_charge']),
    restaurantDiscount: _parseDecimal(json['restaurant_discount']),
    foodTaxable: _parseDecimal(json['food_taxable']),
    foodGst: _parseDecimal(json['food_gst']),
    foodCgst: _parseDecimal(json['food_cgst']),
    foodSgst: _parseDecimal(json['food_sgst']),
    foodGstPercent: _parseDecimal(json['food_gst_percent']),
    deliveryFeeTotal: _parseDecimal(json['delivery_fee_total']),
    deliveryFee: _parseDecimal(json['delivery_fee']),
    deliveryGst: _parseDecimal(json['delivery_gst']),
    deliveryCgst: _parseDecimal(json['delivery_cgst']),
    deliverySgst: _parseDecimal(json['delivery_sgst']),
    serviceGstPercent: _parseDecimal(json['service_gst_percent']),
    platformFee: _parseDecimal(json['platform_fee']),
    smallOrderFee: _parseDecimal(json['small_order_fee']),
    feesGst: _parseDecimal(json['fees_gst']),
    platformDiscount: _parseDecimal(json['platform_discount']),
    couponCode: json['coupon_code'] as String?,
    total: _parseDecimal(json['total']),
    roundOff: _parseDecimal(json['round_off']),
    payable: _parseDecimal(json['payable']),
  );

  @override
  List<Object?> get props => [
    distanceKm,
    itemTotal,
    packingCharge,
    restaurantDiscount,
    foodTaxable,
    foodGst,
    foodCgst,
    foodSgst,
    foodGstPercent,
    deliveryFeeTotal,
    deliveryFee,
    deliveryGst,
    deliveryCgst,
    deliverySgst,
    serviceGstPercent,
    platformFee,
    smallOrderFee,
    feesGst,
    platformDiscount,
    couponCode,
    total,
    roundOff,
    payable,
  ];
}
