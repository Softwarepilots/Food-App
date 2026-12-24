import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/storage/api_cache.dart';

import '../../data/models/restaurant_model.dart';
import 'restaurant_repository_provider.dart';

/// The last saved detail shows first, then the fresh one.
final restaurantDetailProvider = StreamProvider.family<RestaurantModel, String>((ref, id) {
  final repository = ref.watch(restaurantRepositoryProvider);
  return cachedStream(repository.cachedRestaurantDetail(id), () => repository.getRestaurantDetail(id));
});

final restaurantRatingsProvider = FutureProvider.family<RatingBreakdownModel, String>((ref, id) {
  return ref.watch(restaurantRepositoryProvider).getRestaurantRatings(id);
});
