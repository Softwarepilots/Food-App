import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

/// Bill lines are optional on the phone so an older payload (or a test fixture without
/// them) hides the row instead of showing a made-up ₹0.
double? _parseOptionalDecimal(dynamic value) =>
    value == null ? null : _parseDecimal(value);

DateTime _parseDate(dynamic value) {
  if (value == null) return DateTime.now();
  return DateTime.tryParse(value.toString()) ?? DateTime.now();
}

enum OrderStatus {
  placed,
  accepted,
  preparing,
  readyForPickup,
  outForDelivery,
  delivered,
  cancelled,
}

OrderStatus _parseStatus(String? value) {
  switch (value) {
    case 'accepted':
      return OrderStatus.accepted;
    case 'preparing':
      return OrderStatus.preparing;
    case 'ready_for_pickup':
      return OrderStatus.readyForPickup;
    case 'out_for_delivery':
      return OrderStatus.outForDelivery;
    case 'delivered':
      return OrderStatus.delivered;
    case 'cancelled':
      return OrderStatus.cancelled;
    case 'placed':
    default:
      return OrderStatus.placed;
  }
}

extension OrderStatusX on OrderStatus {
  String get apiValue {
    switch (this) {
      case OrderStatus.placed:
        return 'placed';
      case OrderStatus.accepted:
        return 'accepted';
      case OrderStatus.preparing:
        return 'preparing';
      case OrderStatus.readyForPickup:
        return 'ready_for_pickup';
      case OrderStatus.outForDelivery:
        return 'out_for_delivery';
      case OrderStatus.delivered:
        return 'delivered';
      case OrderStatus.cancelled:
        return 'cancelled';
    }
  }

