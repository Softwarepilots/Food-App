import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/datasources/earnings_remote_datasource.dart';
import '../../data/models/earnings_model.dart';

final earningsRemoteDataSourceProvider = Provider<EarningsRemoteDataSource>((
  ref,
) {
  return EarningsRemoteDataSource(ref.watch(dioProvider));
});

/// The signed-in owner's restaurant earnings for one period (Earnings tabs; the Dashboard's
/// "Total Earnings" tile reads `today`). `ref.invalidate(earningsProvider)` refreshes all.
final earningsProvider = FutureProvider.autoDispose
    .family<EarningsModel, EarningsPeriod>((ref, period) async {
      final restaurant = await ref.watch(myRestaurantProvider.future);
      if (restaurant == null) {
        // The router keeps owners without a restaurant on Setup, so this is only a guard.
        throw const ServerException(
          'Set up your restaurant first.',
          code: 'not_found',
        );
      }
      return ref
          .watch(earningsRemoteDataSourceProvider)
          .getEarnings(restaurant.id, period);
    });
