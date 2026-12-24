import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/models/order_model.dart';

/// The white rounded card the Order History rows and Order Details sections sit on.
BoxDecoration orderCardDecoration() => BoxDecoration(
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

/// One colour per status so the list reads at a glance: gold waiting, orange in the
/// kitchen, maroon handed over, green delivered, red cancelled.
Color orderStatusColor(OrderStatus status) {
  switch (status) {
    case OrderStatus.placed:
      return AppColors.secondaryDark;
    case OrderStatus.accepted:
    case OrderStatus.preparing:
      return AppColors.warning;
    case OrderStatus.readyForPickup:
    case OrderStatus.outForDelivery:
      return AppColors.primary;
    case OrderStatus.delivered:
      return AppColors.success;
    case OrderStatus.cancelled:
      return AppColors.error;
  }
}

/// Small tinted pill with the status label ("Preparing", "Delivered"…).
class OrderStatusBadge extends StatelessWidget {
  final OrderStatus status;

  /// Bigger and solid for the Order Details header.
  final bool large;

  const OrderStatusBadge({super.key, required this.status, this.large = false});

  @override
  Widget build(BuildContext context) {
    final color = orderStatusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 18 : 8,
        vertical: large ? 6 : 3,
      ),
      decoration: BoxDecoration(
        color: large ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: (large ? AppTextStyles.labelLarge : AppTextStyles.caption)
            .copyWith(
              color: large ? AppColors.surface : color,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
