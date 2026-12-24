import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/pressable_scale.dart';
import '../../../restaurants/data/models/restaurant_model.dart';

/// Home "What's on your mind?": a cream card holding a five-column grid of food tiles.
/// It shows two rows at first, and "See all" expands it to every category. A tile shows
/// the category's `icon_url` photo (set by admins, A13) when it has one, otherwise a
/// large food emoji. Tapping a tile filters the restaurant list (#13 `?category=`).
class CategoryChipList extends StatefulWidget {
  final List<RestaurantCategoryModel> categories;
  final String? selectedSlug;
  final void Function(RestaurantCategoryModel category) onTap;

  const CategoryChipList({
    super.key,
    required this.categories,
    required this.onTap,
    this.selectedSlug,
  });

  @override
  State<CategoryChipList> createState() => _CategoryChipListState();
}

class _CategoryChipListState extends State<CategoryChipList> {
  static const int _columns = 5;
  static const int _collapsedCount = _columns * 2;

  bool _expanded = false;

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
    final categories = widget.categories;
    if (categories.isEmpty) return const SizedBox.shrink();

    final canExpand = categories.length > _collapsedCount;
    final visible = _expanded || !canExpand
        ? categories
        : categories.take(_collapsedCount).toList();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.chipBackground.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.restaurant_menu_rounded,
                color: AppColors.primary,
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "What's on your mind?",
                  style: AppTextStyles.titleLarge,
                ),
              ),
              if (canExpand)
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _expanded ? 'Show less' : 'See all',
                        style: AppTextStyles.labelLarge.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.arrow_forward_rounded,
                        color: AppColors.primary,
                        size: 18,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: _columns,
                mainAxisSpacing: 8,
                crossAxisSpacing: 6,
                childAspectRatio: 0.72,
              ),
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final category = visible[index];
                return _CategoryTile(
                  category: category,
                  emoji: _emoji[category.slug] ?? '🍽️',
                  selected:
                      category.slug.isNotEmpty &&
                      category.slug == widget.selectedSlug,
                  onTap: () => widget.onTap(category),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final RestaurantCategoryModel category;
  final String emoji;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.category,
    required this.emoji,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasPhoto = (category.iconUrl ?? '').isNotEmpty;
    return PressableScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.surface,
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadow,
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ClipOval(
                      child: hasPhoto
                          ? AppNetworkImage(url: category.iconUrl!)
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  colors: [
                                    AppColors.surface,
                                    AppColors.chipBackground,
                                    AppColors.secondary.withValues(alpha: 0.35),
                                  ],
                                  stops: const [0.0, 0.65, 1.0],
                                ),
                              ),
                              // FittedBox scales the emoji to the circle, no fixed font size.
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: FittedBox(child: Text(emoji)),
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 30,
                  child: Center(
                    child: Text(
                      category.name,
                      style: AppTextStyles.caption.copyWith(
                        color: selected
                            ? AppColors.primary
                            : AppColors.textPrimary,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        height: 1.15,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
