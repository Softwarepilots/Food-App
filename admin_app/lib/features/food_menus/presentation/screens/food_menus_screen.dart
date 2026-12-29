import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../restaurants/data/models/restaurant_admin_model.dart';
import '../../../restaurants/presentation/widgets/approval_badge.dart';
import '../../../restaurants/presentation/widgets/restaurant_categories_dialog.dart';
import '../../data/models/food_menu_model.dart';
import '../providers/food_menu_provider.dart';
import '../widgets/admin_dish_card.dart';
import '../widgets/food_form_dialog.dart';

/// A12 Food Menus. Without `restaurantId` it shows the restaurant picker; with one
/// (`/food-menus?restaurant=<id>`, also opened from the Restaurants table's "Menu" button)
/// it shows that restaurant's menu editor.
class FoodMenusScreen extends StatelessWidget {
  final String? restaurantId;

  const FoodMenusScreen({super.key, this.restaurantId});

  @override
  Widget build(BuildContext context) {
    final id = restaurantId;
    return id == null || id.isEmpty ? const _RestaurantPicker() : _MenuEditor(restaurantId: id);
  }
}

// ---------------------------------------------------------------------------
// Restaurant picker
// ---------------------------------------------------------------------------
class _RestaurantPicker extends ConsumerStatefulWidget {
  const _RestaurantPicker();

  @override
  ConsumerState<_RestaurantPicker> createState() => _RestaurantPickerState();
}

