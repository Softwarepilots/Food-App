import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/storage/api_cache.dart';

import '../../data/models/restaurant_model.dart';
import 'restaurant_repository_provider.dart';

/// The last saved detail shows first, then the fresh one. autoDispose: every visit refetches,
/// so Open/Closed (which changes with the time of day) is never a stale copy from hours ago.
final restaurantDetailProvider = StreamProvider.autoDispose.family<RestaurantModel, String>((ref, id) {
  final repository = ref.watch(restaurantRepositoryProvider);
  return cachedStream(repository.cachedRestaurantDetail(id), () => repository.getRestaurantDetail(id));
});

final restaurantRatingsProvider = FutureProvider.family<RatingBreakdownModel, String>((ref, id) {
  return ref.watch(restaurantRepositoryProvider).getRestaurantRatings(id);
});
