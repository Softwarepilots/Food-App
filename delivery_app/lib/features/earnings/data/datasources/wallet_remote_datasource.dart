import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/wallet_model.dart';

class WalletRemoteDataSource {
  WalletRemoteDataSource(this._dio);

  final Dio _dio;

  /// #110 GET /delivery/partners/me/wallet/ → balance, cash limit, the 30 newest entries
  /// and the 12 newest weekly statements. Every number comes from the server's ledger.
  Future<WalletModel> getWallet() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.myWallet);
    return WalletModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #112 GET /wallet/statements/{id}/ → the statement and its entries. Someone else's
  /// statement is a 404, like one that doesn't exist.
  Future<PayoutStatementModel> getStatement(String id) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.walletStatement(id),
    );
    return PayoutStatementModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });
}
