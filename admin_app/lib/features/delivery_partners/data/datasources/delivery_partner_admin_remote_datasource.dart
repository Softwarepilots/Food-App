import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_response.dart';
import '../models/delivery_partner_admin_model.dart';
import '../models/rider_kyc_model.dart';

class DeliveryPartnerAdminRemoteDataSource {
  DeliveryPartnerAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #50 GET /delivery/admin/partners/ `?is_verified` → riders, newest first.
  // ponytail: one page of 100 (the API max); add paging when there are more riders.
  Future<PaginatedResult<DeliveryPartnerAdminModel>> getPartners({
    bool? isVerified,
  }) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.adminPartners,
      queryParameters: {'is_verified': ?isVerified, 'page_size': 100},
    );
    final items = (res.data!['data'] as List<dynamic>)
        .map(
          (json) =>
              DeliveryPartnerAdminModel.fromJson(json as Map<String, dynamic>),
        )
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

  /// #61 GET /delivery/admin/partners/{id}/documents/ → the Setup files with links that expire,
  /// the licence number and the bank account.
  Future<RiderKycModel> getKyc(String partnerId) => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.partnerDocuments(partnerId),
    );
    return RiderKycModel.fromJson(res.data!['data'] as Map<String, dynamic>);
  });

  /// #51 POST /delivery/admin/partners/{id}/verify/ `{ is_verified }` → the updated row.
  /// The server writes an audit row; unverifying a rider on a delivery is a 409.
  Future<DeliveryPartnerAdminModel> setVerified(
    String partnerId,
    bool isVerified,
  ) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.verifyPartner(partnerId),
      data: {'is_verified': isVerified},
    );
    return DeliveryPartnerAdminModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });
}
