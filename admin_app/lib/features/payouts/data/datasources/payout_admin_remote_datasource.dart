import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/payout_models.dart';

class PayoutAdminRemoteDataSource {
  PayoutAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #113 GET /wallet/admin/balances/ `?party&search&page` → balances, largest |balance| first.
  Future<PaginatedResult<WalletBalanceModel>> getBalances({
    required WalletParty party,
    String? search,
    int page = 1,
  }) => apiCall(() async {
    final query = search?.trim() ?? '';
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.walletBalances,
      queryParameters: {
        'party': party.apiValue,
        if (query.isNotEmpty) 'search': query,
        'page': page,
      },
    );
    return _page(res.data!, WalletBalanceModel.fromJson);
  });

  /// #114 POST /wallet/admin/entries/ → 201 the new entry. Audited on the server.
  /// The amount goes as a 2-dp string so no float rounding reaches the ledger.
  Future<WalletEntryModel> createEntry({
    required WalletParty party,
    required String partyId,
    required WalletEntryKind kind,
    required double amount,
    String? note,
  }) => apiCall(() async {
    final trimmedNote = note?.trim() ?? '';
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.walletEntries,
      data: {
        'party': party.apiValue,
        'party_id': partyId,
        'kind': kind.apiValue,
        'amount': amount.toStringAsFixed(2),
        if (trimmedNote.isNotEmpty) 'note': trimmedNote,
      },
    );
    return WalletEntryModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #115 GET /wallet/admin/statements/ `?status&party&page`. `status`/`party` are `all` when
  /// not filtering.
  Future<PaginatedResult<PayoutStatementModel>> getStatements({
    required String status,
    WalletParty? party,
    int page = 1,
  }) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.payoutStatements,
      queryParameters: {
        'status': status,
        'party': party?.apiValue ?? 'all',
        'page': page,
      },
    );
    return _page(res.data!, PayoutStatementModel.fromJson);
  });

  /// #116 POST /wallet/admin/statements/generate/ → `{created, statements}`. Safe to run twice:
  /// a party that already has last week's statement gets nothing new.
  Future<List<PayoutStatementModel>> generateStatements() => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.generateStatements,
    );
    final data = res.data!['data'] as Map<String, dynamic>;
    return (data['statements'] as List<dynamic>? ?? [])
        .map((e) => PayoutStatementModel.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  /// #117 POST /wallet/admin/statements/{id}/pay/ `{reference}` → the paid statement.
  /// Records a payment made outside the app; already paid returns it unchanged.
  Future<PayoutStatementModel> markPaid(String id, String reference) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.payStatement(id),
          data: {'reference': reference.trim()},
        );
        return PayoutStatementModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  /// #118 GET /wallet/admin/statements/export/ `?status` → text/csv bytes (no envelope).
  /// Goes through the shared Dio, so the auth interceptor still adds the token and refreshes.
  Future<StatementsCsv> exportStatements({
    required String status,
  }) => apiCall(() async {
    try {
      final res = await _dio.get<List<int>>(
        ApiEndpoints.exportStatements,
        queryParameters: {'status': status},
        options: Options(responseType: ResponseType.bytes),
      );
      return StatementsCsv(
        fileName: _fileName(res.headers.value('content-disposition')),
        bytes: res.data ?? const [],
      );
    } on DioException catch (e) {
      // Errors still come back as the JSON envelope, but as raw bytes here: decode them so
      // mapDioError shows the server's message.
      final data = e.response?.data;
      if (data is List<int>) {
        try {
          e.response!.data = jsonDecode(utf8.decode(data));
        } on FormatException {
          // Not JSON: fall back to the generic message.
        }
      }
      rethrow;
    }
  });

  static String _fileName(String? contentDisposition) {
    final match = RegExp(
      r'filename="?([^";]+)"?',
    ).firstMatch(contentDisposition ?? '');
    if (match != null) return match.group(1)!;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return 'garuda-statements-$today.csv';
  }

  static PaginatedResult<T> _page<T>(
    Map<String, dynamic> body,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final items = (body['data'] as List<dynamic>)
        .map((json) => fromJson(json as Map<String, dynamic>))
        .toList();
    final meta = body['meta'] as Map<String, dynamic>?;
    return PaginatedResult(
      items: items,
      meta: ApiMeta(
        count: meta?['count'] as int? ?? items.length,
        next: meta?['next'] as String?,
        previous: meta?['previous'] as String?,
      ),
    );
  }
}
