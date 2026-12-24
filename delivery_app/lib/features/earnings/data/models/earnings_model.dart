import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

/// One day on the Earnings trend chart.
class EarningsDayModel extends Equatable {
  final DateTime date;
  final double amount;
  final int deliveries;

  const EarningsDayModel({required this.date, required this.amount, required this.deliveries});

  factory EarningsDayModel.fromJson(Map<String, dynamic> json) => EarningsDayModel(
        date: DateTime.parse(json['date'] as String),
        amount: _parseDecimal(json['amount']),
        deliveries: json['deliveries'] as int? ?? 0,
      );

  @override
  List<Object?> get props => [date, amount, deliveries];
}

/// #93 GET /delivery/partners/me/earnings/. A Pilot earns each delivered order's trip pay
/// (`delivery_fees` keeps its name but now means trip pay); `incentives` and `tips` are always 0 until those features exist server-side.
class EarningsModel extends Equatable {
  final String period;
  final double total;
  final int deliveries;
  final double deliveryFees;
  final double incentives;
  final double tips;
  final double previousTotal;

  /// Change vs the previous period, in percent; null when the previous period was 0.
  final double? changePercent;

  /// The last 7 days ending today, oldest first.
  final List<EarningsDayModel> daily;

  const EarningsModel({
    required this.period,
    required this.total,
    required this.deliveries,
    required this.deliveryFees,
    required this.incentives,
    required this.tips,
    required this.previousTotal,
    required this.changePercent,
    required this.daily,
  });

  factory EarningsModel.fromJson(Map<String, dynamic> json) => EarningsModel(
        period: json['period'] as String? ?? 'today',
        total: _parseDecimal(json['total']),
        deliveries: json['deliveries'] as int? ?? 0,
        deliveryFees: _parseDecimal(json['delivery_fees']),
        incentives: _parseDecimal(json['incentives']),
        tips: _parseDecimal(json['tips']),
        previousTotal: _parseDecimal(json['previous_total']),
        changePercent: (json['change_percent'] as num?)?.toDouble(),
        daily: (json['daily'] as List<dynamic>? ?? [])
            .map((e) => EarningsDayModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  @override
  List<Object?> get props =>
      [period, total, deliveries, deliveryFees, incentives, tips, previousTotal, changePercent, daily];
}