class _RestaurantPickerState extends ConsumerState<_RestaurantPicker> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final restaurants = ref.watch(foodMenuRestaurantsProvider);
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(foodMenuRestaurantsProvider.future),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'Food Menus',
                actions: [
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: () => ref.invalidate(foodMenuRestaurantsProvider),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Pick a restaurant to manage its dishes, prices and photos.', style: AppTextStyles.bodySmall),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: 'Search restaurants by name or city',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(icon: const Icon(Icons.clear), onPressed: _search.clear),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              restaurants.when(
                loading: () => const LoadingIndicator(),
                error: (e, _) => ErrorView(
                  failure: Failure.fromException(e),
                  onRetry: () => ref.invalidate(foodMenuRestaurantsProvider),
                ),
                data: _buildList,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<RestaurantAdminModel> all) {
    final q = _search.text.trim().toLowerCase();
    final shown = q.isEmpty
        ? all
        : all.where((r) => r.name.toLowerCase().contains(q) || r.city.toLowerCase().contains(q)).toList();
    if (shown.isEmpty) {
      return EmptyView(
        title: all.isEmpty ? 'No restaurants yet' : 'No matches',
        message: all.isEmpty ? 'Restaurants appear here once owners register.' : 'Try another name or city.',
        icon: Icons.storefront_outlined,
      );
    }
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        for (final r in shown)
          SizedBox(
            width: 320,
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => context.go(RoutePaths.foodMenu(r.id)),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppColors.chipBackground,
                        child: const Icon(Icons.restaurant_menu, color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.name, style: AppTextStyles.titleMedium, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (r.city.isNotEmpty) Text(r.city, style: AppTextStyles.caption),
                                ApprovalBadge(status: r.approvalStatus),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Menu editor
// ---------------------------------------------------------------------------
class _MenuEditor extends ConsumerStatefulWidget {
  final String restaurantId;

  const _MenuEditor({required this.restaurantId});

  @override
  ConsumerState<_MenuEditor> createState() => _MenuEditorState();
}

class _MenuEditorState extends ConsumerState<_MenuEditor> {
  final Set<String> _busy = {};
  bool _adding = false;

  FoodMenuNotifier get _notifier => ref.read(foodMenuProvider(widget.restaurantId).notifier);

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showError(Object e) => _show(Failure.fromException(e).message);

  Future<void> _run(String foodId, Future<void> Function() action) async {
    setState(() => _busy.add(foodId));
    try {
      await action();
    } catch (e) {
      _showError(e);
    } finally {
      if (mounted) setState(() => _busy.remove(foodId));
    }
  }

  Future<void> _openForm(FoodMenuModel menu, {AdminFoodModel? food}) async {
    final result = await showFoodFormDialog(
      context,
      food: food,
      categories: ref.read(foodMenuProvider(widget.restaurantId)).menu?.categories ?? menu.categories,
      onCreateCategory: _notifier.createCategory,
    );
    if (result == null || (food != null && result.body.isEmpty && result.image == null)) return;

    Future<void> save() => _notifier.saveFood(foodId: food?.id, body: result.body, image: result.image);
    if (food == null) {
      setState(() => _adding = true);
      try {
        await save();
        _show('Dish added.');
      } catch (e) {
        _showError(e);
      } finally {
        if (mounted) setState(() => _adding = false);
      }
    } else {
      await _run(food.id, save);
    }
  }

  Future<void> _uploadPhoto(AdminFoodModel food) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final file = picked?.files.single;
    if (file == null || file.bytes == null) return;
    final image = PickedImage(
      bytes: file.bytes!,
      filename: file.name,
      contentType: PickedImage.contentTypeFor(file.extension),
    );
    await _run(food.id, () => _notifier.uploadImage(food.id, image));
  }

  Future<void> _delete(AdminFoodModel food) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete dish'),
        content: Text('Delete "${food.name}"? Past orders keep their own copy, but this can\'t be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(food.id, () => _notifier.deleteFood(food.id));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(foodMenuProvider(widget.restaurantId));
    final menu = state.menu;

    // Keep the loaded menu on a failed refresh; tell the admin with a SnackBar.
    ref.listen(foodMenuProvider(widget.restaurantId), (prev, next) {
      if (next.failure != null && prev?.failure == null && next.menu != null) {
        _show(next.failure!.message);
      }
    });

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _notifier.refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: () => context.go(RoutePaths.foodMenus),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('All restaurants'),
              ),
              const SizedBox(height: 8),
              AdminPageHeader(
                title: menu == null ? 'Food Menu' : '${menu.restaurantName} — Menu',
                actions: [
                  IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _notifier.refresh),
                  if (menu != null)
                    OutlinedButton.icon(
                      onPressed: () async {
                        final saved = await showRestaurantCategoriesDialog(
                          context,
                          restaurantId: menu.restaurantId,
                          name: menu.restaurantName,
                        );
                        if (saved == true) _show('Home categories saved.');
                      },
                      // The theme's outlined buttons are full-width (Size.fromHeight); in this
                      // header row that squeezed the title to one letter per line.
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                      icon: const Icon(Icons.category_outlined, size: 18),
                      label: const Text('Home categories'),
                    ),
                  if (menu != null)
                    FilledButton.icon(
                      onPressed: _adding ? null : () => _openForm(menu),
                      icon: _adding
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.add),
                      label: const Text('Add dish'),
                    ),
                ],
              ),
              if (menu != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${menu.foods.length} dishes · ${menu.foods.where((f) => f.isAvailable).length} available · '
                  '${menu.foods.where((f) => (f.imageUrl ?? '').isEmpty).length} without a photo',
                  style: AppTextStyles.bodySmall,
                ),
              ],
              const SizedBox(height: 24),
              _buildBody(state),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(FoodMenuState state) {
    final menu = state.menu;
    if (menu == null && state.isLoading) return const LoadingIndicator();
    if (menu == null) {
      return ErrorView(
        failure: state.failure ?? const Failure('Could not load this menu.'),
        onRetry: _notifier.refresh,
      );
    }
    if (menu.foods.isEmpty) {
      return EmptyView(
        title: 'No dishes yet',
        message: 'Add the first dish for ${menu.restaurantName}.',
        icon: Icons.restaurant_menu,
        action: FilledButton.icon(
          onPressed: () => _openForm(menu),
          icon: const Icon(Icons.add),
          label: const Text('Add dish'),
        ),
      );
    }

    final sections = <(String, List<AdminFoodModel>)>[
      for (final c in [...menu.categories]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        (c.name, menu.foods.where((f) => f.categoryId == c.id).toList()),
      ('No category', menu.foods.where((f) => f.categoryId == null).toList()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (title, foods) in sections)
          if (foods.isNotEmpty) ...[
            Row(
              children: [
                Text(title, style: AppTextStyles.titleLarge),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.chipBackground, borderRadius: BorderRadius.circular(20)),
                  child: Text('${foods.length}', style: AppTextStyles.caption),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final food in foods)
                  AdminDishCard(
                    food: food,
                    busy: _busy.contains(food.id),
                    onEdit: () => _openForm(menu, food: food),
                    onDelete: () => _delete(food),
                    onUploadPhoto: () => _uploadPhoto(food),
                    onToggleAvailable: (v) => _run(food.id, () => _notifier.setAvailable(food, v)),
                  ),
              ],
            ),
            const SizedBox(height: 28),
          ],
      ],
    );
  }
}
