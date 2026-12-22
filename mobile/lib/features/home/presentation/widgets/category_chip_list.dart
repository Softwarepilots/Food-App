import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/pressable_scale.dart';
import '../../../restaurants/data/models/restaurant_model.dart';

/// Home "What's on your mind?": a Swiggy-style row of round food tiles, two rows deep,
/// scrolling sideways. A tile shows the category's `icon_url` photo when it has one,
/// otherwise a large food emoji. Tapping filters the restaurant list (#13 `?category=`).
class CategoryChipList extends StatelessWidget {
  final List<RestaurantCategoryModel> categories;
  final String? selectedSlug;
  final void Function(RestaurantCategoryModel category) onTap;

  const CategoryChipList({
    super.key,
    required this.categories,
    required this.onTap,
    this.selectedSlug,
  });

  static const double _tile = 76;
  static const double _itemWidth = 86;
  static const double _itemHeight = 112;

  /// Emoji per seeded category slug (backend migration 0007). Unknown slugs get a plate.
  static const Map<String, String> _emoji = {
    'biryani': '🍛',
    'south-indian': '🥞',
    'north-indian': '🍲',
    'chinese': '🍜',
    'seafood': '🦐',
    'pizza': '🍕',
    'burgers': '🍔',
    'rolls': '🌯',
    'tiffin': '🫓',
    'meals': '🍱',
    'desserts': '🍨',
    'beverages': '🥤',
  };

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) return const SizedBox.shrink();

    // One row when there are only a few; two rows (like Swiggy) otherwise.
    final rows = categories.length > 5 ? 2 : 1;
    return SizedBox(
      height: _itemHeight * rows + (rows - 1) * 8,
      child: GridView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: rows,
          mainAxisSpacing: 4,
          crossAxisSpacing: 8,
          childAspectRatio: _itemHeight / _itemWidth,
        ),
        itemCount: categories.length,
        itemBuilder: (context, index) {
          final category = categories[index];
          final selected =
              category.slug.isNotEmpty && category.slug == selectedSlug;
          return _CategoryTile(
            category: category,
            emoji: _emoji[category.slug] ?? '🍽️',
            selected: selected,
            size: _tile,
            onTap: () => onTap(category),
          );
        },
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final RestaurantCategoryModel category;
  final String emoji;
  final bool selected;
  final double size;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.emoji,
    required this.selected,
    required this.size,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (category.iconUrl ?? '').isNotEmpty;
    return PressableScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: size,
              height: size,
              padding: EdgeInsets.all(selected ? 3 : 0),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppColors.primary : Colors.transparent,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadow,
                    blurRadius: selected ? 12 : 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: hasPhoto
                      ? null
                      : RadialGradient(
                          colors: [
                            AppColors.surface,
                            AppColors.chipBackground,
                            AppColors.secondary.withValues(alpha: 0.35),
                          ],
                          stops: const [0.0, 0.65, 1.0],
                        ),
                ),
                child: hasPhoto
                    ? AppNetworkImage(
                        url: category.iconUrl!,
                        width: size,
                        height: size,
                      )
                    : Padding(
                        padding: EdgeInsets.all(size * 0.18),
                        // FittedBox scales the emoji to the circle, no fixed font size.
                        child: FittedBox(child: Text(emoji)),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              category.name,
              style: selected
                  ? AppTextStyles.caption.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    )
                  : AppTextStyles.caption.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
