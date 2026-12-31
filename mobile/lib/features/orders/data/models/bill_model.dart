import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

/// The server's bill for one order: #107's quote at Checkout, and the frozen `bill`
/// on a placed order (#24-#26; null for orders placed before the slab pricing).
/// Every figure is the server's; the app only displays it.
class BillModel extends Equatable {
  /// Estimated road distance from the restaurant, e.g. 3.4.
  final double distanceKm;
  final double itemTotal;
  final double packingCharge;

  /// The restaurant's own offer, taken off before GST.
  final double restaurantDiscount;
  final double foodTaxable;
  final double foodGst;
  final double foodCgst;
  final double foodSgst;
  final double foodGstPercent;

  /// The slab fee including its GST: what the customer sees as "Delivery fee".
  final double deliveryFeeTotal;
  final double deliveryFee;
  final double deliveryGst;
  final double deliveryCgst;
  final double deliverySgst;
  final double serviceGstPercent;

  /// Garuda's platform fee, GST included (0 on bills from before migration 0018).
  final double platformFee;

  /// The small-order fee, GST included; 0 unless [itemTotal] is below [smallOrderBelow].
  final double smallOrderFee;
  final double smallOrderBelow;

  /// The GST inside both fees.
  final double feesGst;

  /// A Garuda (platform) coupon, taken off after GST.
  final double platformDiscount;
  final String? couponCode;
  final double total;

  /// Paise added or removed to reach a whole rupee (-0.50..+0.49).
  final double roundOff;

  /// What the customer pays: sent back to #24 as `expected_payable`.
  final double payable;

  const BillModel({
    required this.distanceKm,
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
    this.smallOrderBelow = 0,
    this.feesGst = 0,
    required this.platformDiscount,
    this.couponCode,
    required this.total,
    required this.roundOff,
    required this.payable,
  });

  factory BillModel.fromJson(Map<String, dynamic> json) => BillModel(
    distanceKm: _parseDecimal(json['distance_km']),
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
    smallOrderBelow: _parseDecimal(json['small_order_below']),
    feesGst: _parseDecimal(json['fees_gst']),
    platformDiscount: _parseDecimal(json['platform_discount']),
    couponCode: json['coupon_code'] as String?,
    total: _parseDecimal(json['total']),
    roundOff: _parseDecimal(json['round_off']),
    payable: _parseDecimal(json['payable']),
  );

  /// Food GST plus the GST inside the delivery fee: the single "GST" line.
  double get totalGst => foodGst + deliveryGst;

  /// [payable] as the 2-decimal string #24's `expected_payable` takes (never a float).
  String get payableString => payable.toStringAsFixed(2);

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
    smallOrderBelow,
    feesGst,
    platformDiscount,
    couponCode,
    total,
    roundOff,
    payable,
  ];
}
