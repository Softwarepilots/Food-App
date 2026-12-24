import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/datasources/dashboard_remote_datasource.dart';
import '../../data/models/dashboard_model.dart';

final dashboardRemoteDataSourceProvider = Provider<DashboardRemoteDataSource>((ref) {
  return DashboardRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

class DashboardNotifier extends AsyncNotifier<DashboardModel?> {
  @override
  FutureOr<DashboardModel?> build() {
    // Only the id: a restaurant change (e.g. Active/Offline) mustn't refetch the figures.
    final restaurantId = ref.watch(myRestaurantProvider.select((r) => r.valueOrNull?.id));
    if (restaurantId == null) return null;
    final dataSource = ref.watch(dashboardRemoteDataSourceProvider);
    return cachedThenFresh<DashboardModel?>(
      ref,
      cached: dataSource.cachedDashboard(restaurantId),
      fetch: () => dataSource.getDashboard(restaurantId),
      onFresh: (fresh) => state = AsyncValue.data(fresh),
    );
  }

  Future<void> refresh() async {
    final restaurant = ref.read(myRestaurantProvider).valueOrNull;
    if (restaurant == null) return;
    state = await quietRefresh(state, () => ref.read(dashboardRemoteDataSourceProvider).getDashboard(restaurant.id));
  }
}

final dashboardProvider = AsyncNotifierProvider<DashboardNotifier, DashboardModel?>(DashboardNotifier.new);
