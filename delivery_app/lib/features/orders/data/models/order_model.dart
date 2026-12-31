import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

DateTime _parseDate(dynamic value) {
  if (value == null) return DateTime.now();
  return DateTime.tryParse(value.toString()) ?? DateTime.now();
}

enum OrderStatus { placed, accepted, preparing, readyForPickup, outForDelivery, delivered, cancelled }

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

  /// Whether this order still needs delivery-partner action (i.e. belongs
  /// in the "Active" tab of My Deliveries) rather than history.
  bool get isActive => this != OrderStatus.delivered && this != OrderStatus.cancelled;
}

class OrderItemModel extends Equatable {
  final String foodName;
  final String? variantName;
  final List<String> addonNames;
  final int quantity;
  final double unitPrice;
  final double lineTotal;
  final String? notes;

  const OrderItemModel({
    required this.foodName,
    this.variantName,
    this.addonNames = const [],
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.notes,
  });

  factory OrderItemModel.fromJson(Map<String, dynamic> json) => OrderItemModel(
        foodName: json['food_name'] as String? ?? '',
        variantName: json['variant_name'] as String?,
        addonNames: (json['addon_names'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
        quantity: json['quantity'] as int? ?? 1,
        unitPrice: _parseDecimal(json['unit_price']),
        lineTotal: _parseDecimal(json['line_total']),
        notes: json['notes'] as String?,
      );

  @override
  List<Object?> get props => [foodName, variantName, addonNames, quantity, unitPrice, lineTotal, notes];
}

class OrderModel extends Equatable {
  final String id;
  final String orderNumber;
  final String restaurantId;
  final String restaurantName;
  final String restaurantImageUrl;

  /// Where to pick up, for the New Order card and map. Address may be empty and the pin
  /// null on old API replies.
  final String restaurantAddress;
  final double? restaurantLatitude;
  final double? restaurantLongitude;

  /// Restaurant → customer, the server's estimate frozen in the bill (km, 1 decimal). Null on
  /// orders priced before the 0011 billing.
  final double? dropDistanceKm;
  final List<OrderItemModel> items;
  final String customerName;
  final String customerPhone;
  final String deliveryAddressText;
  final OrderStatus status;
  final String paymentStatus;
  final String paymentMethod;
  final double subtotal;
  /// The customer's delivery charge (before GST). Not the Pilot's earning: use [tripPay].
  final double deliveryFee;

  /// What the Pilot earns for this trip (the distance slab's Pilot pay, or base pay +
  /// per-km where a slab has none; set by the server from admin rates). Null on orders priced before the 0011 billing.
  final double? riderPay;
  final double taxAmount;
  final double discountAmount;
  final double totalAmount;
  final String? notes;
  final DateTime createdAt;
  final DateTime? estimatedDeliveryAt;
  final String? deliveryPartnerName;
  final String? deliveryPartnerPhone;

  /// When the Pilot tapped Arrived at the restaurant (#124); null until then.
  final DateTime? riderArrivedAt;

  /// When the Pilot entered the pickup code (#125) and the order left with them.
  final DateTime? pickedUpAt;

  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantImageUrl,
    this.restaurantAddress = '',
    this.restaurantLatitude,
    this.restaurantLongitude,
    this.dropDistanceKm,
    required this.items,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddressText,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    required this.subtotal,
    required this.deliveryFee,
    this.riderPay,
    required this.taxAmount,
    required this.discountAmount,
    required this.totalAmount,
    this.notes,
    required this.createdAt,
    this.estimatedDeliveryAt,
    this.deliveryPartnerName,
    this.deliveryPartnerPhone,
    this.riderArrivedAt,
    this.pickedUpAt,
  });

  /// Accepted (#41) and not picked up yet: the Pilot rides to the restaurant, taps Arrived
  /// and types the code the restaurant shows (migration 0015). Only the Pilot's own orders
  /// come back from #42, so ready_for_pickup here always means "mine, still at the restaurant".
  bool get awaitingPickup => status == OrderStatus.readyForPickup;

