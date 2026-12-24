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

/// The last saved menu shows first, then the fresh one.
final restaurantMenuProvider = StreamProvider.family<RestaurantMenuModel, String>((ref, restaurantId) {
  final repository = ref.watch(menuRepositoryProvider);
  return cachedStream(
    repository.cachedRestaurantMenu(restaurantId),
    () => repository.getRestaurantMenu(restaurantId),
  );
});

final foodReviewsProvider = FutureProvider.family<List<FoodReviewModel>, String>((ref, foodId) {
  return ref.watch(menuRepositoryProvider).getFoodReviews(foodId);
});
