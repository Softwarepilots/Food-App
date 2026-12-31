import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../data/models/restaurant_model.dart';
import 'restaurant_repository_provider.dart';
import '../../../home/presentation/providers/delivery_location_provider.dart';

class RestaurantListFilters extends Equatable {
  final String? search;
  final String? category;
  final String? cuisine;
  final String? city;
  final double? lat;
  final double? lng;
  final bool onlyOpen;
  final String? vegFilter;

  const RestaurantListFilters({
    this.search,
    this.category,
    this.cuisine,
    this.city,
    this.lat,
    this.lng,
    this.onlyOpen = false,
    this.vegFilter,
  });

  RestaurantListFilters copyWith({
    String? search,
    String? category,
    String? cuisine,
    String? city,
    double? lat,
    double? lng,
    bool? onlyOpen,
    String? vegFilter,
  }) {
    return RestaurantListFilters(
      search: search ?? this.search,
      category: category ?? this.category,
      cuisine: cuisine ?? this.cuisine,
      city: city ?? this.city,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      onlyOpen: onlyOpen ?? this.onlyOpen,
      vegFilter: vegFilter ?? this.vegFilter,
    );
  }

  @override
  List<Object?> get props => [search, category, cuisine, city, lat, lng, onlyOpen, vegFilter];
}

class RestaurantListState extends Equatable {
  final List<RestaurantModel> restaurants;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final Failure? failure;
  final int page;
  final RestaurantListFilters filters;

  const RestaurantListState({
    this.restaurants = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.failure,
    this.page = 1,
    this.filters = const RestaurantListFilters(),
  });

  RestaurantListState copyWith({
    List<RestaurantModel>? restaurants,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Failure? failure,
    bool clearFailure = false,
    int? page,
    RestaurantListFilters? filters,
  }) {
    return RestaurantListState(
      restaurants: restaurants ?? this.restaurants,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      failure: clearFailure ? null : (failure ?? this.failure),
      page: page ?? this.page,
      filters: filters ?? this.filters,
    );
  }

  @override
  List<Object?> get props => [restaurants, isLoading, isLoadingMore, hasMore, failure, page, filters];
}

class RestaurantListNotifier extends Notifier<RestaurantListState> {
  @override
  RestaurantListState build() {
    Future.microtask(loadFirstPage);
    // Home's delivery location (GPS or a picked address): #13 then hides restaurants that
    // don't deliver there, so a customer never fills a cart they can't order.
    ref.listen(
      deliveryLocationProvider.select((l) => (l.latitude, l.longitude)),
      (_, _) => loadFirstPage(),
    );
    // Home stays alive in the background, so Open/Closed would be hours old when the app
    // comes back (a restaurant that opened meanwhile still read Closed). Reload on return.
    try {
      final lifecycle = AppLifecycleListener(onShow: () {
        final loadedAt = _loadedAt;
        if (loadedAt == null || DateTime.now().difference(loadedAt) > AppConstants.listStaleAfter) {
          loadFirstPage();
        }
      });
      ref.onDispose(lifecycle.dispose);
    } catch (_) {
      // No Flutter binding (a plain unit test).
    }
    return const RestaurantListState();
  }

  DateTime? _loadedAt;

  DeliveryLocationState get _where => ref.read(deliveryLocationProvider);

