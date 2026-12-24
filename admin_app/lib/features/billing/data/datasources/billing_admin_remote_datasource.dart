import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/storage/api_cache.dart';
import '../models/billing_settings_model.dart';

class BillingAdminRemoteDataSource {
  BillingAdminRemoteDataSource(this._dio, {ApiCache? cache})
    : _cache = cache ?? ApiCache.memory();

  final Dio _dio;
  final ApiCache _cache;

  static BillingSettingsModel _parse(Map<String, dynamic> body) =>
      BillingSettingsModel.fromJson(body['data'] as Map<String, dynamic>);

  /// The last #108 / #109 reply; null when nothing is saved.
  BillingSettingsModel? cachedSettings() =>
      _cache.read(ApiEndpoints.billingSettings, _parse);

  /// #108 GET /billing/admin/settings/ → the current rates and delivery slabs.
  Future<BillingSettingsModel> getSettings() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.billingSettings,
    );
    _cache.write(ApiEndpoints.billingSettings, res.data);
    return _parse(res.data!);
  });

  /// #109 PUT /billing/admin/settings/ → the saved settings. Replaces every slab in one
  /// transaction and is audited; bad values come back as 400 with field errors (`details.slabs`, …).
  Future<BillingSettingsModel> saveSettings(BillingSettingsModel settings) =>
      apiCall(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          ApiEndpoints.billingSettings,
          data: settings.toJson(),
        );
        _cache.write(ApiEndpoints.billingSettings, res.data);
        return BillingSettingsModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });
}
