import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../providers/offers_provider.dart';
import '../widgets/coupon_card.dart';

/// Discount Coupons: the restaurant's own offers (#99) with an on/off switch each (#101).
/// Customers see the active ones at checkout for this restaurant only.
class OffersScreen extends ConsumerWidget {
  const OffersScreen({super.key});

  Future<void> _setActive(
    BuildContext context,
    WidgetRef ref,
    String id,
    bool value,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(offersProvider.notifier).setActive(id, value);
    } catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(Failure.fromException(e).message)),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(offersProvider);
    final notifier = ref.read(offersProvider.notifier);

    // A failed refresh keeps the list on screen and says why.
    ref.listen(offersProvider, (prev, next) {
      if (next.failure != null &&
          prev?.failure != next.failure &&
          next.hasLoaded) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.failure!.message)));
      }
    });

    void openCreate() => context.push(RoutePaths.createOffer);

    final Widget body;
    if (!state.hasLoaded && state.failure != null) {
      body = ErrorView(failure: state.failure!, onRetry: notifier.load);
    } else if (!state.hasLoaded) {
      body = const LoadingIndicator();
    } else if (state.coupons.isEmpty) {
      body = RefreshIndicator(
        onRefresh: notifier.load,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: EmptyView(
                title: 'No offers yet',
                message:
                    'Create a coupon to bring in more orders. Only your restaurant\'s customers can use it.',
                icon: Icons.local_offer_outlined,
                action: SizedBox(
                  width: 240,
                  child: AppButton(
                    label: 'Create Offer',
                    onPressed: openCreate,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: notifier.load,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          itemCount: state.coupons.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            if (i == 0) return const _YourCouponsBanner();
            final coupon = state.coupons[i - 1];
            return CouponCard(
              coupon: coupon,
              isUpdating: state.updatingIds.contains(coupon.id),
              onActiveChanged: (v) => _setActive(context, ref, coupon.id, v),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Discount Coupons'),
      body: body,
      floatingActionButton: state.coupons.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: openCreate,
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.surface,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create Offer'),
            ),
    );
  }
}

/// The mock's maroon "Your Coupons" strip above the list.
class _YourCouponsBanner extends StatelessWidget {
  const _YourCouponsBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [AppColors.primaryDeep, AppColors.primary],
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_offer_rounded, color: AppColors.secondary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Your Coupons',
              style: AppTextStyles.titleMedium.copyWith(
                color: AppColors.secondary,
              ),
            ),
          ),
          Text(
            'Switch off to pause',
            style: AppTextStyles.caption.copyWith(color: AppColors.surface),
          ),
        ],
      ),
    );
  }
}
