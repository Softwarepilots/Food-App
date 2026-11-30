import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';

import '../../data/datasources/dashboard_remote_datasource.dart';
import '../../data/models/dashboard_stats_model.dart';

final dashboardRemoteDataSourceProvider = Provider<DashboardRemoteDataSource>((ref) {
  return DashboardRemoteDataSource(ref.watch(dioProvider));
});

class DashboardStatsNotifier extends AsyncNotifier<DashboardStatsModel> {
  @override
  Future<DashboardStatsModel> build() {
    return ref.watch(dashboardRemoteDataSourceProvider).getStats();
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
