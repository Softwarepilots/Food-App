import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../orders/data/models/order_model.dart';

/// Cream card with a soft gold edge, shared by Home's stat cards and Recent Orders.
BoxDecoration homeCardDecoration() => BoxDecoration(
  color: AppColors.cream,
  borderRadius: BorderRadius.circular(18),
  border: Border.all(color: AppColors.secondary.withValues(alpha: 0.35)),
  boxShadow: [
    BoxShadow(
      color: AppColors.shadow,
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ],
);

/// Orders Today · Earnings Today · Rating, as in the design.
class HomeStatsRow extends StatelessWidget {
  final int ordersToday;
  final String earningsToday;
  final double rating;
  final double? ordersChange;
  final double? earningsChange;
  final VoidCallback onOrders;
  final VoidCallback onEarnings;

  const HomeStatsRow({
    super.key,
    required this.ordersToday,
    required this.earningsToday,
    required this.rating,
    required this.ordersChange,
    required this.earningsChange,
    required this.onOrders,
    required this.onEarnings,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _StatCard(
              icon: Icons.restaurant_rounded,
              label: 'Orders Today',
              value: '$ordersToday',
              change: ordersChange,
              onTap: onOrders,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              icon: Icons.currency_rupee_rounded,
              iconInCircle: true,
              label: 'Earnings Today',
              value: earningsToday,
              change: earningsChange,
              onTap: onEarnings,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              icon: Icons.star_rounded,
              label: 'Rating',
              value: rating > 0 ? rating.toStringAsFixed(1) : '—',
              trailingStar: rating > 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final bool iconInCircle;
  final String label;
  final String value;
  final double? change;
  final bool trailingStar;
  final VoidCallback? onTap;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    this.iconInCircle = false,
    this.change,
    this.trailingStar = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          decoration: homeCardDecoration(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (iconInCircle)
                CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.primaryDark,
                  child: Icon(icon, size: 18, color: AppColors.secondary),
                )
              else
                Icon(icon, size: 30, color: AppColors.primaryDark),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Text(
                      value,
                      style: AppTextStyles.titleLarge.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (trailingStar) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.star_rounded,
                        size: 20,
                        color: AppColors.ratingGold,
                      ),
                    ],
                    if (change != null) ...[
                      const SizedBox(width: 6),
                      _Change(percent: change!),
                    ],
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

class _Change extends StatelessWidget {
  final double percent;

  const _Change({required this.percent});

  @override
  Widget build(BuildContext context) {
    final up = percent >= 0;
    final color = up ? AppColors.success : AppColors.error;
    return Semantics(
      label:
          '${up ? 'Up' : 'Down'} ${percent.abs().round()} percent on yesterday',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
            size: 14,
            color: color,
          ),
          Text(
            '${percent.abs().round()}%',
            style: AppTextStyles.bodySmall.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// The three newest orders, each opening Order Details; "View All" opens the Orders tab.
class RecentOrdersCard extends StatelessWidget {
  final List<OrderModel> orders;
  final VoidCallback onViewAll;
  final ValueChanged<OrderModel> onOpen;

  const RecentOrdersCard({
    super.key,
    required this.orders,
    required this.onViewAll,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: homeCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 6, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.room_service_rounded,
                  color: AppColors.primaryDark,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Recent Orders',
                    style: AppTextStyles.titleLarge.copyWith(
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('View All'),
                      Icon(Icons.chevron_right_rounded, size: 20),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (orders.isEmpty)
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
              child: Text(
                'No orders yet. New orders will show up here.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            for (var i = 0; i < orders.length; i++) ...[
              if (i > 0)
                const Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: AppColors.divider,
                ),
              _RecentOrderRow(order: orders[i], onTap: () => onOpen(orders[i])),
            ],
        ],
      ),
    );
  }
}

class _RecentOrderRow extends StatelessWidget {
  final OrderModel order;
  final VoidCallback onTap;

  const _RecentOrderRow({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final count = order.items.fold<int>(0, (sum, i) => sum + i.quantity);
    return Material(
      color: AppColors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              // Orders carry no dish photos, so each row gets the dish icon instead.
              Container(
                width: 56,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.chipBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.lunch_dining_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Order #${order.orderNumber}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleMedium,
                    ),
                    Text(
                      '$count item${count == 1 ? '' : 's'} • ${Formatters.relative(order.createdAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusChip(status: order.status),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final OrderStatus status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (status) {
      OrderStatus.placed => ('New', AppColors.primary, null),
      OrderStatus.accepted ||
      OrderStatus.preparing => ('Preparing', AppColors.success, null),
      OrderStatus.readyForPickup => ('Ready', AppColors.secondaryDark, null),
      OrderStatus.outForDelivery => ('On the way', AppColors.warning, null),
      OrderStatus.delivered => (
        'Delivered',
        AppColors.success,
        Icons.check_circle_rounded,
      ),
      OrderStatus.cancelled => (
        'Cancelled',
        AppColors.error,
        Icons.cancel_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 14, color: color)
          else
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
