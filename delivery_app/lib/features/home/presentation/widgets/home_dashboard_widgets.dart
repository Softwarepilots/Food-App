import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../earnings/data/incentive_rate_card.dart';
import '../../../earnings/presentation/widgets/incentive_home_widgets.dart';
import '../../../earnings/presentation/widgets/incentive_widgets.dart';
import '../../../orders/data/models/order_model.dart';

/// Home's "Rate Card & Incentives" card: today's earning against the Daily Minimum
/// Guarantee, then the Daily Incentive tiers. Numbers are the fixed rate card (display
/// only); today's earning and deliveries are real (#93).
class HomeRateCardSection extends StatelessWidget {
  final double? earnedToday;
  final int? completedToday;
  final VoidCallback onOpenRateCard;
  final VoidCallback onOpenConditions;

  const HomeRateCardSection({
    super.key,
    required this.earnedToday,
    required this.completedToday,
    required this.onOpenRateCard,
    required this.onOpenConditions,
  });

  @override
  Widget build(BuildContext context) {
    return IncentiveSection(
      title: 'Rate Card & Incentives',
      icon: Icons.credit_card_rounded,
      onTap: onOpenRateCard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SubHeading(
            title: 'Daily Minimum Guarantee',
            subtitle:
                'Minimum ${Formatters.currency(IncentiveRateCard.dailyGuarantee)} guaranteed',
            onTap: onOpenRateCard,
          ),
          const SizedBox(height: 10),
          GuaranteeProgress(earnedToday: earnedToday ?? 0),
          const Divider(height: 28),
          _SubHeading(
            title: 'Daily Incentive',
            subtitle: 'More orders today, bigger incentive',
            onTap: onOpenConditions,
          ),
          const SizedBox(height: 10),
          DailyIncentiveStrip(completedToday: completedToday),
          const SizedBox(height: 8),
          Text(
            completedToday == null
                ? 'Orders completed today: —'
                : 'Orders completed today: $completedToday',
            style: AppTextStyles.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _SubHeading extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SubHeading({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.titleLarge),
                Text(subtitle, style: AppTextStyles.bodySmall),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.secondary.withValues(alpha: 0.3),
            ),
            child: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown until the admin verifies the Pilot (#51): going online is refused until then.
class NotVerifiedNotice extends StatelessWidget {
  const NotVerifiedNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Not verified yet. Garuda is checking your documents; you can go online once '
              "you're verified.",
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Pilot's order that is out for delivery (#42), so it's one tap from Home.
class ActiveDeliveryCard extends StatelessWidget {
  final OrderModel order;
  final VoidCallback onTap;

  const ActiveDeliveryCard({
    super.key,
    required this.order,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: [AppColors.primary, AppColors.primaryDark],
          ),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.delivery_dining_rounded,
              color: AppColors.secondary,
              size: 34,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Active delivery · #${order.orderNumber}',
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.surface,
                    ),
                  ),
                  Text(
                    order.restaurantName,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.surface.withValues(alpha: 0.8),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.surface),
          ],
        ),
      ),
    );
  }
}