  Future<void> loadFirstPage() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      // The last saved list for these filters shows while the fresh one loads.
      final cached = ref.read(restaurantRepositoryProvider).cachedRestaurants(
            search: state.filters.search,
            category: state.filters.category,
            cuisine: state.filters.cuisine,
            city: state.filters.city,
            lat: state.filters.lat ?? _where.latitude,
            lng: state.filters.lng ?? _where.longitude,
            onlyOpen: state.filters.onlyOpen,
            vegFilter: state.filters.vegFilter,
          );
      if (cached != null) {
        state = state.copyWith(restaurants: cached.items, hasMore: cached.meta.hasMore, page: 1);
      }
      final result = await ref.read(restaurantRepositoryProvider).getRestaurants(
            page: 1,
            search: state.filters.search,
            category: state.filters.category,
            cuisine: state.filters.cuisine,
            city: state.filters.city,
            lat: state.filters.lat ?? _where.latitude,
            lng: state.filters.lng ?? _where.longitude,
            onlyOpen: state.filters.onlyOpen,
            vegFilter: state.filters.vegFilter,
          );
      state = state.copyWith(
        restaurants: result.items,
        isLoading: false,
        page: 1,
        hasMore: result.meta.hasMore,
      );
      _loadedAt = DateTime.now();
    } catch (e) {
      state = state.copyWith(isLoading: false, failure: Failure.fromException(e));
    }
  }

  Future<void> loadNextPage() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final nextPage = state.page + 1;
      final result = await ref.read(restaurantRepositoryProvider).getRestaurants(
            page: nextPage,
            search: state.filters.search,
            category: state.filters.category,
            cuisine: state.filters.cuisine,
            city: state.filters.city,
            lat: state.filters.lat ?? _where.latitude,
            lng: state.filters.lng ?? _where.longitude,
            onlyOpen: state.filters.onlyOpen,
            vegFilter: state.filters.vegFilter,
          );
      state = state.copyWith(
        restaurants: [...state.restaurants, ...result.items],
        isLoadingMore: false,
        page: nextPage,
        hasMore: result.meta.hasMore,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false, failure: Failure.fromException(e));
    }
  }

  Future<void> updateFilters(RestaurantListFilters filters) async {
    state = state.copyWith(filters: filters);
    await loadFirstPage();
  }

  Future<void> refresh() => loadFirstPage();

  /// Optimistically flips the card's heart, then confirms with the server —
  /// reverts locally if the request fails.
  Future<void> toggleFavorite(String restaurantId) async {
    final index = state.restaurants.indexWhere((r) => r.id == restaurantId);
    if (index == -1) return;
    final current = state.restaurants[index];
    final optimistic = [...state.restaurants];
    optimistic[index] = current.copyWith(isFavorite: !current.isFavorite);
    state = state.copyWith(restaurants: optimistic);

    try {
      await ref.read(restaurantRepositoryProvider).setFavorite(restaurantId, !current.isFavorite);
      // Favourites refetches, so the tab shows this change (not its last saved list).
      ref.invalidate(favoritesProvider);
      // The other list (Home or search) shows the same heart.
      markFavoriteInLists(ref, restaurantId, !current.isFavorite);
    } catch (_) {
      final reverted = [...state.restaurants];
      final revertIndex = reverted.indexWhere((r) => r.id == restaurantId);
      if (revertIndex != -1) reverted[revertIndex] = current;
      state = state.copyWith(restaurants: reverted);
    }
  }

  /// A heart changed somewhere else (Favourites, Restaurant Detail) and the server has
  /// saved it: show the same on Home's cards, without another request.
  void markFavorite(String restaurantId, bool isFavorite) {
    final index = state.restaurants.indexWhere((r) => r.id == restaurantId);
    if (index == -1 || state.restaurants[index].isFavorite == isFavorite) return;
    final updated = [...state.restaurants];
    updated[index] = updated[index].copyWith(isFavorite: isFavorite);
    state = state.copyWith(restaurants: updated);
  }
}

final restaurantListProvider = NotifierProvider<RestaurantListNotifier, RestaurantListState>(
  RestaurantListNotifier.new,
);

/// The Restaurants search screen's own list, so its search, chips and filters don't
/// change Home's cards and "What's on your mind?" selection (same notifier, own state).
final restaurantSearchProvider = NotifierProvider<RestaurantListNotifier, RestaurantListState>(
  RestaurantListNotifier.new,
);

/// A heart that changed in one list (or on Favourites / Restaurant Detail), shown in both.
void markFavoriteInLists(Ref ref, String restaurantId, bool isFavorite) {
  ref.read(restaurantListProvider.notifier).markFavorite(restaurantId, isFavorite);
  ref.read(restaurantSearchProvider.notifier).markFavorite(restaurantId, isFavorite);
}