  factory OrderModel.fromJson(Map<String, dynamic> json) => OrderModel(
        id: json['id'] as String,
        orderNumber: json['order_number'] as String? ?? '',
        restaurantId: json['restaurant_id'] as String? ?? '',
        restaurantName: json['restaurant_name'] as String? ?? '',
        restaurantImageUrl: json['restaurant_image_url'] as String? ?? '',
        restaurantAddress: json['restaurant_address'] as String? ?? '',
        restaurantLatitude: json['restaurant_latitude'] == null ? null : _parseDecimal(json['restaurant_latitude']),
        restaurantLongitude: json['restaurant_longitude'] == null ? null : _parseDecimal(json['restaurant_longitude']),
        dropDistanceKm: _billDistanceKm(json['bill']),
        items: (json['items'] as List<dynamic>? ?? []).map((e) => OrderItemModel.fromJson(e as Map<String, dynamic>)).toList(),
        customerName: json['customer_name'] as String? ?? '',
        customerPhone: json['customer_phone'] as String? ?? '',
        deliveryAddressText: json['delivery_address_text'] as String? ?? '',
        status: _parseStatus(json['status'] as String?),
        paymentStatus: json['payment_status'] as String? ?? 'pending',
        paymentMethod: json['payment_method'] as String? ?? 'cod',
        subtotal: _parseDecimal(json['subtotal']),
        deliveryFee: _parseDecimal(json['delivery_fee']),
        riderPay: json['rider_pay'] == null ? null : _parseDecimal(json['rider_pay']),
        taxAmount: _parseDecimal(json['tax_amount']),
        discountAmount: _parseDecimal(json['discount_amount']),
        totalAmount: _parseDecimal(json['total_amount']),
        notes: json['notes'] as String?,
        createdAt: _parseDate(json['created_at']),
        estimatedDeliveryAt: json['estimated_delivery_at'] == null ? null : _parseDate(json['estimated_delivery_at']),
        deliveryPartnerName: json['delivery_partner_name'] as String?,
        deliveryPartnerPhone: json['delivery_partner_phone'] as String?,
        riderArrivedAt: json['rider_arrived_at'] == null ? null : _parseDate(json['rider_arrived_at']),
        pickedUpAt: json['picked_up_at'] == null ? null : _parseDate(json['picked_up_at']),
      );

  @override
  List<Object?> get props => [
        id,
        orderNumber,
        restaurantId,
        restaurantName,
        restaurantImageUrl,
        restaurantAddress,
        restaurantLatitude,
        restaurantLongitude,
        dropDistanceKm,
        items,
        customerName,
        customerPhone,
        deliveryAddressText,
        status,
        paymentStatus,
        paymentMethod,
        subtotal,
        deliveryFee,
        riderPay,
        taxAmount,
        discountAmount,
        totalAmount,
        notes,
        createdAt,
        estimatedDeliveryAt,
        deliveryPartnerName,
        deliveryPartnerPhone,
        riderArrivedAt,
        pickedUpAt,
      ];
}

double? _billDistanceKm(dynamic bill) {
  final km = bill is Map<String, dynamic> ? bill['distance_km'] : null;
  return km == null ? null : _parseDecimal(km);
}

extension OrderTripPayX on OrderModel {
  /// The Pilot's earning for this order. The server already falls back to the delivery
  /// fee for old orders; this repeats that fallback in case `rider_pay` arrives null.
  double get tripPay => riderPay ?? deliveryFee;
}

extension OrderEtaX on OrderModel {
  /// Whole minutes (rounded up) until the server's `estimated_delivery_at`. Null when the
  /// order has no estimate or it has already passed, so screens show an ETA only when it's real.
  int? minutesUntilEstimatedDelivery([DateTime? now]) {
    final eta = estimatedDeliveryAt;
    if (eta == null) return null;
    final seconds = eta.difference(now ?? DateTime.now()).inSeconds;
    if (seconds <= 0) return null;
    return (seconds / 60).ceil();
  }
}
