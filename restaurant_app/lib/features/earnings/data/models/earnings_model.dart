import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

/// One day on the Earnings trend chart: that day's payout and delivered orders.
class EarningsDayModel extends Equatable {
  final DateTime date;
  final double amount;
  final int orders;

  const EarningsDayModel({required this.date, required this.amount, required this.orders});

  factory EarningsDayModel.fromJson(Map<String, dynamic> json) => EarningsDayModel(
    date: DateTime.parse(json['date'] as String),
    amount: _parseDecimal(json['amount']),
    orders: json['orders'] as int? ?? 0,
  );

  @override
  List<Object?> get props => [date, amount, orders];
}

/// #98 GET /restaurants/{id}/earnings/. `total` is the owner's payout: delivered food
/// `sales` minus Garuda's `commission` (the restaurant's commission rate). Delivery fees
/// go to the rider, so they are not in any of these.
class EarningsModel extends Equatable {
  final String period;
  final double total;
  final double sales;
  final double commission;
  final int completedOrders;
  final double previousTotal;

  /// Change vs the previous period, in percent; null when the previous period was 0.
  final double? changePercent;

  /// The last 7 days ending today, oldest first.
  final List<EarningsDayModel> daily;

  const EarningsModel({
    required this.period,
    required this.total,
    required this.sales,
    required this.commission,
    required this.completedOrders,
    required this.previousTotal,
    required this.changePercent,
    required this.daily,
  });

  factory EarningsModel.fromJson(Map<String, dynamic> json) => EarningsModel(
    period: json['period'] as String? ?? 'today',
    total: _parseDecimal(json['total']),
    sales: _parseDecimal(json['sales']),
    commission: _parseDecimal(json['commission']),
    completedOrders: json['completed_orders'] as int? ?? 0,
    previousTotal: _parseDecimal(json['previous_total']),
    changePercent: (json['change_percent'] as num?)?.toDouble(),
    daily: (json['daily'] as List<dynamic>? ?? [])
        .map((e) => EarningsDayModel.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  @override
  List<Object?> get props => [period, total, sales, commission, completedOrders, previousTotal, changePercent, daily];
}
