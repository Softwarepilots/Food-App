import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../earnings/presentation/widgets/earnings_display.dart';
import '../../data/datasources/analytics_remote_datasource.dart';
import '../../data/models/analytics_model.dart';
import 'analytics_display.dart';

BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(18),
  border: Border.all(color: AppColors.divider),
  boxShadow: [
    BoxShadow(
      color: AppColors.shadow,
      blurRadius: 14,
      offset: const Offset(0, 4),
    ),
  ],
);

/// "↑ 28%" in green or "↓ 12%" in red; nothing when the server sent no comparison.
class ChangeBadge extends StatelessWidget {
  final double? changePercent;

  const ChangeBadge({super.key, required this.changePercent});

  @override
  Widget build(BuildContext context) {
    final label = EarningsDisplay.changeLabel(changePercent);
    if (label == null) return const SizedBox.shrink();
    final drop = EarningsDisplay.isDrop(changePercent);
    final color = drop ? AppColors.error : AppColors.success;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          drop ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
          color: color,
          size: 18,
        ),
        Text(label, style: AppTextStyles.titleMedium.copyWith(color: color)),
      ],
    );
  }
}

/// Total Orders with its change and one gold bar per day (or week), as on the mock.
/// Plain widgets, no chart package; long-press a bar for its numbers.
class OrdersChartCard extends StatelessWidget {
  final AnalyticsModel analytics;
  final AnalyticsRange range;

  const OrdersChartCard({
    super.key,
    required this.analytics,
    required this.range,
  });

  static const double _chartHeight = 140;

  @override
  Widget build(BuildContext context) {
    final buckets = analytics.buckets;
    final fractions = EarningsDisplay.barFractions([
      for (final b in buckets) b.orders.toDouble(),
    ]);
    // Thinner gaps when 30 bars share the width.
    final gap = buckets.length > 14 ? 1.5 : 5.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total Orders', style: AppTextStyles.titleMedium),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                '${analytics.totalOrders}',
                style: AppTextStyles.headlineLarge,
              ),
              const SizedBox(width: 10),
              ChangeBadge(changePercent: analytics.ordersChangePercent),
            ],
          ),
          Text(
            'Delivered · ${analytics.previousTotalOrders} in the ${range.label.toLowerCase()} before',
            style: AppTextStyles.caption,
          ),
          const SizedBox(height: 16),
          if (analytics.totalOrders == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'No delivered orders in this period yet.',
                style: AppTextStyles.caption,
              ),
            ),
          SizedBox(
            height: _chartHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < buckets.length; i++)
                  Expanded(
                    child: Tooltip(
                      message:
                          '${AnalyticsDisplay.barTitle(range, buckets[i].startDate)}\n'
                          '${buckets[i].orders} orders · ${Formatters.currency(buckets[i].earnings)}',
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: gap),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          // A sliver even on empty days, so the shape stays readable.
                          height: 4 + fractions[i] * (_chartHeight - 4),
                          decoration: const BoxDecoration(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                            gradient: LinearGradient(
                              colors: [AppColors.secondary, AppColors.warning],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < buckets.length; i++)
                Expanded(
                  child: Text(
                    AnalyticsDisplay.axisLabel(
                      range,
                      buckets[i].startDate,
                      i,
                      buckets.length,
                    ),
                    textAlign: TextAlign.center,
                    softWrap: false,
                    // Sparse labels are wider than their bar; let them spill over the
                    // unlabelled neighbours instead of wrapping.
                    overflow: TextOverflow.visible,
                    style: AppTextStyles.caption,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Earnings (the owner's payout) for the window, with its change.
class AnalyticsEarningsCard extends StatelessWidget {
  final AnalyticsModel analytics;

  const AnalyticsEarningsCard({super.key, required this.analytics});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Earnings', style: AppTextStyles.titleMedium),
                const SizedBox(height: 2),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    Text(
                      Formatters.currency(analytics.earnings),
                      style: AppTextStyles.headlineSmall,
                    ),
                    ChangeBadge(changePercent: analytics.earningsChangePercent),
                  ],
                ),
                Text(
                  'After commission + GST · ${Formatters.currency(analytics.previousEarnings)} before',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
          const Icon(
            Icons.trending_up_rounded,
            color: AppColors.secondary,
            size: 44,
          ),
        ],
      ),
    );
  }
}
