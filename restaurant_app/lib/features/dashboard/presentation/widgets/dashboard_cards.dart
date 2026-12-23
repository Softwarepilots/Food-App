import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../restaurant/data/models/restaurant_model.dart';

/// The white rounded card every Home section sits on.
BoxDecoration dashboardCardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(18),
  boxShadow: [
    BoxShadow(
      color: AppColors.shadow,
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ],
);

/// Cover photo, name, city and the Online / Offline pill with the open/close switch (#34).
/// The switch is locked before admin approval (the server would refuse it with 409).
class RestaurantStatusCard extends StatelessWidget {
  final RestaurantModel restaurant;
  final bool isUpdating;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTap;

  const RestaurantStatusCard({
    super.key,
    required this.restaurant,
    required this.isUpdating,
    required this.onChanged,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final approved = restaurant.isApproved;
    final online = approved && restaurant.isAcceptingOrders;
    final (String pill, Color color) = !approved
        ? ('Pending approval', AppColors.warning)
        : online
        ? ('Online', AppColors.success)
        : ('Offline', AppColors.textSecondary);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.all(12),
        decoration: dashboardCardDecoration(),
        child: Row(
          children: [
            AppNetworkImage(
              url: restaurant.coverImageUrl,
              width: 84,
              height: 70,
              borderRadius: BorderRadius.circular(12),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    restaurant.name,
                    style: AppTextStyles.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (restaurant.city.isNotEmpty)
                    Text(restaurant.city, style: AppTextStyles.caption),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: color),
                        const SizedBox(width: 6),
                        Text(
                          pill,
                          style: AppTextStyles.caption.copyWith(
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (isUpdating)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AppColors.success,
                  ),
                ),
              )
            else
              Switch(
                value: online,
                activeThumbColor: AppColors.surface,
                activeTrackColor: AppColors.success,
                onChanged: approved ? onChanged : null,
              ),
          ],
        ),
      ),
    );
  }
}

/// The gold "Today's Orders" card (#33), with how many are waiting to be accepted.
class TodayOrdersCard extends StatelessWidget {
  final int count;
  final int waiting;
  final VoidCallback onTap;

  const TodayOrdersCard({
    super.key,
    required this.count,
    required this.waiting,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: [
              AppColors.secondary.withValues(alpha: 0.45),
              AppColors.secondary,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.secondary.withValues(alpha: 0.3),
              blurRadius: 12,
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(
              Icons.room_service_rounded,
              size: 44,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Today's Orders",
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.primaryDeep,
                    ),
                  ),
                  Text(
                    '$count',
                    style: AppTextStyles.headlineLarge.copyWith(
                      color: AppColors.primaryDeep,
                    ),
                  ),
                  if (waiting > 0)
                    Text(
                      '$waiting waiting to be accepted',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.primaryDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_rounded,
              color: AppColors.primaryDeep,
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the four Home tiles (Preparing, Out for Delivery, Delivered, Total Earnings).
class DashboardStatTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const DashboardStatTile({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.all(12),
        decoration: dashboardCardDecoration(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 6),
            // One line, shrunk if needed, so a long label or big text scale can't push the
            // value out of the fixed-height tile.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: AppTextStyles.bodySmall),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: AppTextStyles.titleLarge),
            ),
          ],
        ),
      ),
    );
  }
}
