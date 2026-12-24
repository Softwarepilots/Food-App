import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// The icon and tint for a restaurant owner's notification type. Unknown types (the
/// server may add new ones) fall back to a neutral info icon rather than failing.
class NotificationVisual {
  final IconData icon;
  final Color color;

  const NotificationVisual(this.icon, this.color);

  static NotificationVisual forType(String notificationType) {
    switch (notificationType) {
      case 'order_received':
        return const NotificationVisual(
          Icons.notifications_active_rounded,
          AppColors.secondary,
        );
      case 'order_cancelled':
        return const NotificationVisual(Icons.cancel_rounded, AppColors.error);
      case 'rider_picked_up':
        return const NotificationVisual(
          Icons.delivery_dining_rounded,
          AppColors.warning,
        );
      case 'order_delivered':
        return const NotificationVisual(
          Icons.check_circle_rounded,
          AppColors.success,
        );
      case 'restaurant_approved':
        return const NotificationVisual(
          Icons.verified_rounded,
          AppColors.success,
        );
      case 'restaurant_rejected':
        return const NotificationVisual(
          Icons.store_mall_directory_rounded,
          AppColors.error,
        );
      case 'document_approved':
        return const NotificationVisual(Icons.task_rounded, AppColors.success);
      case 'document_rejected':
        return const NotificationVisual(
          Icons.description_rounded,
          AppColors.error,
        );
      case 'welcome':
        return const NotificationVisual(
          Icons.celebration_rounded,
          AppColors.primary,
        );
      default:
        return const NotificationVisual(Icons.info_rounded, AppColors.primary);
    }
  }
}
