import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../data/models/coupon_model.dart';
import 'coupon_card.dart';

/// The mock's maroon "Flat 30% OFF on All Orders" banner at the top of Create Offer,
/// showing the offer as it is being typed.
class OfferPreviewBanner extends StatelessWidget {
  final DiscountType type;
  final double? value;

  const OfferPreviewBanner({super.key, required this.type, this.value});

  @override
  Widget build(BuildContext context) {
    final v = value;
    final headline = v == null || v <= 0
        ? 'Your offer'
        : 'Flat ${CouponDisplay.headline(CouponModel(id: '', code: '', discountType: type, discountValue: v, minOrderValue: 0, isActive: true))}';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppColors.primaryDeep, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: AppTextStyles.headlineSmall.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'on orders from your restaurant',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.surface,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.local_offer_rounded,
            color: AppColors.secondary,
            size: 44,
          ),
        ],
      ),
    );
  }
}
