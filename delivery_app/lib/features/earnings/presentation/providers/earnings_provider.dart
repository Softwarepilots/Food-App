import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../data/datasources/earnings_remote_datasource.dart';
import '../../data/models/earnings_model.dart';

final earningsRemoteDataSourceProvider = Provider<EarningsRemoteDataSource>((
  ref,
) {
  return EarningsRemoteDataSource(ref.watch(dioProvider));
});

/// Earnings for one period (Earnings tabs; Home's earnings tile reads `month`).
/// `ref.invalidate(earningsProvider)` after a delivery refreshes every period.
final earningsProvider = FutureProvider.autoDispose
    .family<EarningsModel, EarningsPeriod>((ref, period) {
      return ref.watch(earningsRemoteDataSourceProvider).getEarnings(period);
    });