  String get label {
    switch (this) {
      case OrderStatus.placed:
        return 'New order';
      case OrderStatus.accepted:
        return 'Accepted';
      case OrderStatus.preparing:
        return 'Preparing';
      case OrderStatus.readyForPickup:
        return 'Ready for pickup';
      case OrderStatus.outForDelivery:
        return 'Out for delivery';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  bool get isActive =>
      this != OrderStatus.delivered && this != OrderStatus.cancelled;

  /// The single next status this owner app lets you move to (mirrors the
  /// backend's `ALLOWED_STATUS_TRANSITIONS`) — null when there's no forward
  /// move (delivered/cancelled) or the next step is customer/delivery-partner-driven.
  /// Once an order is ready for pickup, claiming and delivering it belongs to
  /// the delivery partner app, not this one.
  OrderStatus? get nextStep {
    switch (this) {
      case OrderStatus.placed:
        return OrderStatus.accepted;
      case OrderStatus.accepted:
        return OrderStatus.preparing;
      case OrderStatus.preparing:
        return OrderStatus.readyForPickup;
      case OrderStatus.readyForPickup:
      case OrderStatus.outForDelivery:
      case OrderStatus.delivered:
      case OrderStatus.cancelled:
        return null;
    }
  }
}

class OrderItemModel extends Equatable {
  final String foodName;
  final String? variantName;
  final List<String> addonNames;
  final int quantity;

  /// Price of one, as charged (#29 `unit_price`); null if the payload has none.
  final double? unitPrice;
  final double lineTotal;
  final String? notes;

  const OrderItemModel({
    required this.foodName,
    this.variantName,
    this.addonNames = const [],
    required this.quantity,
    this.unitPrice,
    required this.lineTotal,
    this.notes,
  });

  factory OrderItemModel.fromJson(Map<String, dynamic> json) => OrderItemModel(
    foodName: json['food_name'] as String? ?? '',
    variantName: json['variant_name'] as String?,
    addonNames: (json['addon_names'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList(),
    quantity: json['quantity'] as int? ?? 1,
    unitPrice: _parseOptionalDecimal(json['unit_price']),
    lineTotal: _parseDecimal(json['line_total']),
    notes: json['notes'] as String?,
  );

  @override
  List<Object?> get props => [
    foodName,
    variantName,
    addonNames,
    quantity,
    unitPrice,
    lineTotal,
    notes,
  ];
}

/// The frozen bill (#24 `bill`, migration 0011), exactly as the server priced it. Null on
/// orders placed before billing slabs existed, so those keep showing the order columns.
class OrderBillModel extends Equatable {
  final String distanceKm;
  final double itemTotal;
  final double packingCharge;

  /// The restaurant's own offer, taken off before GST (it lowers the payout).
  final double restaurantDiscount;
  final double foodTaxable;
  final double foodGst;
  final double deliveryFeeTotal;
  final double deliveryFee;
  final double deliveryGst;

  /// Garuda's coupon, taken off after GST (Garuda pays it; the payout is unaffected).
  final double platformDiscount;
  final String? couponCode;
  final double total;
  final double roundOff;
  final double payable;

  const OrderBillModel({
    this.distanceKm = '',
    required this.itemTotal,
    this.packingCharge = 0,
    this.restaurantDiscount = 0,
    required this.foodTaxable,
    this.foodGst = 0,
    this.deliveryFeeTotal = 0,
    this.deliveryFee = 0,
    this.deliveryGst = 0,
    this.platformDiscount = 0,
    this.couponCode,
    required this.total,
    this.roundOff = 0,
    required this.payable,
  });

  factory OrderBillModel.fromJson(Map<String, dynamic> json) => OrderBillModel(
    distanceKm: json['distance_km']?.toString() ?? '',
    itemTotal: _parseDecimal(json['item_total']),
    packingCharge: _parseDecimal(json['packing_charge']),
    restaurantDiscount: _parseDecimal(json['restaurant_discount']),
    foodTaxable: _parseDecimal(json['food_taxable']),
    foodGst: _parseDecimal(json['food_gst']),
    deliveryFeeTotal: _parseDecimal(json['delivery_fee_total']),
    deliveryFee: _parseDecimal(json['delivery_fee']),
    deliveryGst: _parseDecimal(json['delivery_gst']),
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
    deliveryFeeTotal,
    deliveryFee,
    deliveryGst,
    platformDiscount,
    couponCode,
    total,
    roundOff,
    payable,
  ];
}

class OrderModel extends Equatable {
  final String id;
  final String orderNumber;
  final List<OrderItemModel> items;
  final String customerName;
  final String customerPhone;
  final String deliveryAddressText;
  final OrderStatus status;
  final String paymentStatus;
  final String paymentMethod;

  /// The server's bill breakdown (#29/#30 `Order`). Shown as sent, never recomputed:
  /// `totalAmount` is the authoritative figure.
  final double? subtotal;
  final double? deliveryFee;
  final double? taxAmount;
  final double? discountAmount;
  final double totalAmount;

  /// Packing charges and the whole-rupee round off (0011); 0 on older orders.
  final double packingCharge;
  final double roundOff;

  /// The frozen bill; null for orders placed before billing slabs.
  final OrderBillModel? bill;

  /// What the restaurant earns from this order, frozen at order time: food value
  /// (items + packing − the restaurant's offer) minus Garuda's commission and the GST on it.
  /// Null for orders placed before billing slabs: the screen then hides the payout card.
  final double? restaurantPayout;
  final double? commissionAmount;
  final double? commissionGst;
  final String? notes;
  final DateTime createdAt;
  final int? estimatedPrepMinutes;
  final DateTime? acceptDeadline;

  /// The Garuda Pilot who accepted the order (#41), and their phone for the call button.
  final String? riderName;
  final String? riderPhone;

  /// When the Pilot tapped Arrived (#124): the screen then says "<name> has arrived".
  final DateTime? riderArrivedAt;

  /// The 4-digit code the owner tells the Pilot at handover; the Pilot types it to pick up
  /// (#125). Only sent while the order waits at the restaurant with a Pilot assigned.
  final String? pickupCode;

  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.items,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddressText,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    this.subtotal,
    this.deliveryFee,
    this.taxAmount,
    this.discountAmount,
    required this.totalAmount,
    this.packingCharge = 0,
    this.roundOff = 0,
    this.bill,
    this.restaurantPayout,
    this.commissionAmount,
    this.commissionGst,
    this.notes,
    required this.createdAt,
    this.estimatedPrepMinutes,
    this.acceptDeadline,
    this.riderName,
    this.riderPhone,
    this.riderArrivedAt,
    this.pickupCode,
  });

  /// A Pilot has taken the packed order and is coming for it, or is at the counter.
  bool get awaitingRiderPickup => status == OrderStatus.readyForPickup && riderName != null;

  /// The Pilot's name for the screen; a Pilot always has one, this is only a safety net.
  String get riderLabel => (riderName == null || riderName!.trim().isEmpty) ? 'Your Garuda Pilot' : riderName!;

  factory OrderModel.fromJson(Map<String, dynamic> json) => OrderModel(
    id: json['id'] as String,
    orderNumber: json['order_number'] as String? ?? '',
    items: (json['items'] as List<dynamic>? ?? [])
        .map((e) => OrderItemModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    customerName: json['customer_name'] as String? ?? '',
    customerPhone: json['customer_phone'] as String? ?? '',
    deliveryAddressText: json['delivery_address_text'] as String? ?? '',
    status: _parseStatus(json['status'] as String?),
    paymentStatus: json['payment_status'] as String? ?? 'pending',
    paymentMethod: json['payment_method'] as String? ?? 'cod',
    subtotal: _parseOptionalDecimal(json['subtotal']),
    deliveryFee: _parseOptionalDecimal(json['delivery_fee']),
    taxAmount: _parseOptionalDecimal(json['tax_amount']),
    discountAmount: _parseOptionalDecimal(json['discount_amount']),
    totalAmount: _parseDecimal(json['total_amount']),
    packingCharge: _parseDecimal(json['packing_charge']),
    roundOff: _parseDecimal(json['round_off']),
    bill: json['bill'] is Map<String, dynamic>
        ? OrderBillModel.fromJson(json['bill'] as Map<String, dynamic>)
        : null,
    restaurantPayout: _parseOptionalDecimal(json['restaurant_payout']),
    commissionAmount: _parseOptionalDecimal(json['commission_amount']),
    commissionGst: _parseOptionalDecimal(json['commission_gst']),
    notes: json['notes'] as String?,
    createdAt: _parseDate(json['created_at']),
    estimatedPrepMinutes: json['estimated_prep_minutes'] as int?,
    acceptDeadline: json['accept_deadline'] != null
        ? DateTime.tryParse(json['accept_deadline'].toString())
        : null,
    riderName: json['delivery_partner_name'] as String?,
    riderPhone: json['delivery_partner_phone'] as String?,
    riderArrivedAt: json['rider_arrived_at'] != null
        ? DateTime.tryParse(json['rider_arrived_at'].toString())
        : null,
    pickupCode: json['pickup_code'] as String?,
  );

  @override
  List<Object?> get props => [
    id,
    orderNumber,
    items,
    customerName,
    customerPhone,
    deliveryAddressText,
    status,
    paymentStatus,
    paymentMethod,
    subtotal,
    deliveryFee,
    taxAmount,
    discountAmount,
    totalAmount,
    packingCharge,
    roundOff,
    bill,
    restaurantPayout,
    commissionAmount,
    commissionGst,
    notes,
    createdAt,
    estimatedPrepMinutes,
    acceptDeadline,
    riderName,
    riderPhone,
    riderArrivedAt,
    pickupCode,
  ];

  /// Garuda's commission rate as a label ("10", "12.5"), read back from the frozen
  /// commission and food value. The order doesn't carry the rate itself, so this is only
  /// returned when the rate reproduces the server's commission exactly; otherwise null
  /// and the screen shows "Commission" without a percentage.
  String? get commissionPercentLabel {
    final commission = commissionAmount;
    final base = bill?.foodTaxable;
    if (commission == null || base == null || base <= 0) return null;
    // Two decimals of a percent = whole basis points, which is how the server stores it.
    final bps = (commission / base * 10000).round();
    if (bps <= 0) return null;
    final basePaise = (base * 100).round();
    final recomputed = (basePaise * bps / 10000).round();
    if (recomputed != (commission * 100).round()) return null;
    final percent = bps / 100;
    return percent == percent.roundToDouble()
        ? percent.toStringAsFixed(0)
        : percent
              .toStringAsFixed(2)
              .replaceFirst(RegExp(r'0+$'), '')
              .replaceFirst(RegExp(r'\.$'), '');
  }
}
