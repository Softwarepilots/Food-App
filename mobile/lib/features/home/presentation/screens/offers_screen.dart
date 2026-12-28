import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../checkout/data/models/coupon_model.dart';
import '../../../checkout/presentation/providers/coupon_repository_provider.dart';

/// Home → Offers (#121): every live coupon. Garuda's own work at any restaurant; a
/// restaurant's offer opens that restaurant. Codes are applied at Checkout, where #54
/// checks them (this screen only shows them).
class OffersScreen extends ConsumerWidget {
  const OffersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offersAsync = ref.watch(liveOffersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Offers')),
      body: offersAsync.when(
        loading: () => const LoadingIndicator(),
        error: (error, _) => ErrorView(
          failure: Failure.fromException(error),
          onRetry: () => ref.invalidate(liveOffersProvider),
        ),
        data: (offers) {
          if (offers.isEmpty) {
            return const EmptyView(
              title: 'No offers right now',
              message: 'New offers from Garuda and your favourite restaurants show up here.',
              icon: Icons.local_offer_outlined,
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(liveOffersProvider),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: offers.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _OfferCard(offer: offers[index]),
            ),
          );
        },
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  final CouponModel offer;

  const _OfferCard({required this.offer});

  void _copyCode(BuildContext context) {
    Clipboard.setData(ClipboardData(text: offer.code));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${offer.code} copied. Apply it at checkout.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final restaurantId = offer.restaurantId;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: restaurantId == null
            ? null
            : () => context.push(RoutePaths.restaurantDetail(restaurantId)),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Badge(offer: offer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(offer.discountLabel, style: AppTextStyles.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          restaurantId == null
                              ? 'On every restaurant'
                              : 'At ${offer.restaurantName ?? 'this restaurant'}',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (restaurantId != null)
                    const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                ],
              ),
              if (offer.description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(offer.description, style: AppTextStyles.bodyMedium),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      offer.minOrderValue > 0
                          ? 'Min order ${Formatters.currency(offer.minOrderValue)}'
                          : 'No minimum order',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _copyCode(context),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(offer.code),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The restaurant's photo for its own offer; a gold offer tag for Garuda's.
class _Badge extends StatelessWidget {
  final CouponModel offer;

  const _Badge({required this.offer});

  @override
  Widget build(BuildContext context) {
    final image = offer.restaurantImageUrl;
    if (offer.restaurantId != null && image != null && image.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AppNetworkImage(url: image, width: 48, height: 48),
      );
    }
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.chipBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.local_offer, color: AppColors.primary),
    );
  }
}
