import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

/// One line of the payout ledger (#105): a delivered order and what the restaurant earns
/// from it (payout = sales − commission − GST on commission). `commission` already includes
/// that GST when `commissionGst` is set (orders since billing slabs); older orders have no
/// GST line. This is what the order earned; transfers are the weekly payout statements
/// (#111/#112).
class PayoutEntryModel extends Equatable {
  final String orderId;
  final String orderNumber;
  final DateTime? deliveredAt;
  final double sales;
  final double commission;
  final double payout;

  /// GST on Garuda's commission, included in [commission]; null for pre-billing orders.
  final double? commissionGst;

  /// The restaurant's own offer on this order (lowers the payout); 0 when none.
  final double restaurantDiscount;

  const PayoutEntryModel({
    required this.orderId,
    required this.orderNumber,
    required this.deliveredAt,
    required this.sales,
    required this.commission,
    required this.payout,
    this.commissionGst,
    this.restaurantDiscount = 0,
  });

  /// Commission before its GST, so the row can show the two lines separately.
  double get commissionBeforeGst => commission - (commissionGst ?? 0);

  factory PayoutEntryModel.fromJson(Map<String, dynamic> json) =>
      PayoutEntryModel(
        orderId: json['order_id'] as String? ?? '',
        orderNumber: json['order_number'] as String? ?? '',
        deliveredAt: json['delivered_at'] == null
            ? null
            : DateTime.tryParse(json['delivered_at'] as String),
        sales: _parseDecimal(json['sales']),
        commission: _parseDecimal(json['commission']),
        payout: _parseDecimal(json['payout']),
        commissionGst: json['commission_gst'] == null
            ? null
            : _parseDecimal(json['commission_gst']),
        restaurantDiscount: _parseDecimal(json['restaurant_discount']),
      );

  @override
  List<Object?> get props => [
    orderId,
    orderNumber,
    deliveredAt,
    sales,
    commission,
    payout,
    commissionGst,
    restaurantDiscount,
  ];
}
