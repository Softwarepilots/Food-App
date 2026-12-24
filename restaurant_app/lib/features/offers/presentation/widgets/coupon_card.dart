import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/coupon_model.dart';

/// Pure text rules for an offer card, kept out of the widget so they can be unit-tested.
class CouponDisplay {
  CouponDisplay._();

  /// "20% OFF" / "₹100 OFF", as on the mock's coupon cards.
  static String headline(CouponModel c) {
    if (c.discountType == DiscountType.percentage) {
      final v = c.discountValue;
      final text = v == v.roundToDouble()
          ? v.round().toString()
          : v.toStringAsFixed(1);
      return '$text% OFF';
    }
    return '${Formatters.currencyShort(c.discountValue)} OFF';
  }

  /// "Min Order ₹299 · Up to ₹100", or "No minimum order".
  static String terms(CouponModel c) {
    final parts = <String>[
      c.minOrderValue > 0
          ? 'Min Order ${Formatters.currencyShort(c.minOrderValue)}'
          : 'No minimum order',
      if (c.discountType == DiscountType.percentage &&
          c.maxDiscountAmount != null)
        'Up to ${Formatters.currencyShort(c.maxDiscountAmount!)}',
    ];
    return parts.join(' · ');
  }

  /// "Valid till 31 Dec 2026 · Used 4 times", or "Expired 2 Dec 2026 · …".
  static String footer(CouponModel c, DateTime now) {
    final until = c.validUntil;
    final validity = until == null
        ? 'No end date'
        : c.isExpired(now)
        ? 'Expired ${Formatters.date(until)}'
        : 'Valid till ${Formatters.date(until)}';
    final used = c.usageLimit == null
        ? 'Used ${c.timesUsed} ${c.timesUsed == 1 ? 'time' : 'times'}'
        : 'Used ${c.timesUsed}/${c.usageLimit}';
    return '$validity · $used';
  }
}

/// One offer on Discount Coupons: the discount, its terms and code, and the on/off switch
/// (#101) where the mock has "Apply" (owners manage offers; customers apply them).
class CouponCard extends StatelessWidget {
  final CouponModel coupon;
  final bool isUpdating;
  final ValueChanged<bool> onActiveChanged;

  const CouponCard({
    super.key,
    required this.coupon,
    required this.isUpdating,
    required this.onActiveChanged,
  });

  @override
  Widget build(BuildContext context) {
    final expired = coupon.isExpired(DateTime.now());
    final live = coupon.isActive && !expired;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: live ? AppColors.secondary : AppColors.divider,
          width: live ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  CouponDisplay.headline(coupon),
                  style: AppTextStyles.headlineSmall.copyWith(
                    color: live ? AppColors.primary : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  CouponDisplay.terms(coupon),
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.chipBackground,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    coupon.code,
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.primaryDark,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  CouponDisplay.footer(coupon, DateTime.now()),
                  style: AppTextStyles.caption.copyWith(
                    color: expired ? AppColors.error : null,
                  ),
                ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                key: Key('offer-active-${coupon.id}'),
                value: coupon.isActive,
                activeTrackColor: AppColors.success,
                onChanged: isUpdating ? null : onActiveChanged,
              ),
              Text(
                coupon.isActive ? 'Active' : 'Off',
                style: AppTextStyles.caption,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
