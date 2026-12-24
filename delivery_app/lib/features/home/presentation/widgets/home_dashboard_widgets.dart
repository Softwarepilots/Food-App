import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../orders/data/models/order_model.dart';
import 'home_status_cards.dart';

/// Rating, Deliveries and this month's Earnings. Each value is already formatted by the
/// screen ("—" while it loads), so this stays display-only.
class HomeStatsRow extends StatelessWidget {
  final String rating;
  final String deliveries;
  final String earnings;

  const HomeStatsRow({
    super.key,
    required this.rating,
    required this.deliveries,
    required this.earnings,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: Icons.star_rounded,
            iconColor: AppColors.ratingGold,
            value: rating,
            label: 'Rating',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            icon: Icons.two_wheeler_rounded,
            value: deliveries,
            label: 'Deliveries',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            icon: Icons.account_balance_wallet_rounded,
            value: earnings,
            label: 'Earnings',
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    this.iconColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: homeCardDecoration(),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: AppTextStyles.titleLarge),
          ),
          Text(label, style: AppTextStyles.caption),
        ],
      ),
    );
  }
}

/// One shortcut in Home's 3-column grid.
class HomeAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const HomeAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
}

class HomeActionGrid extends StatelessWidget {
  final List<HomeAction> actions;

  const HomeActionGrid({super.key, required this.actions});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Without this the grid adds the status-bar inset as top padding (a blank gap).
      padding: EdgeInsets.zero,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.25,
      children: [
        for (final action in actions)
          InkWell(
            onTap: action.onTap,
            borderRadius: BorderRadius.circular(18),
            child: Ink(
              decoration: homeCardDecoration(),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(action.icon, color: AppColors.primary, size: 28),
                  const SizedBox(height: 6),
                  Text(
                    action.label,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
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

/// The "Delivering Happiness..." promo at the bottom of Home (decorative only).
class DeliveringHappinessBanner extends StatelessWidget {
  const DeliveringHappinessBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 96,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/images/pilot_hero.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.primaryDeep,
                    AppColors.primary,
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.5, 1.0],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Delivering\nHappiness...',
                  style: AppTextStyles.headlineSmall.copyWith(
                    color: AppColors.surface,
                    fontStyle: FontStyle.italic,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
