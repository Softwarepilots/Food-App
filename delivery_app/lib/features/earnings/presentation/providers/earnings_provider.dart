import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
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

/// Earnings for one period (Earnings tabs; Home's earnings tile reads `month`).
/// `ref.invalidate(earningsProvider)` after a delivery refreshes every period. The last
/// saved figures show first, then the fresh ones.
final earningsProvider = StreamProvider.autoDispose
    .family<EarningsModel, EarningsPeriod>((ref, period) {
      final dataSource = ref.watch(earningsRemoteDataSourceProvider);
      return cachedStream(
        dataSource.cachedEarnings(period),
        () => dataSource.getEarnings(period),
      );
    });
