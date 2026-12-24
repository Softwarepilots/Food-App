import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/restaurant_remote_datasource.dart';
import '../../data/models/restaurant_model.dart';
import '../../data/repositories/restaurant_repository_impl.dart';
import '../../domain/repositories/restaurant_repository.dart';

final restaurantRemoteDataSourceProvider = Provider<RestaurantRemoteDataSource>((ref) {
  return RestaurantRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

final restaurantRepositoryProvider = Provider<RestaurantRepository>((ref) {
  return RestaurantRepositoryImpl(ref.watch(restaurantRemoteDataSourceProvider));
});

/// The Home category tiles (#14). Like the favourites below, the last saved reply shows
/// first, then the fresh one.
final restaurantCategoriesProvider = StreamProvider<List<RestaurantCategoryModel>>((ref) {
  final repository = ref.watch(restaurantRepositoryProvider);
  return cachedStream(repository.cachedCategories(), repository.getCategories);
});

final favoritesProvider = StreamProvider<List<RestaurantModel>>((ref) {
  final repository = ref.watch(restaurantRepositoryProvider);
  return cachedStream(
    repository.cachedFavorites()?.items,
    () async => (await repository.getFavorites()).items,
  );
});
