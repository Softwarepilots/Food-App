import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_model.dart';
import 'new_order_widgets.dart';

/// The body of New Order Request, sized to be read at a glance on a bike: trip pay in a
/// card, then Pickup / Drop with dark 16 pt text, then what to collect, highlighted.
class NewOrderDetails extends StatelessWidget {
  final OrderModel order;

  const NewOrderDetails({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final minutes = order.minutesUntilEstimatedDelivery();
    final itemCount = order.items.fold<int>(0, (sum, i) => sum + i.quantity);
    final isCod = order.paymentMethod == 'cod';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Card(
            child: Column(
              children: [
                Text(
                  'Trip pay',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  Formatters.currency(order.tripPay),
                  style: AppTextStyles.displayLarge.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                if (minutes != null) ...[
                  const SizedBox(height: 8),
                  DeliveryWithinChip(minutes: minutes),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Card(
            child: Column(
              children: [
                _Stop(
                  icon: Icons.storefront_rounded,
                  label: 'PICKUP',
                  text: order.restaurantName,
                  bold: true,
                ),
                if (order.deliveryAddressText.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Divider(height: 1, color: AppColors.divider),
                  ),
                  _Stop(
                    icon: Icons.location_on_rounded,
                    label: 'DROP',
                    text: order.deliveryAddressText,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isCod
                  ? AppColors.warning.withValues(alpha: 0.12)
                  : AppColors.success.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isCod ? AppColors.warning : AppColors.success,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isCod ? Icons.payments_rounded : Icons.verified_rounded,
                  color: isCod ? AppColors.warning : AppColors.success,
                  size: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isCod
                        ? 'Collect ${Formatters.currency(order.totalAmount)} cash'
                        : 'Paid online · no cash',
                    style: AppTextStyles.titleLarge.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  '$itemCount item${itemCount == 1 ? '' : 's'}',
                  style: AppTextStyles.labelLarge.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;

  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

/// One stop: a maroon icon, a small grey label, then the name / address in dark 16 pt.
class _Stop extends StatelessWidget {
  final IconData icon;
  final String label;
  final String text;
  final bool bold;

  const _Stop({
    required this.icon,
    required this.label,
    required this.text,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.primary, size: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.labelLarge.copyWith(
                  color: AppColors.textSecondary,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style:
                    (bold ? AppTextStyles.titleLarge : AppTextStyles.bodyLarge)
                        .copyWith(color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
