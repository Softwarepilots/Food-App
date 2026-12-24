import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/datasources/analytics_remote_datasource.dart';
import '../../data/models/analytics_model.dart';

final analyticsRemoteDataSourceProvider = Provider<AnalyticsRemoteDataSource>((
  ref,
) {
  return AnalyticsRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

/// The signed-in owner's restaurant analytics for one window (#102). Each tab keeps its
/// own copy while the page is open; `ref.refresh` reloads one. The last saved figures show
/// first, then the fresh ones.
final analyticsProvider = StreamProvider.autoDispose
    .family<AnalyticsModel, AnalyticsRange>((ref, range) async* {
      final restaurantId = await ref.watch(
        myRestaurantProvider.selectAsync((r) => r?.id),
      );
      if (restaurantId == null) {
        // The router keeps owners without a restaurant on Setup, so this is only a guard.
        throw const ServerException(
          'Set up your restaurant first.',
          code: 'not_found',
        );
      }
      final dataSource = ref.watch(analyticsRemoteDataSourceProvider);
      yield* cachedStream(
        dataSource.cachedAnalytics(restaurantId, range),
        () => dataSource.getAnalytics(restaurantId, range),
      );
    });
