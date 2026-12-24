import 'package:equatable/equatable.dart';

import 'bill_model.dart';

double _parseDecimal(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? fallback;
}

DateTime _parseDate(dynamic value) {
  if (value == null) return DateTime.now();
  return DateTime.tryParse(value.toString()) ?? DateTime.now();
}

/// The set of statuses an order can move through, matching the backend's
/// `Order.status` choices field.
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
  String get label {
    switch (this) {
      case OrderStatus.placed:
        return 'Order placed';
      case OrderStatus.accepted:
        return 'Accepted by restaurant';
      case OrderStatus.preparing:
        return 'Preparing your food';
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

  bool get isCancelled => this == OrderStatus.cancelled;
  bool get isDelivered => this == OrderStatus.delivered;
  bool get isActive => !isCancelled && !isDelivered;

  static const List<OrderStatus> timeline = [
    OrderStatus.placed,
    OrderStatus.accepted,
    OrderStatus.preparing,
    OrderStatus.readyForPickup,
    OrderStatus.outForDelivery,
    OrderStatus.delivered,
  ];

  int get stepIndex => timeline.indexOf(this);
}

class OrderItemModel extends Equatable {
  final String id;
  final String foodName;
  final String? variantName;
  final List<String> addonNames;
  final int quantity;
  final double unitPrice;
  final double lineTotal;
  final String? notes;

  const OrderItemModel({
    required this.id,
    required this.foodName,
    this.variantName,
    this.addonNames = const [],
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.notes,
  });

  factory OrderItemModel.fromJson(Map<String, dynamic> json) => OrderItemModel(
    id: json['id'] as String,
    foodName: json['food_name'] as String? ?? '',
    variantName: json['variant_name'] as String?,
    addonNames: (json['addon_names'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList(),
    quantity: json['quantity'] as int? ?? 1,
    unitPrice: _parseDecimal(json['unit_price']),
    lineTotal: _parseDecimal(json['line_total']),
    notes: json['notes'] as String?,
  );

  @override
  List<Object?> get props => [
    id,
    foodName,
    variantName,
    addonNames,
    quantity,
    unitPrice,
    lineTotal,
    notes,
  ];
}

/// The customer's review of a delivered order (#28), returned on the order so the app
/// shows it instead of asking again. One per order.
class OrderReviewModel extends Equatable {
  final int rating;
  final int? deliveryRating;
  final String? comment;

  const OrderReviewModel({
    required this.rating,
    this.deliveryRating,
    this.comment,
  });

  factory OrderReviewModel.fromJson(Map<String, dynamic> json) =>
      OrderReviewModel(
        rating: (json['rating'] as num).toInt(),
        deliveryRating: (json['delivery_rating'] as num?)?.toInt(),
        comment: json['comment'] as String?,
      );

  @override
  List<Object?> get props => [rating, deliveryRating, comment];
}

class OrderModel extends Equatable {
  final String id;
  final String orderNumber;
  final String restaurantId;
  final String restaurantName;
  final String? restaurantImageUrl;
  final List<OrderItemModel> items;
  final String deliveryAddressText;
  final OrderStatus status;
  final String paymentStatus;
  final String paymentMethod;
  final double subtotal;
  final double deliveryFee;
  final double taxAmount;
  final double discountAmount;
  final double totalAmount;
  final double packingCharge;

  /// Paise added or removed to make [totalAmount] a whole rupee.
  final double roundOff;

  /// The frozen breakdown (#24); null for orders placed before slab pricing, which
  /// show the old subtotal/delivery/taxes lines instead.
  final BillModel? bill;
  final String? notes;
  final DateTime createdAt;
  final DateTime? estimatedDeliveryAt;
  final String? deliveryPartnerName;
  final String? deliveryPartnerPhone;
  final OrderReviewModel? review;

  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.restaurantId,
    required this.restaurantName,
    this.restaurantImageUrl,
    required this.items,
    required this.deliveryAddressText,
    required this.status,
    required this.paymentStatus,
    required this.paymentMethod,
    required this.subtotal,
    required this.deliveryFee,
    required this.taxAmount,
    required this.discountAmount,
    required this.totalAmount,
    this.packingCharge = 0,
    this.roundOff = 0,
    this.bill,
    this.notes,
    required this.createdAt,
    this.estimatedDeliveryAt,
    this.deliveryPartnerName,
    this.deliveryPartnerPhone,
    this.review,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) => OrderModel(
    id: json['id'] as String,
    orderNumber:
        json['order_number'] as String? ??
        (json['id'] as String).substring(0, 8).toUpperCase(),
    restaurantId:
        json['restaurant_id'] as String? ??
        json['restaurant']?['id'] as String? ??
        '',
    restaurantName:
        json['restaurant_name'] as String? ??
        json['restaurant']?['name'] as String? ??
        '',
    restaurantImageUrl: json['restaurant_image_url'] as String?,
    items: (json['items'] as List<dynamic>? ?? [])
        .map((e) => OrderItemModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    deliveryAddressText: json['delivery_address_text'] as String? ?? '',
    status: _parseStatus(json['status'] as String?),
    paymentStatus: json['payment_status'] as String? ?? 'pending',
    paymentMethod: json['payment_method'] as String? ?? 'cod',
    subtotal: _parseDecimal(json['subtotal']),
    deliveryFee: _parseDecimal(json['delivery_fee']),
    taxAmount: _parseDecimal(json['tax_amount']),
    discountAmount: _parseDecimal(json['discount_amount']),
    totalAmount: _parseDecimal(json['total_amount']),
    packingCharge: _parseDecimal(json['packing_charge']),
    roundOff: _parseDecimal(json['round_off']),
    bill: json['bill'] is Map<String, dynamic>
        ? BillModel.fromJson(json['bill'] as Map<String, dynamic>)
        : null,
    notes: json['notes'] as String?,
    createdAt: _parseDate(json['created_at']),
    estimatedDeliveryAt: json['estimated_delivery_at'] != null
        ? _parseDate(json['estimated_delivery_at'])
        : null,
    deliveryPartnerName: json['delivery_partner_name'] as String?,
    deliveryPartnerPhone: json['delivery_partner_phone'] as String?,
    review: json['review'] is Map<String, dynamic>
        ? OrderReviewModel.fromJson(json['review'] as Map<String, dynamic>)
        : null,
  );

  bool get canCancel =>
      status == OrderStatus.placed || status == OrderStatus.accepted;

  @override
  List<Object?> get props => [
    id,
    orderNumber,
    restaurantId,
    restaurantName,
    restaurantImageUrl,
    items,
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
    notes,
    createdAt,
    estimatedDeliveryAt,
    deliveryPartnerName,
    deliveryPartnerPhone,
    review,
  ];
}
