import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';

/// Shows the cart's item subtotal only — delivery fee, taxes, and any
/// coupon discount are computed server-side at checkout since they depend
/// on the delivery address and live restaurant charges. Checkout passes
/// [discount] once a coupon is applied: #54's preview, display-only, since the
/// server prices the order itself (#24).
class CartSummary extends StatelessWidget {
  final double subtotal;
  final int itemCount;
  final double discount;
  final String? couponCode;

  const CartSummary({
    super.key,
    required this.subtotal,
    required this.itemCount,
    this.discount = 0,
    this.couponCode,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bill summary', style: AppTextStyles.titleMedium),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Item total ($itemCount item${itemCount > 1 ? 's' : ''})',
                style: AppTextStyles.bodyMedium,
              ),
              Text(
                Formatters.currency(subtotal),
                style: AppTextStyles.bodyMedium,
              ),
            ],
          ),
          if (discount > 0) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  couponCode != null
                      ? 'Coupon ($couponCode)'
                      : 'Coupon discount',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.success,
                  ),
                ),
                Text(
                  '- ${Formatters.currency(discount)}',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text(
            discount > 0
                ? 'Delivery fee and taxes are added when you place the order.'
                : 'Delivery fee, taxes, and discounts are calculated at checkout.',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const Divider(height: 24, color: AppColors.divider),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('To pay', style: AppTextStyles.titleMedium),
              Text(
                Formatters.currency(
                  discount > subtotal ? 0 : subtotal - discount,
                ),
                style: AppTextStyles.titleMedium,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
