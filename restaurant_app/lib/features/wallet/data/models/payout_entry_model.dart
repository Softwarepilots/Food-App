import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

/// One line of the payout ledger (#105): a delivered order and what the restaurant earns
/// from it (`payout` = `sales` − `commission`). This is earnings owed, not money already
/// paid out: Garuda has no payout system yet, so nothing records a transfer.
class PayoutEntryModel extends Equatable {
  final String orderId;
  final String orderNumber;
  final DateTime? deliveredAt;
  final double sales;
  final double commission;
  final double payout;

  const PayoutEntryModel({
    required this.orderId,
    required this.orderNumber,
    required this.deliveredAt,
    required this.sales,
    required this.commission,
    required this.payout,
  });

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
      );

  @override
  List<Object?> get props => [
    orderId,
    orderNumber,
    deliveredAt,
    sales,
    commission,
    payout,
  ];
}
