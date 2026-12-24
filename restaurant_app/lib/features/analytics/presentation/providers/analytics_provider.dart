import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/datasources/analytics_remote_datasource.dart';
import '../../data/models/analytics_model.dart';

final analyticsRemoteDataSourceProvider = Provider<AnalyticsRemoteDataSource>((
  ref,
) {
  return AnalyticsRemoteDataSource(ref.watch(dioProvider));
});

/// The signed-in owner's restaurant analytics for one window (#102). Each tab keeps its
/// own cache while the page is open; `ref.refresh` reloads one.
final analyticsProvider = FutureProvider.autoDispose
    .family<AnalyticsModel, AnalyticsRange>((ref, range) async {
      final restaurant = await ref.watch(myRestaurantProvider.future);
      if (restaurant == null) {
        // The router keeps owners without a restaurant on Setup, so this is only a guard.
        throw const ServerException(
          'Set up your restaurant first.',
          code: 'not_found',
        );
      }
      return ref
          .watch(analyticsRemoteDataSourceProvider)
          .getAnalytics(restaurant.id, range);
    });
