import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/incentive_rate_card.dart';

/// A card with a maroon title band, as in the rate card design.
class IncentiveSection extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget child;
  final VoidCallback? onTap;

  const IncentiveSection({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 10)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: AppColors.primary,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, color: AppColors.secondary, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.surface,
                        ),
                      ),
                    ),
                    if (onTap != null)
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.secondary,
                      ),
                  ],
                ),
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.all(14), child: child),
        ],
      ),
    );
  }
}

/// "Daily Minimum Guarantee ₹400 — Earn more with Garuda!" with the Pilot artwork on the
/// right (Home and the rate card).
class DailyGuaranteeCard extends StatelessWidget {
  final VoidCallback? onTap;

  const DailyGuaranteeCard({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cream,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 120,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.secondary),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: 0.5,
                  heightFactor: 1,
                  child: Image.asset(
                    'assets/images/pilot_hero.jpg',
                    fit: BoxFit.cover,
                    alignment: const Alignment(-0.2, 0),
                  ),
                ),
              ),
              // Fades the artwork into the cream card under the text.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.cream,
                      AppColors.cream,
                      Colors.transparent,
                    ],
                    stops: [0.0, 0.5, 0.75],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_user_rounded,
                      size: 44,
                      color: AppColors.secondaryDark,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Daily Minimum Guarantee',
                            style: AppTextStyles.bodyMedium,
                          ),
                          Text(
                            Formatters.currency(
                              IncentiveRateCard.dailyGuarantee,
                            ),
                            style: AppTextStyles.headlineLarge.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                          Text(
                            'Earn more with Garuda!',
                            style: AppTextStyles.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Today's order earning against the ₹400 guarantee, as a bar with a scooter on it.
class GuaranteeProgress extends StatelessWidget {
  final double earnedToday;

  const GuaranteeProgress({super.key, required this.earnedToday});

  @override
  Widget build(BuildContext context) {
    const goal = IncentiveRateCard.dailyGuarantee;
    final share = (earnedToday / goal).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Guarantee', style: AppTextStyles.bodySmall),
            const Spacer(),
            Text(Formatters.currency(goal), style: AppTextStyles.titleMedium),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) => Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Container(
                height: 8,
                width: box.maxWidth * share,
                decoration: BoxDecoration(
                  color: AppColors.success,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Positioned(
                left: (box.maxWidth * share - 12).clamp(0.0, box.maxWidth - 24),
                top: -8,
                child: const Icon(
                  Icons.delivery_dining_rounded,
                  size: 24,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Your order earning today: ${Formatters.currency(earnedToday)}',
          style: AppTextStyles.bodyMedium,
        ),
      ],
    );
  }
}

/// Orders completed → incentive → target total earning. The row the Pilot has reached
/// today is highlighted.
class OrderIncentiveTable extends StatelessWidget {
  final int? completedToday;

  const OrderIncentiveTable({super.key, this.completedToday});

  @override
  Widget build(BuildContext context) {
    final reached = completedToday == null
        ? null
        : IncentiveRateCard.reached(completedToday!);
    TableRow row(List<String> cells, {bool header = false, bool hit = false}) =>
        TableRow(
          decoration: BoxDecoration(
            color: header
                ? AppColors.primary
                : hit
                ? AppColors.secondary.withValues(alpha: 0.35)
                : null,
          ),
          children: [
            for (final c in cells)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                child: Text(
                  c,
                  textAlign: TextAlign.center,
                  style: header
                      ? AppTextStyles.labelLarge.copyWith(
                          color: AppColors.surface,
                        )
                      : AppTextStyles.bodyMedium,
                ),
              ),
          ],
        );
    return Table(
      border: TableBorder.all(color: AppColors.border),
      children: [
        row(const ['Orders', 'Incentive', 'Target'], header: true),
        for (final tier in IncentiveRateCard.orderIncentives)
          row([
            '${tier.orders}',
            Formatters.currency(tier.incentive),
            Formatters.currency(tier.target),
          ], hit: identical(tier, reached)),
      ],
    );
  }
}

/// One "label : value" line of a conditions card.
class ConditionLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const ConditionLine({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: AppTextStyles.bodyMedium)),
          const SizedBox(width: 8),
          // Long values ("10 hours 30 minutes") wrap instead of pushing off a small phone.
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: AppTextStyles.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}
