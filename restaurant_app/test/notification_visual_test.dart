import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/theme/app_colors.dart';
import 'package:garuda_partner/features/notifications/presentation/widgets/notification_visual.dart';

void main() {
  test('every owner notification type has its own icon', () {
    const types = [
      'order_received',
      'order_cancelled',
      'rider_picked_up',
      'order_delivered',
      'restaurant_approved',
      'restaurant_rejected',
      'document_approved',
      'document_rejected',
      'welcome',
    ];
    final fallback = NotificationVisual.forType('something_new');
    for (final type in types) {
      expect(
        NotificationVisual.forType(type).icon,
        isNot(fallback.icon),
        reason: type,
      );
    }
  });

  test('good news is green, bad news red, unknown types fall back to info', () {
    expect(
      NotificationVisual.forType('order_delivered').color,
      AppColors.success,
    );
    expect(
      NotificationVisual.forType('order_cancelled').color,
      AppColors.error,
    );
    expect(
      NotificationVisual.forType('document_rejected').color,
      AppColors.error,
    );
    final unknown = NotificationVisual.forType('payout_sent');
    expect(unknown.icon, Icons.info_rounded);
    expect(unknown.color, AppColors.primary);
  });
}
