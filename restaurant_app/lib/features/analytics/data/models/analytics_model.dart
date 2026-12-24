import 'package:equatable/equatable.dart';

double _parseDecimal(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

/// One bar on Analytics: a day (7 / 30 days) or a week starting Monday (3 months).
class AnalyticsBucketModel extends Equatable {
  final DateTime startDate;
  final int orders;
  final double earnings;

  const AnalyticsBucketModel({
    required this.startDate,
    required this.orders,
    required this.earnings,
  });

  factory AnalyticsBucketModel.fromJson(Map<String, dynamic> json) =>
      AnalyticsBucketModel(
        startDate: DateTime.parse(json['start_date'] as String),
        orders: json['orders'] as int? ?? 0,
        earnings: _parseDecimal(json['earnings']),
      );

  @override
  List<Object?> get props => [startDate, orders, earnings];
}

/// #102 GET /restaurants/{id}/analytics/?range=. Delivered orders only; `earnings` is the
/// owner's payout (sales minus commission, as on Earnings #98), compared with the window
/// of the same length just before.
class AnalyticsModel extends Equatable {
  final String range;
  final int totalOrders;
  final int previousTotalOrders;

  /// Percent change; null when the previous window had none (a percentage would be meaningless).
  final double? ordersChangePercent;
  final double earnings;
  final double previousEarnings;
  final double? earningsChangePercent;

  /// Oldest first.
  final List<AnalyticsBucketModel> buckets;

  const AnalyticsModel({
    required this.range,
    required this.totalOrders,
    required this.previousTotalOrders,
    required this.ordersChangePercent,
    required this.earnings,
    required this.previousEarnings,
    required this.earningsChangePercent,
    required this.buckets,
  });

  factory AnalyticsModel.fromJson(Map<String, dynamic> json) => AnalyticsModel(
    range: json['range'] as String? ?? '7d',
    totalOrders: json['total_orders'] as int? ?? 0,
    previousTotalOrders: json['previous_total_orders'] as int? ?? 0,
    ordersChangePercent: (json['orders_change_percent'] as num?)?.toDouble(),
    earnings: _parseDecimal(json['earnings']),
    previousEarnings: _parseDecimal(json['previous_earnings']),
    earningsChangePercent: (json['earnings_change_percent'] as num?)
        ?.toDouble(),
    buckets: (json['buckets'] as List<dynamic>? ?? [])
        .map((e) => AnalyticsBucketModel.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  @override
  List<Object?> get props => [
    range,
    totalOrders,
    previousTotalOrders,
    ordersChangePercent,
    earnings,
    previousEarnings,
    earningsChangePercent,
    buckets,
  ];
}
