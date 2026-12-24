import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/wallet_model.dart';

class WalletRemoteDataSource {
  WalletRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static WalletModel _parseWallet(Map<String, dynamic> body) =>
      WalletModel.fromJson(body['data'] as Map<String, dynamic>);

  /// The last #110 reply; null when nothing is saved.
  WalletModel? cachedWallet() =>
      _cache.read(ApiEndpoints.myWallet, _parseWallet);

  /// #110 GET /delivery/partners/me/wallet/ → balance, cash limit, the 30 newest entries
  /// and the 12 newest weekly statements. Every number comes from the server's ledger.
  Future<WalletModel> getWallet() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.myWallet);
    _cache.write(ApiEndpoints.myWallet, res.data);
    return _parseWallet(res.data!);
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
