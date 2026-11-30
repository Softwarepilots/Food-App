import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/address_model.dart';

/// Addresses #9-#12. The server only ever touches the caller's own rows
/// (another user's id gives 404).
class AddressRemoteDataSource {
  AddressRemoteDataSource(this._dio);

  final Dio _dio;

  /// #9 GET /auth/addresses/ → the default first, then newest first.
  Future<List<AddressModel>> getAddresses() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.addresses);
    return (res.data!['data'] as List<dynamic>)
        .map((json) => AddressModel.fromJson(json as Map<String, dynamic>))
        .toList();
  });

  /// #10 POST /auth/addresses/ → the new address. The user's first address becomes the default.
  Future<AddressModel> createAddress(AddressModel address) => apiCall(() async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.addresses,
      data: address.toJson(),
    );
    return _parse(res);
  });

  /// #11 PATCH /auth/addresses/{id}/ with the edited fields.
  Future<AddressModel> updateAddress(String id, AddressModel address) =>
      apiCall(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          ApiEndpoints.address(id),
          data: address.toJson(),
        );
        return _parse(res);
      });

  /// #12 DELETE /auth/addresses/{id}/. Past orders keep their copied address text.
  Future<void> deleteAddress(String id) => apiCall(() async {
    await _dio.delete<Map<String, dynamic>>(ApiEndpoints.address(id));
  });

  /// #11 PATCH /auth/addresses/{id}/ `{ is_default: true }`. The server clears the old
  /// default in the same transaction (one default per user).
  Future<AddressModel> setDefault(String id) => apiCall(() async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.address(id),
      data: {'is_default': true},
    );
    return _parse(res);
  });

  static AddressModel _parse(Response<Map<String, dynamic>> res) =>
      AddressModel.fromJson(res.data!['data'] as Map<String, dynamic>);
}
