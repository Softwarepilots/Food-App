import 'package:dio/dio.dart';

import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/partner_profile_model.dart';

class PartnerRemoteDataSource {
  PartnerRemoteDataSource(this._dio);

  final Dio _dio;

  /// #37 GET /delivery/partners/me/. Returns `null` when the rider hasn't created a
  /// profile yet (the server's 404), so the router can send them to Setup. Any other
  /// failure is thrown, so it isn't mistaken for "no profile" (N3).
  Future<PartnerProfileModel?> getProfile() async {
    try {
      return await apiCall(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          ApiEndpoints.myPartner,
        );
        return PartnerProfileModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });
    } on ServerException catch (e) {
      if (e.code == 'not_found') return null;
      rethrow;
    }
  }

  /// #38 POST /delivery/partners/me/ → the new profile (offline, unverified; HTTP 201).
  /// The server upper-cases both numbers. A second submit is a 409.
  Future<PartnerProfileModel> createProfile({
    required String vehicleType,
    required String vehicleNumber,
    required String licenseNumber,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.myPartner,
      data: {
        'vehicle_type': vehicleType,
        'vehicle_number': vehicleNumber.trim(),
        'license_number': licenseNumber.trim(),
      },
    );
    return PartnerProfileModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });

  /// #39 PATCH /delivery/partners/me/status/ `{ status: online|offline }` → the profile.
  /// Going online unverified is a 403; changing status during a delivery is a 409.
  Future<PartnerProfileModel> updateStatus(String status) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.myPartnerStatus,
      data: {'status': status},
    );
    return PartnerProfileModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });
}
