import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/datasources/earnings_remote_datasource.dart';
import '../../data/models/earnings_model.dart';

final earningsRemoteDataSourceProvider = Provider<EarningsRemoteDataSource>((
  ref,
) {
  return EarningsRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

/// The signed-in owner's restaurant earnings for one period (Earnings tabs; the Dashboard's
/// "Total Earnings" tile reads `today`). `ref.invalidate(earningsProvider)` refreshes all.
/// The last saved figures show first, then the fresh ones.
final earningsProvider = StreamProvider.autoDispose
    .family<EarningsModel, EarningsPeriod>((ref, period) async* {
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
      final dataSource = ref.watch(earningsRemoteDataSourceProvider);
      yield* cachedStream(
        dataSource.cachedEarnings(restaurantId, period),
        () => dataSource.getEarnings(restaurantId, period),
      );
    });
