import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/address_model.dart';

/// Addresses #9-#12. The server only ever touches the caller's own rows
/// (another user's id gives 404).
class AddressRemoteDataSource {
  AddressRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static List<AddressModel> _parseList(Map<String, dynamic> body) =>
      (body['data'] as List<dynamic>)
          .map((json) => AddressModel.fromJson(json as Map<String, dynamic>))
          .toList();

  /// The last #9 reply; null when nothing is saved. Kept in step with #10-#12 below so a
  /// deleted address never comes back from the saved copy.
  List<AddressModel>? cachedAddresses() =>
      _cache.read(ApiEndpoints.addresses, _parseList);

  /// Rewrites the saved #9 list with [change] applied to its raw rows.
  void _updateSaved(List<dynamic> Function(List<dynamic> rows) change) {
    final body = _cache.read(ApiEndpoints.addresses, (body) => body);
    if (body == null) return;
    _cache.write(ApiEndpoints.addresses, {
      ...body,
      'data': change(body['data'] as List<dynamic>),
    });
  }

  /// Puts the server's copy of one address into the saved list; a new default clears
  /// the old one (one default per user, as on the server).
  void _saveRow(Map<String, dynamic> row) {
    final isDefault = row['is_default'] == true;
    _updateSaved((rows) {
      final others = [
        for (final r in rows)
          if ((r as Map<String, dynamic>)['id'] != row['id'])
            isDefault ? {...r, 'is_default': false} : r,
      ];
      return isDefault ? [row, ...others] : [...others, row];
    });
  }

  /// #9 GET /auth/addresses/ → the default first, then newest first.
  Future<List<AddressModel>> getAddresses() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.addresses);
    _cache.write(ApiEndpoints.addresses, res.data);
    return _parseList(res.data!);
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
    _updateSaved(
      (rows) => [
        for (final r in rows)
          if ((r as Map<String, dynamic>)['id'] != id) r,
      ],
    );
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

  AddressModel _parse(Response<Map<String, dynamic>> res) {
    final row = res.data!['data'] as Map<String, dynamic>;
    _saveRow(row);
    return AddressModel.fromJson(row);
  }
}
