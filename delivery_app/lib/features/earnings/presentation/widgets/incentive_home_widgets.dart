import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/incentive_rate_card.dart';

/// "Your Order Earnings ₹X [View Details]": today's earning (#93), on Home and the rate card.
class TodayEarningsCard extends StatelessWidget {
  final double? earned;
  final Failure? failure;
  final VoidCallback onViewDetails;

  const TodayEarningsCard({
    super.key,
    required this.earned,
    required this.failure,
    required this.onViewDetails,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 10)],
      ),
      child: Row(
        children: [
          const Icon(
            Icons.account_balance_wallet_rounded,
            size: 40,
            color: AppColors.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your Order Earnings', style: AppTextStyles.titleMedium),
                Text(
                  failure != null
                      ? failure!.message
                      : earned == null
                      ? '—'
                      : Formatters.currency(earned!),
                  style: failure != null
                      ? AppTextStyles.bodySmall.copyWith(color: AppColors.error)
                      : AppTextStyles.headlineLarge,
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: onViewDetails,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              shape: const StadiumBorder(),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('View Details'),
                SizedBox(width: 2),
                Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The rocket line: "Earn up to ₹600 extra with more orders today!".
class IncentiveHighlight extends StatelessWidget {
  const IncentiveHighlight({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.rocket_launch_rounded,
          size: 36,
          color: AppColors.primary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: 'Earn up to ',
              style: AppTextStyles.bodyLarge,
              children: [
                TextSpan(
                  text:
                      '${Formatters.currency(IncentiveRateCard.maxDailyExtra)} extra',
                  style: AppTextStyles.titleLarge.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                const TextSpan(text: ' with more orders today!'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The Important Conditions bullet list.
class ImportantConditionsList extends StatelessWidget {
  const ImportantConditionsList({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in IncentiveRateCard.importantConditions)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('•  $line', style: AppTextStyles.bodyMedium),
          ),
      ],
    );
  }
}

/// Home's Daily Incentive strip: one column per tier (orders, incentive, target order
/// earning), scrolling sideways. Tiers the Pilot has reached today show a tick, the rest a
/// lock.
class DailyIncentiveStrip extends StatelessWidget {
  /// Deliveries completed today (#93), or null while they load.
  final int? completedToday;

  const DailyIncentiveStrip({super.key, required this.completedToday});

  @override
  Widget build(BuildContext context) {
    Widget label(String text) => SizedBox(
      height: _rowHeight,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(text, style: AppTextStyles.bodySmall),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label('Orders'),
            SizedBox(height: _rowHeight * 2, child: label('Incentive')),
            label('Order earning'),
          ],
        ),
        const SizedBox(width: 8),
        Container(width: 1, height: _rowHeight * 4, color: AppColors.border),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tier in IncentiveRateCard.orderIncentives)
                  _TierColumn(
                    tier: tier,
                    reached:
                        completedToday != null &&
                        completedToday! >= tier.orders,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static const double _rowHeight = 24;
}

class _TierColumn extends StatelessWidget {
  final OrderIncentive tier;
  final bool reached;

  const _TierColumn({required this.tier, required this.reached});

  @override
  Widget build(BuildContext context) {
    const h = DailyIncentiveStrip._rowHeight;
    return Container(
      width: 54,
      decoration: reached
          ? BoxDecoration(
              color: AppColors.secondary.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Column(
        children: [
          SizedBox(
            height: h,
            child: Center(
              child: Text('${tier.orders}', style: AppTextStyles.titleMedium),
            ),
          ),
          SizedBox(
            height: h,
            child: Center(
              child: Text(
                Formatters.currency(tier.incentive),
                style: AppTextStyles.labelLarge,
              ),
            ),
          ),
          SizedBox(
            height: h,
            child: Center(
              child: Icon(
                reached ? Icons.check_circle_rounded : Icons.lock_rounded,
                size: 18,
                color: reached ? AppColors.success : AppColors.textSecondary,
              ),
            ),
          ),
          SizedBox(
            height: h,
            child: Center(
              child: Text(
                Formatters.currency(tier.target),
                style: AppTextStyles.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
