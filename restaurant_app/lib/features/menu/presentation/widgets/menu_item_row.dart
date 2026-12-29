import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../data/models/food_model.dart';
import '../providers/menu_provider.dart';
import '../screens/add_food_screen.dart';

/// One Menu Management row: photo (tap to upload, #85), name, veg mark, price, the edit
/// pencil (#126) and the availability switch (#23).
class MenuItemRow extends ConsumerWidget {
  final String restaurantId;
  final FoodModel food;

  const MenuItemRow({
    super.key,
    required this.restaurantId,
    required this.food,
  });

  /// The provider flips the switch optimistically and flips it back on failure, so the
  /// SnackBar is what tells the owner it didn't stick.
  Future<void> _setAvailable(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    try {
      await ref
          .read(menuProvider(restaurantId).notifier)
          .toggleAvailability(food.id, value);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typeColor = food.isVeg ? AppColors.vegGreen : AppColors.nonVegRed;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          DishPhoto(
            restaurantId: restaurantId,
            foodId: food.id,
            imageUrl: food.imageUrl,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.circle, size: 10, color: typeColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        food.name,
                        style: AppTextStyles.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  Formatters.currency(food.basePrice),
                  style: AppTextStyles.titleMedium,
                ),
                if (!food.isAvailable)
                  Text(
                    'Hidden from customers',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.error,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit dish',
            icon: const Icon(
              Icons.edit_outlined,
              color: AppColors.textSecondary,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    AddFoodScreen(restaurantId: restaurantId, food: food),
              ),
            ),
          ),
          Switch(
            value: food.isAvailable,
            activeThumbColor: AppColors.surface,
            activeTrackColor: AppColors.success,
            onChanged: (value) => _setAvailable(context, ref, value),
          ),
        ],
      ),
    );
  }
}

/// Dish thumbnail; tap to add or replace the photo (#85).
class DishPhoto extends ConsumerStatefulWidget {
  const DishPhoto({
    super.key,
    required this.restaurantId,
    required this.foodId,
    required this.imageUrl,
  });

  final String restaurantId;
  final String foodId;
  final String imageUrl;

  @override
  ConsumerState<DishPhoto> createState() => _DishPhotoState();
}

class _DishPhotoState extends ConsumerState<DishPhoto> {
  static const double _size = 64;
  bool _uploading = false;

  Future<void> _pickAndUpload() async {
    final result = await FilePicker.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final file = result?.files.single;
    if (file == null || file.bytes == null) return;
    setState(() => _uploading = true);
    try {
      await ref
          .read(menuProvider(widget.restaurantId).notifier)
          .uploadImage(widget.foodId, file.bytes!, file.name);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    final hasPhoto = widget.imageUrl.isNotEmpty;
    return Tooltip(
      message: hasPhoto ? 'Change photo' : 'Add photo',
      child: InkWell(
        onTap: _uploading ? null : _pickAndUpload,
        borderRadius: radius,
        child: SizedBox(
          width: _size,
          height: _size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasPhoto)
                AppNetworkImage(
                  url: widget.imageUrl,
                  width: _size,
                  height: _size,
                  borderRadius: radius,
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: radius,
                  ),
                  child: const Icon(
                    Icons.add_a_photo_outlined,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                ),
              if (_uploading)
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.7),
                    borderRadius: radius,
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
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
