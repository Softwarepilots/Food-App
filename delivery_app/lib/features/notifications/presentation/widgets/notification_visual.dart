import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// The icon and tint for a notification type. Unknown types (the server may add new ones)
/// fall back to a neutral info icon rather than failing.
class NotificationVisual {
  final IconData icon;
  final Color color;

  const NotificationVisual(this.icon, this.color);

  static NotificationVisual forType(String notificationType) {
    switch (notificationType) {
      case 'order_available':
        return const NotificationVisual(
          Icons.notifications_active_rounded,
          AppColors.secondary,
        );
      case 'delivery_completed':
        return const NotificationVisual(
          Icons.check_circle_rounded,
          AppColors.success,
        );
      case 'account_verified':
        return const NotificationVisual(
          Icons.card_giftcard_rounded,
          AppColors.warning,
        );
      case 'welcome':
        return const NotificationVisual(
          Icons.favorite_rounded,
          AppColors.error,
        );
      default:
        return const NotificationVisual(Icons.info_rounded, AppColors.primary);
    }
  }
}
