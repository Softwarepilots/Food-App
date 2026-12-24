import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/bank_account_model.dart';
import '../models/payout_entry_model.dart';

/// Wallet & Payouts: the payout bank account (#103, #104) and the payout ledger (#105).
/// There is no payout system behind these: the ledger is what each delivered order earned.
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
}
