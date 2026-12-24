import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../analytics/data/datasources/analytics_remote_datasource.dart';
import '../../../analytics/data/models/analytics_model.dart';
import '../../../analytics/presentation/providers/analytics_provider.dart';
import '../../../orders/data/models/order_model.dart';
import '../../../orders/presentation/providers/order_list_provider.dart';

/// Home's "↑ 12%" figures: today against yesterday, from #102's 7-day daily buckets.
/// Both sides count **delivered** orders and their payout (the #98 formula), so the earnings
/// change matches "Earnings Today"; the orders change is delivered vs delivered, while the
/// "Orders Today" number itself is every order placed today (#33).
class HomeTrends extends Equatable {
  /// Percent change, or null when there is nothing to compare against (yesterday was 0).
  final double? ordersChangePercent;
  final double? earningsChangePercent;

  const HomeTrends({this.ordersChangePercent, this.earningsChangePercent});

  /// [buckets] oldest first, the last one today (as #102 returns them).
  factory HomeTrends.fromBuckets(List<AnalyticsBucketModel> buckets) {
    if (buckets.length < 2) return const HomeTrends();
    final today = buckets[buckets.length - 1];
    final yesterday = buckets[buckets.length - 2];
    return HomeTrends(
      ordersChangePercent: _change(
        today.orders.toDouble(),
        yesterday.orders.toDouble(),
      ),
      earningsChangePercent: _change(today.earnings, yesterday.earnings),
    );
  }

  static double? _change(double now, double before) =>
      before <= 0 ? null : (now - before) / before * 100;

  @override
  List<Object?> get props => [ordersChangePercent, earningsChangePercent];
}

/// Null while #102 loads or if it fails: the cards then just show no arrow.
final homeTrendsProvider = Provider.autoDispose<HomeTrends?>((ref) {
  final analytics = ref
      .watch(analyticsProvider(AnalyticsRange.week))
      .valueOrNull;
  return analytics == null ? null : HomeTrends.fromBuckets(analytics.buckets);
});

/// The newest orders for Home's Recent Orders card, from the list the Orders tab already
/// polls (#29), so Home makes no extra request.
final recentOrdersProvider = Provider.autoDispose<List<OrderModel>>((ref) {
  final orders = [...ref.watch(orderListProvider.select((s) => s.orders))]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return orders.take(3).toList();
});
