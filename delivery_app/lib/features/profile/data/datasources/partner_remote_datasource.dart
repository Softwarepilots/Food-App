import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/partner_profile_model.dart';
import '../models/rider_document_model.dart';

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
  /// The server upper-cases both numbers. Missing documents (#59) or bank account (#60) are a
  /// [ValidationException] that names them; a second submit is a 409.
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

  /// #58 GET /delivery/partners/me/documents/ → the Setup files uploaded so far.
  Future<List<RiderDocumentModel>> getDocuments() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.myDocuments);
    return (res.data!['data'] as List<dynamic>)
        .map(
          (json) => RiderDocumentModel.fromJson(json as Map<String, dynamic>),
        )
        .toList();
  });

  /// #59 POST /delivery/partners/me/documents/ (multipart) → the saved file. The same type again
  /// replaces it. Refused (409) once an admin has verified the rider.
  Future<RiderDocumentModel> uploadDocument({
    required RiderDocumentType type,
    required String fileName,
    required Uint8List bytes,
  }) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.myDocuments,
      data: FormData.fromMap({
        'document_type': type.apiValue,
        'file': MultipartFile.fromBytes(bytes, filename: fileName),
      }),
      options: Options(
        contentType: Headers.multipartFormDataContentType,
        sendTimeout: AppConstants.uploadTimeout,
        receiveTimeout: AppConstants.uploadTimeout,
      ),
    );
    return RiderDocumentModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });

  /// #60 PUT /delivery/partners/me/bank-account/. The answer carries only the last 4 digits,
  /// so there is nothing to return.
  Future<void> saveBankAccount({
    required String accountNumber,
    required String ifscCode,
  }) => apiCall(() async {
    await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.myBankAccount,
      data: {'account_number': accountNumber, 'ifsc_code': ifscCode},
    );
  });

  /// #120 PUT /delivery/partners/me/upi/ `{upi_id}` → the saved UPI ID (null removes it).
  /// Allowed even after verification, unlike the bank account; a bad ID is a
  /// [ValidationException] on `upi_id`.
  Future<String?> saveUpiId(String? upiId) => apiCall(() async {
    final res = await _dio.put<Map<String, dynamic>>(
      ApiEndpoints.myUpi,
      data: {'upi_id': upiId},
    );
    return (res.data!['data'] as Map<String, dynamic>)['upi_id'] as String?;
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
