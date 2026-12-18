import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../providers/checkout_provider.dart';

/// Checkout's "Have a coupon code?" block — a text field + apply button when
/// no coupon is active, or a green confirmation banner with a remove (x)
/// once one is applied. Validation happens server-side via
/// [CheckoutNotifier.applyCoupon] since only the backend knows usage limits.
class CouponSection extends ConsumerStatefulWidget {
  const CouponSection({super.key});

  @override
  ConsumerState<CouponSection> createState() => _CouponSectionState();
}

class _CouponSectionState extends ConsumerState<CouponSection> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(checkoutProvider);
    final coupon = state.appliedCoupon;

    if (coupon != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.vegGreen.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.vegGreen.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.local_offer_rounded,
              color: AppColors.vegGreen,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '"${coupon.code}" applied',
                    style: AppTextStyles.bodyMedium.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.vegGreen,
                    ),
                  ),
                  Text(
                    'You saved ₹${state.couponDiscount.toStringAsFixed(0)}',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: () =>
                  ref.read(checkoutProvider.notifier).removeCoupon(),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  hintText: 'Have a coupon code?',
                  prefixIcon: Icon(Icons.local_offer_outlined, size: 20),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              // Overrides the app theme's default 52px minimum button height
              // (rather than wrapping in a shorter SizedBox) — a fixed-height
              // SizedBox smaller than the theme's minimumSize produces
              // conflicting layout constraints and crashes the renderer.
              style: ElevatedButton.styleFrom(minimumSize: const Size(64, 48)),
              onPressed: state.isApplyingCoupon
                  ? null
                  : () {
                      final code = _controller.text.trim();
                      if (code.isNotEmpty)
                        ref.read(checkoutProvider.notifier).applyCoupon(code);
                    },
              child: state.isApplyingCoupon
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Apply'),
            ),
          ],
        ),
        if (state.couponError != null) ...[
          const SizedBox(height: 6),
          Text(
            state.couponError!,
            style: AppTextStyles.caption.copyWith(color: AppColors.error),
          ),
        ],
      ],
    );
  }
}
