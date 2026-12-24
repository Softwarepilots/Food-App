import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/earnings_model.dart';
import 'earnings_display.dart';

/// "Total Earnings ₹2,850 ↑12%" plus the Sales / Commission + GST / Completed Orders
/// breakdown. The mock's Incentive and Tips rows don't exist for restaurants: the payout
/// is food sales minus commission, so those are the two numbers that explain it.
class EarningsSummaryCard extends StatelessWidget {
  final EarningsModel earnings;

  const EarningsSummaryCard({super.key, required this.earnings});

  @override
  Widget build(BuildContext context) {
    final change = EarningsDisplay.changeLabel(earnings.changePercent);
    final drop = EarningsDisplay.isDrop(earnings.changePercent);
    final changeColor = drop ? AppColors.error : AppColors.success;

    return Container(
      decoration: BoxDecoration(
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
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total Earnings', style: AppTextStyles.titleMedium),
                      const SizedBox(height: 4),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            Formatters.currency(earnings.total),
                            key: const Key('earnings-total'),
                            style: AppTextStyles.headlineLarge.copyWith(
                              color: AppColors.primaryDeep,
                            ),
                          ),
                          if (change != null)
                            Row(
                              key: const Key('earnings-change'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  drop
                                      ? Icons.arrow_downward_rounded
                                      : Icons.arrow_upward_rounded,
                                  size: 16,
                                  color: changeColor,
                                ),
                                Text(
                                  change,
                                  style: AppTextStyles.labelLarge.copyWith(
                                    color: changeColor,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      Text(
                        'Payout = sales − commission − GST on commission',
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.trending_up_rounded,
                  size: 56,
                  color: AppColors.secondary,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          _Row(label: 'Completed Orders', value: '${earnings.completedOrders}'),
          _Row(label: 'Food Sales', value: Formatters.currency(earnings.sales)),
          _Row(
            label: 'Commission + GST',
            value: '− ${Formatters.currency(earnings.commission)}',
            valueColor: AppColors.error,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _Row({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppTextStyles.bodyLarge)),
          Text(
            value,
            style: AppTextStyles.bodyLarge.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
