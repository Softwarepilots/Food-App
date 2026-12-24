import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/bank_account_model.dart';
import '../models/payout_entry_model.dart';
import '../models/wallet_model.dart';

/// Wallet & Payouts: the wallet and its weekly statements (#111, #112), the payout bank
/// account (#103, #104) and UPI ID (#119), and the per-order earnings ledger (#105).
class WalletRemoteDataSource {
  WalletRemoteDataSource(this._dio);

  final Dio _dio;

  /// #103 GET /restaurants/{id}/bank-account/ → the masked account, or null when none is saved.
  Future<BankAccountModel?> getBankAccount(String restaurantId) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.restaurantBankAccount(restaurantId),
        );
        final data = res.data!['data'];
        return data is Map<String, dynamic>
            ? BankAccountModel.fromJson(data)
            : null;
      });

  /// #104 PUT /restaurants/{id}/bank-account/ → the saved account, masked like #103.
  Future<BankAccountModel> saveBankAccount(
    String restaurantId,
    BankAccountInput input,
  ) => apiCall(() async {
    final res = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.restaurantBankAccount(restaurantId),
      data: input.toJson(),
    );
    return BankAccountModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #105 GET /restaurants/{id}/payouts/ → delivered orders, newest first, paged.
  Future<PaginatedResult<PayoutEntryModel>> getPayouts(
    String restaurantId, {
    int page = 1,
  }) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantPayouts(restaurantId),
      queryParameters: {'page': page},
    );
    final items = (res.data!['data'] as List<dynamic>)
        .map((e) => PayoutEntryModel.fromJson(e as Map<String, dynamic>))
        .toList();
    final meta = res.data!['meta'] as Map<String, dynamic>?;
    return PaginatedResult(
      items: items,
      meta: ApiMeta(
        count: meta?['count'] as int? ?? items.length,
        next: meta?['next'] as String?,
        previous: meta?['previous'] as String?,
      ),
    );
  });

  /// #111 GET /restaurants/{id}/wallet/ → balance, recent entries and statements.
  Future<WalletModel> getWallet(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantWallet(restaurantId),
    );
    return WalletModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #112 GET /wallet/statements/{id}/ → the statement with its entries. Another
  /// restaurant's statement is a 404.
  Future<PayoutStatementModel> getStatement(String statementId) =>
      apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.walletStatement(statementId),
        );
        return PayoutStatementModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  /// #119 GET /restaurants/{id}/upi/ → the saved UPI ID, or null when none.
  Future<String?> getUpiId(String restaurantId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.restaurantUpi(restaurantId),
    );
    final data = res.data!['data'];
    return data is Map<String, dynamic> ? data['upi_id'] as String? : null;
  });

  /// #119 PUT /restaurants/{id}/upi/ → the saved UPI ID. Null (or blank) removes it.
  Future<String?> saveUpiId(String restaurantId, String? upiId) =>
      apiCall(() async {
        final value = upiId?.trim() ?? '';
        final res = await _dio.put<Map<String, dynamic>>(
          ApiEndpoints.restaurantUpi(restaurantId),
          data: {'upi_id': value.isEmpty ? null : value},
        );
        final data = res.data!['data'];
        return data is Map<String, dynamic> ? data['upi_id'] as String? : null;
      });
}
