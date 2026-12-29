import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/menu_remote_datasource.dart';
import '../../data/models/food_model.dart';
import '../../data/repositories/menu_repository_impl.dart';
import '../../domain/repositories/menu_repository.dart';

final menuRemoteDataSourceProvider = Provider<MenuRemoteDataSource>((ref) {
  return MenuRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  return MenuRepositoryImpl(ref.watch(menuRemoteDataSourceProvider));
});

/// The last saved menu shows first, then the fresh one. autoDispose: leaving the restaurant
/// drops it, so every visit fetches #19 again and a dish the owner just added or edited
/// shows up without a pull-to-refresh or an app restart.
final restaurantMenuProvider = StreamProvider.autoDispose.family<RestaurantMenuModel, String>((ref, restaurantId) {
  final repository = ref.watch(menuRepositoryProvider);
  return cachedStream(
    repository.cachedRestaurantMenu(restaurantId),
    () => repository.getRestaurantMenu(restaurantId),
  );
});

final foodReviewsProvider = FutureProvider.family<List<FoodReviewModel>, String>((ref, foodId) {
  return ref.watch(menuRepositoryProvider).getFoodReviews(foodId);
});
