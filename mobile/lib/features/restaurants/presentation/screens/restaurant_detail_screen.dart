import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../cart/data/models/cart_item_model.dart';
import '../../../cart/presentation/providers/cart_provider.dart';
import '../../../cart/presentation/utils/cart_actions.dart';
import '../../../menu/data/models/food_model.dart';
import '../../../menu/presentation/providers/menu_provider.dart';
import '../../../menu/presentation/widgets/food_grid_tile.dart';
import '../../../menu/presentation/widgets/veg_indicator.dart';
import '../../data/models/restaurant_model.dart';
import '../providers/restaurant_detail_provider.dart';
import '../providers/restaurant_list_provider.dart';
import '../providers/restaurant_repository_provider.dart';
import '../widgets/rating_badge.dart';

class RestaurantDetailScreen extends ConsumerWidget {
  final String restaurantId;

  const RestaurantDetailScreen({super.key, required this.restaurantId});

  void _onFoodTap(
    BuildContext context,
    RestaurantModel restaurant,
    FoodModel food,
  ) {
    context.push(
      '/food-details',
      extra: {
        'food': food,
        'restaurantId': restaurant.id,
        'restaurantName': restaurant.name,
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(restaurantDetailProvider(restaurantId));
    final cart = ref.watch(cartProvider);
    final showCartBar = !(cart.isEmpty || cart.restaurantId != restaurantId);

    return Scaffold(
      body: detailAsync.when(
        loading: () => const LoadingIndicator(),
        error: (error, _) => ErrorView(
          failure: Failure.fromException(error),
          onRetry: () => ref.invalidate(restaurantDetailProvider(restaurantId)),
        ),
        data: (restaurant) => _RestaurantDetailBody(
          restaurant: restaurant,
          onFoodTap: (food) => _onFoodTap(context, restaurant, food),
        ),
      ),
      bottomSheet: !showCartBar
          ? null
          : Material(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              color: AppColors.primary,
              child: InkWell(
                onTap: () => context.go('/cart'),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              Icons.shopping_bag_outlined,
                              color: AppColors.secondary,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            // Shrinks on narrow phones rather than pushing "View Cart" off.
                            Flexible(
                              child: Text(
                                '${cart.itemCount} Item${cart.itemCount > 1 ? 's' : ''}  •  ${Formatters.currency(cart.subtotal)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.titleMedium.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.secondary,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'View Cart',
                              style: AppTextStyles.labelLarge.copyWith(
                                color: AppColors.primaryDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward,
                              color: AppColors.primaryDark,
                              size: 16,
                            ),
                          ],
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

class _RestaurantDetailBody extends ConsumerStatefulWidget {
  final RestaurantModel restaurant;
  final void Function(FoodModel food) onFoodTap;

  const _RestaurantDetailBody({
    required this.restaurant,
    required this.onFoodTap,
  });

  @override
  ConsumerState<_RestaurantDetailBody> createState() =>
      _RestaurantDetailBodyState();
}

class _RestaurantDetailBodyState extends ConsumerState<_RestaurantDetailBody> {
  int _selectedTab = 0;
  _VegFilter _vegFilter = _VegFilter.all;
  late bool _isFavorite = widget.restaurant.isFavorite;

  Future<void> _toggleFavorite() async {
    final next = !_isFavorite;
    setState(() => _isFavorite = next);
    try {
      await ref
          .read(restaurantRepositoryProvider)
          .setFavorite(widget.restaurant.id, next);
      // Favourites refetches, so the tab shows this change (not its last saved list).
      ref.invalidate(favoritesProvider);
      // Home's card keeps its own copy of the heart.
      ref.read(restaurantListProvider.notifier).markFavorite(widget.restaurant.id, next);
      ref.read(restaurantSearchProvider.notifier).markFavorite(widget.restaurant.id, next);
    } catch (_) {
      if (mounted) setState(() => _isFavorite = !next);
    }
  }

  /// ADD on a menu card: straight into the cart, no new screen and no message (the cart
  /// bar at the bottom shows it). A dish with sizes or add-ons opens its details instead,
  /// so the customer can choose them.
  Future<void> _addOne(FoodModel food) async {
    if (food.variants.isNotEmpty || food.addons.isNotEmpty) {
      widget.onFoodTap(food);
      return;
    }
    await addItemToCart(
      context,
      ref,
      CartItemModel(
        restaurantId: widget.restaurant.id,
        restaurantName: widget.restaurant.name,
        food: food,
        quantity: 1,
      ),
    );
  }

  /// − on a menu card: one fewer of the dish's newest cart line (removed at zero).
  void _removeOne(FoodModel food) {
    final lines = ref
        .read(cartProvider)
        .items
        .where((item) => item.food.id == food.id);
    if (lines.isEmpty) return;
    final line = lines.last;
    ref
        .read(cartProvider.notifier)
        .updateQuantity(line.lineId, line.quantity - 1);
  }

  @override
  Widget build(BuildContext context) {
    final menuAsync = ref.watch(restaurantMenuProvider(widget.restaurant.id));
    final cart = ref.watch(cartProvider);
    final cartIsHere = cart.restaurantId == widget.restaurant.id;
    int quantityOf(FoodModel food) => !cartIsHere
        ? 0
        : cart.items
              .where((item) => item.food.id == food.id)
              .fold(0, (sum, item) => sum + item.quantity);

    return RefreshIndicator(
      // Lets a customer who opened this page before the owner finished setting up the
      // menu (or changed availability) pull to refetch, instead of being stuck on a
      // stale "no menu items yet" with no other way back to a fresh fetch.
      onRefresh: () =>
          ref.refresh(restaurantMenuProvider(widget.restaurant.id).future),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            backgroundColor: AppColors.background,
            foregroundColor: AppColors.textPrimary,
            flexibleSpace: FlexibleSpaceBar(
              background: AppNetworkImage(
                url: widget.restaurant.displayImageUrl,
                height: 200,
                width: double.infinity,
              ),
            ),
            actions: [
              Container(
                margin: const EdgeInsets.only(right: 12),
                decoration: const BoxDecoration(
                  color: Colors.black38,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: Icon(
                    _isFavorite ? Icons.favorite : Icons.favorite_border,
                    color: _isFavorite ? AppColors.secondary : Colors.white,
                  ),
                  onPressed: _toggleFavorite,
                ),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.restaurant.name,
                          style: AppTextStyles.headlineSmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      RatingBadge(rating: widget.restaurant.averageRating),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.restaurant.cuisineTags.isNotEmpty
                        ? widget.restaurant.cuisineTags.join(', ')
                        : widget.restaurant.city,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${widget.restaurant.avgPrepTimeMinutes}-${widget.restaurant.avgPrepTimeMinutes + 10} min',
                        style: AppTextStyles.bodySmall,
                      ),
                      const SizedBox(width: 16),
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          widget.restaurant.addressLine ??
                              widget.restaurant.city,
                          style: AppTextStyles.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (!widget.restaurant.isOpen) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'This restaurant is currently closed. You can browse the menu but cannot place an order.',
                        style: TextStyle(color: AppColors.error, fontSize: 13),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: Divider(color: AppColors.divider, height: 1),
          ),
          menuAsync.when(
            loading: () => const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: LoadingIndicator(),
              ),
            ),
            error: (error, _) => SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: ErrorView(
                  failure: Failure.fromException(error),
                  onRetry: () => ref.invalidate(
                    restaurantMenuProvider(widget.restaurant.id),
                  ),
                ),
              ),
            ),
            data: (menu) {
              if (menu.isEmpty) {
                return const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                      child: Text('This restaurant has no menu items yet.'),
                    ),
                  ),
                );
              }

              final bestsellers = [
                ...menu.uncategorized,
                for (final category in menu.categories) ...category.foods,
              ].where((food) => food.isBestseller).toList();

              // Every dish veg: a pure-veg restaurant, so a Non-Veg filter would only ever
              // show an empty list.
              final isPureVeg = [
                ...menu.uncategorized,
                for (final category in menu.categories) ...category.foods,
              ].every((food) => food.isVeg);
              final vegFilter = isPureVeg ? _VegFilter.all : _vegFilter;

              final recommended = menu.uncategorized.isNotEmpty
                  ? menu.uncategorized
                  : [for (final category in menu.categories) ...category.foods];

              final tabs = <_MenuTab>[
                _MenuTab('Recommended', recommended),
                if (bestsellers.isNotEmpty)
                  _MenuTab('Bestsellers', bestsellers),
                for (final category in menu.categories)
                  _MenuTab(category.name, category.foods),
              ];
              final selected = _selectedTab < tabs.length ? _selectedTab : 0;
              final visibleFoods = tabs[selected].foods
                  .where(vegFilter.matches)
                  .toList();

              return SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 44,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: tabs.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 20),
                        itemBuilder: (context, index) {
                          final isSelected = index == selected;
                          return InkWell(
                            onTap: () => setState(() => _selectedTab = index),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  tabs[index].label,
                                  style: AppTextStyles.titleMedium.copyWith(
                                    color: isSelected
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  height: 3,
                                  width: 28,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.primary
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: Divider(color: AppColors.divider, height: 1),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: isPureVeg
                          ? const _PureVegBadge()
                          : Row(
                              children: [
                                for (final filter in _VegFilter.values) ...[
                                  _VegFilterChip(
                                    filter: filter,
                                    selected: _vegFilter == filter,
                                    onSelected: () =>
                                        setState(() => _vegFilter = filter),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                              ],
                            ),
                    ),
                  ),
                  if (visibleFoods.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text('No items in this section yet.'),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      // Clear of the cart bar along the bottom once something is added.
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        cartIsHere ? 100 : 32,
                      ),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 12,
                              childAspectRatio: 0.78,
                            ),
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final food = visibleFoods[index];
                          return FoodGridTile(
                            food: food,
                            quantity: quantityOf(food),
                            onTap: () => widget.onFoodTap(food),
                            onAdd: () => _addOne(food),
                            onRemove: () => _removeOne(food),
                          );
                        }, childCount: visibleFoods.length),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MenuTab {
  final String label;
  final List<FoodModel> foods;

  const _MenuTab(this.label, this.foods);
}

/// Shown instead of the Veg / Non-Veg filter when every dish on the menu is veg.
class _PureVegBadge extends StatelessWidget {
  const _PureVegBadge();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.vegGreen.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.vegGreen),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const VegIndicator(isVeg: true, size: 12),
              const SizedBox(width: 6),
              Text(
                'Pure Veg',
                style: AppTextStyles.labelLarge.copyWith(
                  color: AppColors.vegGreen,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _VegFilter { all, veg, nonVeg }

extension on _VegFilter {
  bool matches(FoodModel food) {
    switch (this) {
      case _VegFilter.all:
        return true;
      case _VegFilter.veg:
        return food.isVeg;
      case _VegFilter.nonVeg:
        return !food.isVeg;
    }
  }

  String get label {
    switch (this) {
      case _VegFilter.all:
        return 'All';
      case _VegFilter.veg:
        return 'Veg';
      case _VegFilter.nonVeg:
        return 'Non-Veg';
    }
  }
}

class _VegFilterChip extends StatelessWidget {
  final _VegFilter filter;
  final bool selected;
  final VoidCallback onSelected;

  const _VegFilterChip({
    required this.filter,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (filter != _VegFilter.all) ...[
            VegIndicator(isVeg: filter == _VegFilter.veg, size: 12),
            const SizedBox(width: 6),
          ],
          Text(filter.label),
        ],
      ),
      selected: selected,
      onSelected: (_) => onSelected(),
      labelStyle: AppTextStyles.bodySmall.copyWith(
        color: selected ? Colors.white : AppColors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.chipBackground,
      side: BorderSide.none,
    );
  }
}
