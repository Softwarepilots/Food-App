import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/api_cache.dart';
import '../../data/datasources/wallet_remote_datasource.dart';
import '../../data/models/wallet_model.dart';

final walletRemoteDataSourceProvider = Provider<WalletRemoteDataSource>((ref) {
  return WalletRemoteDataSource(
    ref.watch(dioProvider),
    cache: ref.watch(apiCacheProvider),
  );
});

/// The Pilot's wallet (#110). Read-only: the server posts every entry (deliveries, cash
/// deposits, payouts), so the screen only refreshes it. The last saved wallet shows first,
/// then the fresh one.
final walletProvider = StreamProvider.autoDispose<WalletModel>((ref) {
  final dataSource = ref.watch(walletRemoteDataSourceProvider);
  return cachedStream(dataSource.cachedWallet(), dataSource.getWallet);
});

/// One weekly statement with its entries (#112).
final statementProvider = FutureProvider.autoDispose
    .family<PayoutStatementModel, String>((ref, id) {
      return ref.watch(walletRemoteDataSourceProvider).getStatement(id);
    });
