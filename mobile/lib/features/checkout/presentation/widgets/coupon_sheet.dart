import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../data/models/coupon_model.dart';
import '../providers/checkout_provider.dart';
import '../providers/coupon_repository_provider.dart';

/// Opens Checkout's coupon sheet: a code field plus the offers for [restaurantId]
/// (platform coupons and the restaurant's own, #53). Closes itself once #54 accepts
/// a coupon; a refusal stays on the sheet as the server's message.
Future<void> showCouponSheet(
  BuildContext context, {
  required String restaurantId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => CouponSheet(restaurantId: restaurantId),
  );
}

class CouponSheet extends ConsumerStatefulWidget {
  const CouponSheet({super.key, required this.restaurantId});

  final String restaurantId;

  @override
  ConsumerState<CouponSheet> createState() => _CouponSheetState();
}

class _CouponSheetState extends ConsumerState<CouponSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply(String code) async {
    final applied = await ref.read(checkoutProvider.notifier).applyCoupon(code);
    if (applied && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final checkout = ref.watch(checkoutProvider);
    final subtotal = ref.watch(cartProvider.select((c) => c.subtotal));
    final offers = ref.watch(availableCouponsProvider(widget.restaurantId));

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Text('Apply coupon', style: AppTextStyles.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        onSubmitted: _apply,
                        decoration: const InputDecoration(
                          hintText: 'Enter coupon code',
                          prefixIcon: Icon(
                            Icons.local_offer_outlined,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      // Overrides the theme's 52px minimum height (a smaller fixed
                      // SizedBox would conflict with it and crash the renderer).
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(64, 48),
                      ),
                      onPressed: checkout.isApplyingCoupon
                          ? null
                          : () => _apply(_controller.text),
                      child: checkout.isApplyingCoupon
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.surface,
                              ),
                            )
                          : const Text('Apply'),
                    ),
                  ],
                ),
              ),
              if (checkout.couponError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text(
                    checkout.couponError!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text(
                  'Available offers',
                  style: AppTextStyles.titleMedium,
                ),
              ),
              Flexible(
                child: offers.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: LoadingIndicator(size: 24),
                  ),
                  error: (e, _) => ErrorView(
                    failure: Failure.fromException(e),
                    onRetry: () => ref.invalidate(
                      availableCouponsProvider(widget.restaurantId),
                    ),
                  ),
                  data: (coupons) => coupons.isEmpty
                      ? const EmptyView(
                          icon: Icons.local_offer_outlined,
                          title: 'No offers right now',
                          message: 'Have a code? Enter it above.',
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: coupons.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) => _OfferCard(
                            coupon: coupons[i],
                            shortfall: coupons[i].shortfall(subtotal),
                            enabled: !checkout.isApplyingCoupon,
                            onApply: () => _apply(coupons[i].code),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.coupon,
    required this.shortfall,
    required this.enabled,
    required this.onApply,
  });

  final CouponModel coupon;

  /// How much more the cart needs to qualify; 0 when it already does.
  final double shortfall;
  final bool enabled;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final qualifies = shortfall <= 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.chipBackground,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        coupon.code,
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    if (coupon.isRestaurantOffer)
                      Text(
                        'Restaurant offer',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.secondaryDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  coupon.discountLabel,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (coupon.description.isNotEmpty)
                  Text(
                    coupon.description,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                if (coupon.minOrderValue > 0)
                  Text(
                    qualifies
                        ? 'On orders above ${Formatters.currency(coupon.minOrderValue)}'
                        : 'Add ${Formatters.currency(shortfall)} more to use this',
                    style: AppTextStyles.caption.copyWith(
                      color: qualifies
                          ? AppColors.textSecondary
                          : AppColors.warning,
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: enabled && qualifies ? onApply : null,
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }
}
