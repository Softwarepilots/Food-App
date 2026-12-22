import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../providers/menu_provider.dart';
import 'add_food_screen.dart';

class MenuListScreen extends ConsumerWidget {
  const MenuListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurant = ref.watch(myRestaurantProvider).value;
    if (restaurant == null) {
      return const Scaffold(
        body: Center(child: Text('Set up your restaurant first.')),
      );
    }

    final menuAsync = ref.watch(menuProvider(restaurant.id));

    return Scaffold(
      appBar: AppBar(title: const Text('Menu')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.primary,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AddFoodScreen(restaurantId: restaurant.id),
          ),
        ),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: menuAsync.when(
        loading: () => const LoadingIndicator(),
        error: (error, _) => ErrorView(
          failure: Failure.fromException(error),
          onRetry: () =>
              ref.read(menuProvider(restaurant.id).notifier).refresh(),
        ),
        data: (foods) {
          if (foods.isEmpty) {
            return const EmptyView(
              title: 'No dishes yet',
              message: 'Tap + to add your first menu item.',
              icon: Icons.restaurant_menu_outlined,
            );
          }
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(menuProvider(restaurant.id).notifier).refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: foods.length,
              separatorBuilder: (_, _) =>
                  const Divider(color: AppColors.divider, height: 1),
              itemBuilder: (context, index) {
                final food = foods[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      _DishPhoto(
                        restaurantId: restaurant.id,
                        foodId: food.id,
                        imageUrl: food.imageUrl,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              food.name,
                              style: AppTextStyles.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              Formatters.currency(food.basePrice),
                              style: AppTextStyles.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        activeThumbColor: AppColors.primary,
                        value: food.isAvailable,
                        onChanged: (value) async {
                          try {
                            await ref
                                .read(menuProvider(restaurant.id).notifier)
                                .toggleAvailability(food.id, value);
                          } catch (e) {
                            if (!context.mounted) return;
                            final failure = Failure.fromException(e);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(failure.message)),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Dish thumbnail; tap to add or replace the photo (#85).
class _DishPhoto extends ConsumerStatefulWidget {
  const _DishPhoto({
    required this.restaurantId,
    required this.foodId,
    required this.imageUrl,
  });

  final String restaurantId;
  final String foodId;
  final String imageUrl;

  @override
  ConsumerState<_DishPhoto> createState() => _DishPhotoState();
}

class _DishPhotoState extends ConsumerState<_DishPhoto> {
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
    final radius = BorderRadius.circular(10);
    final hasPhoto = widget.imageUrl.isNotEmpty;
    return Tooltip(
      message: hasPhoto ? 'Change photo' : 'Add photo',
      child: InkWell(
        onTap: _uploading ? null : _pickAndUpload,
        borderRadius: radius,
        child: SizedBox(
          width: 56,
          height: 56,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasPhoto)
                AppNetworkImage(
                  url: widget.imageUrl,
                  width: 56,
                  height: 56,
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
