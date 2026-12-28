import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../restaurants/presentation/providers/restaurant_list_provider.dart';
import '../../../restaurants/presentation/providers/restaurant_repository_provider.dart';
import '../../../restaurants/presentation/widgets/restaurant_card.dart';
import '../../../restaurants/presentation/widgets/restaurant_filters_sheet.dart';
import '../../../restaurants/presentation/widgets/restaurant_sort_sheet.dart';
import '../providers/banner_repository_provider.dart';
import '../providers/delivery_location_provider.dart';
import '../../data/models/banner_model.dart';
import '../widgets/category_chip_list.dart';
import '../widgets/delivery_location_sheet.dart';
import '../widgets/home_filter_bar.dart';
import '../widgets/home_header.dart';
import '../widgets/promo_banner_carousel.dart';
import '../widgets/quick_action_row.dart';
import '../widgets/restaurant_explore_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// Reorders the loaded restaurants on the phone (#13 has no sort parameter).
  RestaurantSort _sort = RestaurantSort.relevance;

  void _updateFilters(RestaurantListFilters next) =>
      ref.read(restaurantListProvider.notifier).updateFilters(next);

  /// The search bar's filter icon and the Filters chip: the sheet opens here on Home and
  /// filters Home's own lists ('' clears the veg filter: copyWith keeps a null).
  Future<void> _openFilters() async {
    final filters = ref.read(restaurantListProvider).filters;
    final vegFilter = filters.vegFilter;
    final choice = await showRestaurantFiltersSheet(
      context,
      RestaurantFilterChoice(
        vegFilter: vegFilter == null || vegFilter.isEmpty ? null : vegFilter,
        onlyOpen: filters.onlyOpen,
        sort: _sort,
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _sort = choice.sort);
    _updateFilters(
      ref
          .read(restaurantListProvider)
          .filters
          .copyWith(
            vegFilter: choice.vegFilter ?? '',
            onlyOpen: choice.onlyOpen,
          ),
    );
  }

  bool _hasFilters(RestaurantListFilters f) =>
      (f.vegFilter?.isNotEmpty ?? false) || f.onlyOpen;

  void _clearFilters() {
    setState(() => _sort = RestaurantSort.relevance);
    _updateFilters(
      ref
          .read(restaurantListProvider)
          .filters
          .copyWith(vegFilter: '', onlyOpen: false),
    );
  }

  /// The pill's text: the area or address name, "Locating…" while the first GPS fix is
  /// on its way, and "Set location" when there is neither.
  String _locationLabel(DeliveryLocationState location) {
    if (location.label != null) return location.label!;
    if (location.isLocating) return 'Locating…';
    if (location.hasPoint) return 'Current location';
    return 'Set location';
  }

  void _toggleCategory(String slug) {
    final current = ref.read(restaurantListProvider).filters;
    final next = current.category == slug ? '' : slug;
    ref
        .read(restaurantListProvider.notifier)
        .updateFilters(current.copyWith(category: next));
  }

  /// A banner's link, picked by the admin (migration 0014).
  void _openBanner(BannerModel banner) {
    final value = banner.linkValue;
    switch (banner.linkType) {
      case 'restaurant' when value != null:
        context.push(RoutePaths.restaurantDetail(value));
      case 'category' when value != null:
        context.push(RoutePaths.restaurants, extra: {'initialCategory': value});
      case 'offers':
        context.push(RoutePaths.offers);
    }
  }

  void _comingSoon(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(restaurantCategoriesProvider);
    final listState = ref.watch(restaurantListProvider);

    // The header is dark maroon, so the status bar icons go light on Home.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(restaurantCategoriesProvider);
            ref.invalidate(bannersProvider);
            await ref.read(restaurantListProvider.notifier).refresh();
          },
          color: AppColors.primary,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: HomeHeader(
                  locationLabel: _locationLabel(
                    ref.watch(deliveryLocationProvider),
                  ),
                  onLocationTap: () => showDeliveryLocationSheet(context),
                  onNotificationsTap: () => _comingSoon('No new notifications'),
                  onSearchTap: () => context.push(RoutePaths.restaurants),
                  onFilterTap: _openFilters,
                ),
              ),
              // Room for the search bar that overhangs the header's bottom edge.
              const SliverToBoxAdapter(child: SizedBox(height: 30)),
              SliverToBoxAdapter(
                child: QuickActionRow(
                  onFastDelivery: () => context.push(RoutePaths.restaurants),
                  onNearMe: () => context.push(RoutePaths.restaurants),
                  onPopular: () => context.push(RoutePaths.restaurants),
                  onOffers: () => context.push(RoutePaths.offers),
                ),
              ),
              // The whole card only shows once #14 returns categories; an empty list or a
              // failed load hides it rather than leaving a bare heading.
              SliverToBoxAdapter(
                child: categoriesAsync.when(
                  loading: () => const SizedBox(
                    height: 100,
                    child: LoadingIndicator(size: 24),
                  ),
                  error: (error, _) => const SizedBox.shrink(),
                  data: (categories) => Padding(
                    padding: EdgeInsets.only(top: categories.isEmpty ? 0 : 20),
                    child: CategoryChipList(
                      categories: categories,
                      selectedSlug: listState.filters.category,
                      onTap: (category) => _toggleCategory(category.slug),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: PromoBannerCarousel(onBannerTap: _openBanner),
                ),
              ),
              SliverToBoxAdapter(
                child: HomeFilterBar(
                  vegFilter: listState.filters.vegFilter,
                  onlyOpen: listState.filters.onlyOpen,
                  sort: _sort,
                  onFilters: _openFilters,
                  onOnlyOpen: (value) => _updateFilters(
                    listState.filters.copyWith(onlyOpen: value),
                  ),
                  onVeg: (value) => _updateFilters(
                    listState.filters.copyWith(vegFilter: value ?? ''),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: _SectionHeader(
                  icon: Icons.storefront_rounded,
                  title: 'Restaurants to explore',
                  onSeeAll: () => context.push(RoutePaths.restaurants),
                ),
              ),
              _buildExploreStrip(listState),
              if (listState.restaurants.length > 1) ...[
                SliverToBoxAdapter(
                  child: _SectionHeader(
                    icon: Icons.restaurant_rounded,
                    title: 'All restaurants',
                  ),
                ),
                _buildRestaurantsSliver(listState, ref),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The sideways strip under "Restaurants to explore". Loading, error and empty states
  /// live here; the "All restaurants" list below only appears once there's data.
  Widget _buildExploreStrip(RestaurantListState state) {
    if (state.isLoading && state.restaurants.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.all(32), child: LoadingIndicator()),
      );
    }
    if (state.failure != null && state.restaurants.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ErrorView(
            failure: state.failure!,
            onRetry: () => ref.read(restaurantListProvider.notifier).refresh(),
          ),
        ),
      );
    }
    if (state.restaurants.isEmpty) {
      final filtered = _hasFilters(state.filters);
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: EmptyView(
            title: filtered
                ? 'No restaurants match these filters.'
                : 'No restaurants found near you yet.',
            icon: Icons.storefront_outlined,
            action: filtered
                ? TextButton(
                    onPressed: _clearFilters,
                    child: const Text('Clear filters'),
                  )
                : null,
          ),
        ),
      );
    }
    final restaurants = _sort.apply(state.restaurants).take(8).toList();
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 172,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: restaurants.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final restaurant = restaurants[index];
            return RestaurantExploreCard(
              restaurant: restaurant,
              onTap: () =>
                  context.push(RoutePaths.restaurantDetail(restaurant.id)),
              onFavoriteToggle: () => ref
                  .read(restaurantListProvider.notifier)
                  .toggleFavorite(restaurant.id),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRestaurantsSliver(RestaurantListState state, WidgetRef ref) {
    final restaurants = _sort.apply(state.restaurants);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      sliver: SliverList.separated(
        itemCount: restaurants.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (context, index) {
          final restaurant = restaurants[index];
          return RestaurantCard(
            restaurant: restaurant,
            onTap: () =>
                context.push(RoutePaths.restaurantDetail(restaurant.id)),
            onFavoriteToggle: () => ref
                .read(restaurantListProvider.notifier)
                .toggleFavorite(restaurant.id),
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback? onSeeAll;

  const _SectionHeader({
    required this.icon,
    required this.title,
    this.onSeeAll,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 22, 8, onSeeAll == null ? 12 : 4),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 24),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: AppTextStyles.titleLarge)),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'See all',
                    style: AppTextStyles.labelLarge.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
