import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../data/models/food_model.dart';
import 'food_reviews_section.dart';
import 'veg_indicator.dart';

/// Opens a dish's quick view over the menu (Swiggy style) instead of a new page, so a
/// stray tap on a card never takes the customer away from the menu. [onAdd] / [onRemove]
/// are the menu card's own cart actions, so the single-restaurant rule and the
/// replace-cart dialog behave exactly as on the card.
Future<void> showFoodQuickView(
  BuildContext context, {
  required FoodModel food,
  required String restaurantId,
  required VoidCallback onAdd,
  required VoidCallback onRemove,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (_) => FoodQuickViewSheet(
      food: food,
      restaurantId: restaurantId,
      onAdd: onAdd,
      onRemove: onRemove,
    ),
  );
}

class FoodQuickViewSheet extends ConsumerWidget {
  final FoodModel food;
  final String restaurantId;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  const FoodQuickViewSheet({
    super.key,
    required this.food,
    required this.restaurantId,
    required this.onAdd,
    required this.onRemove,
  });

  /// Dishes with sizes or add-ons leave the sheet for their details page (chosen there).
  bool get _needsChoices => food.variants.isNotEmpty || food.addons.isNotEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final quantity = cart.restaurantId != restaurantId
        ? 0
        : cart.items
              .where((item) => item.food.id == food.id)
              .fold(0, (sum, item) => sum + item.quantity);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    final description = food.description?.trim() ?? '';

    void add() {
      if (_needsChoices) Navigator.of(context).pop();
      onAdd();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: 'Close',
          child: Material(
            color: AppColors.textPrimary.withValues(alpha: 0.75),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).pop(),
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Icon(
                  Icons.close_rounded,
                  color: AppColors.surface,
                  size: 28,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Material(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 1.5,
                    child: Opacity(
                      opacity: food.isOrderable ? 1 : 0.5,
                      child: AppNetworkImage(
                        url: food.displayImageUrl,
                        width: double.infinity,
                        height: double.infinity,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            VegIndicator(isVeg: food.isVeg, size: 16),
                            if (food.isBestseller) ...[
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.star_outline_rounded,
                                size: 16,
                                color: AppColors.warning,
                              ),
                              Text(
                                'Bestseller',
                                style: AppTextStyles.labelLarge.copyWith(
                                  color: AppColors.warning,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    food.name,
                                    style: AppTextStyles.headlineSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Text(
                                        Formatters.currency(
                                          food.pricing.finalPrice,
                                        ),
                                        style: AppTextStyles.titleMedium,
                                      ),
                                      if (food.pricing.hasDiscount) ...[
                                        const SizedBox(width: 8),
                                        Text(
                                          Formatters.currency(
                                            food.pricing.unitPrice,
                                          ),
                                          style: AppTextStyles.bodySmall
                                              .copyWith(
                                                color: AppColors.textSecondary,
                                                decoration:
                                                    TextDecoration.lineThrough,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            _SheetAddButton(
                              quantity: quantity,
                              orderable: food.isOrderable,
                              customisable: _needsChoices,
                              onAdd: add,
                              onRemove: onRemove,
                            ),
                          ],
                        ),
                        if (food.totalReviews > 0) ...[
                          const SizedBox(height: 10),
                          _RatingChip(
                            rating: food.averageRating,
                            count: food.totalReviews,
                          ),
                        ],
                        if (description.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            description,
                            style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                        if (food.totalReviews > 0) ...[
                          const SizedBox(height: 20),
                          FoodReviewsSection(food: food),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RatingChip extends StatelessWidget {
  final double rating;
  final int count;

  const _RatingChip({required this.rating, required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.vegGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 14, color: AppColors.vegGreen),
          const SizedBox(width: 3),
          Text(
            '${rating.toStringAsFixed(1)} ($count)',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.vegGreen,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// ADD, or − qty + once the dish is in the cart; "Unavailable" when it can't be ordered.
class _SheetAddButton extends StatelessWidget {
  final int quantity;
  final bool orderable;
  final bool customisable;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  const _SheetAddButton({
    required this.quantity,
    required this.orderable,
    required this.customisable,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (!orderable) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          'Unavailable',
          style: AppTextStyles.labelLarge.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      );
    }
    if (quantity == 0) {
      return SizedBox(
        width: 120,
        height: 44,
        child: OutlinedButton(
          onPressed: onAdd,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(
            customisable ? 'ADD +' : 'ADD',
            style: AppTextStyles.titleMedium.copyWith(
              color: AppColors.vegGreen,
            ),
          ),
        ),
      );
    }
    return Container(
      width: 120,
      height: 44,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            tooltip: 'Remove one',
            onPressed: onRemove,
            icon: const Icon(Icons.remove, color: AppColors.surface, size: 18),
          ),
          Text(
            '$quantity',
            style: AppTextStyles.titleMedium.copyWith(color: AppColors.surface),
          ),
          IconButton(
            tooltip: 'Add one more',
            onPressed: onAdd,
            icon: const Icon(Icons.add, color: AppColors.surface, size: 18),
          ),
        ],
      ),
    );
  }
}
