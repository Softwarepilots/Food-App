import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

/// One shortcut on Home's 2x3 grid.
class _QuickAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
}

/// The mock's maroon shortcut tiles. Orders, Menu and Analytics switch tabs (`go`); the rest are
/// pages pushed over Home (`push`) so Back returns here.
class DashboardQuickActions extends StatelessWidget {
  const DashboardQuickActions({super.key});

  @override
  Widget build(BuildContext context) {
    final actions = [
      _QuickAction(
        icon: Icons.receipt_long_rounded,
        label: 'Manage Orders',
        onTap: () => context.go(RoutePaths.orders),
      ),
      _QuickAction(
        icon: Icons.restaurant_menu_rounded,
        label: 'Update Menu',
        onTap: () => context.go(RoutePaths.menu),
      ),
      _QuickAction(
        icon: Icons.card_giftcard_rounded,
        label: 'Create Offers',
        onTap: () => context.push(RoutePaths.createOffer),
      ),
      _QuickAction(
        icon: Icons.bar_chart_rounded,
        label: 'View Analytics',
        onTap: () => context.go(RoutePaths.analytics),
      ),
      _QuickAction(
        icon: Icons.local_offer_rounded,
        label: 'Discount Coupons',
        onTap: () => context.push(RoutePaths.offers),
      ),
      _QuickAction(
        icon: Icons.headset_mic_rounded,
        label: 'Support',
        onTap: () => context.push(RoutePaths.support),
      ),
    ];
    return GridView(
      // Without this the grid adds the status-bar inset on top (it reads MediaQuery padding).
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      // Fixed height rather than an aspect ratio, so narrow phones don't squash the tiles.
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 92,
      ),
      children: [for (final a in actions) _QuickActionTile(action: a)],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final _QuickAction action;

  const _QuickActionTile({required this.action});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: action.onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.primaryDark],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border.all(
              color: AppColors.secondary.withValues(alpha: 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadow,
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(action.icon, color: AppColors.secondary, size: 28),
              const SizedBox(height: 6),
              Text(
                action.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.labelLarge.copyWith(
                  color: AppColors.surface,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
