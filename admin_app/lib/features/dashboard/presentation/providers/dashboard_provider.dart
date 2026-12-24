import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';

import '../../data/datasources/dashboard_remote_datasource.dart';
import '../../data/models/dashboard_stats_model.dart';

final dashboardRemoteDataSourceProvider = Provider<DashboardRemoteDataSource>((ref) {
  return DashboardRemoteDataSource(ref.watch(dioProvider), cache: ref.watch(apiCacheProvider));
});

class DashboardStatsNotifier extends AsyncNotifier<DashboardStatsModel> {
  @override
  FutureOr<DashboardStatsModel> build() {
    // The last saved figures show at once; the fresh ones replace them when they land.
    final dataSource = ref.watch(dashboardRemoteDataSourceProvider);
    return cachedThenFresh(
      ref,
      cached: dataSource.cachedStats(),
      fetch: dataSource.getStats,
      onFresh: (fresh) => state = AsyncValue.data(fresh),
    );
  }

  Future<void> refresh() async {
    // N9: keep the old figures on screen while refreshing instead of blanking the page.
    state = const AsyncLoading<DashboardStatsModel>().copyWithPrevious(state);
    state = await AsyncValue.guard(() => ref.read(dashboardRemoteDataSourceProvider).getStats());
  }
}

final dashboardStatsProvider = AsyncNotifierProvider<DashboardStatsNotifier, DashboardStatsModel>(
  DashboardStatsNotifier.new,
);
