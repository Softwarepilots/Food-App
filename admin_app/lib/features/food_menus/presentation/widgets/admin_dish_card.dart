import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/food_menu_model.dart';

/// One dish on the A12 menu editor: photo (tap to upload/replace), price, availability
/// switch, edit and delete. `busy` disables the actions while a request for it runs.
class AdminDishCard extends StatelessWidget {
  final AdminFoodModel food;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onUploadPhoto;
  final ValueChanged<bool> onToggleAvailable;

  const AdminDishCard({
    super.key,
    required this.food,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
    required this.onUploadPhoto,
    required this.onToggleAvailable,
  });

  @override
  Widget build(BuildContext context) {
    final hasDiscount = food.discountAmount > 0;
    return Container(
      width: 360,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Opacity(
        opacity: food.isAvailable ? 1 : 0.6,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Photo(url: food.imageUrl, busy: busy, onTap: busy ? null : onUploadPhoto),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _FoodTypeDot(isVegetarian: food.isVegetarian),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          food.name,
                          style: AppTextStyles.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        Formatters.currency(food.priceAfterDiscount),
                        style: AppTextStyles.bodyMedium.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (hasDiscount)
                        Text(
                          Formatters.currency(food.basePrice),
                          style: AppTextStyles.caption.copyWith(decoration: TextDecoration.lineThrough),
                        ),
                      if (food.isBestseller)
                        Text(
                          '★ Bestseller',
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.ratingGold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  if (food.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      food.description,
                      style: AppTextStyles.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      SizedBox(
                        height: 28,
                        child: FittedBox(
                          child: Switch(value: food.isAvailable, onChanged: busy ? null : onToggleAvailable),
                        ),
                      ),
                      Text(food.isAvailable ? 'Available' : 'Unavailable', style: AppTextStyles.caption),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Edit dish',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: busy ? null : onEdit,
                      ),
                      IconButton(
                        tooltip: 'Delete dish',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                        onPressed: busy ? null : onDelete,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  final String? url;
  final bool busy;
  final VoidCallback? onTap;

  const _Photo({required this.url, required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final hasPhoto = url != null && url!.isNotEmpty;
    return Tooltip(
      message: hasPhoto ? 'Replace photo' : 'Add photo',
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: SizedBox(
          width: 92,
          height: 92,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasPhoto)
                AppNetworkImage(url: url, width: 92, height: 92, borderRadius: radius)
              else
                Container(
                  decoration: BoxDecoration(color: AppColors.chipBackground, borderRadius: radius),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add_a_photo_outlined, color: AppColors.textSecondary),
                      const SizedBox(height: 4),
                      Text('Add photo', style: AppTextStyles.caption),
                    ],
                  ),
                ),
              if (hasPhoto)
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                    child: const Icon(Icons.photo_camera_outlined, size: 16, color: AppColors.primary),
                  ),
                ),
              if (busy)
                Container(
                  decoration: BoxDecoration(color: AppColors.surface.withValues(alpha: 0.7), borderRadius: radius),
                  child: const Center(
                    child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FoodTypeDot extends StatelessWidget {
  final bool isVegetarian;

  const _FoodTypeDot({required this.isVegetarian});

  @override
  Widget build(BuildContext context) {
    final color = isVegetarian ? AppColors.vegGreen : AppColors.nonVegRed;
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Center(
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}
