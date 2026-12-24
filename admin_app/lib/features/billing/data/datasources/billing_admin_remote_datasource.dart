import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';
import '../models/billing_settings_model.dart';

class BillingAdminRemoteDataSource {
  BillingAdminRemoteDataSource(this._dio);

  final Dio _dio;

  /// #108 GET /billing/admin/settings/ → the current rates and delivery slabs.
  Future<BillingSettingsModel> getSettings() => apiCall(() async {
    final res = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.billingSettings,
    );
    return BillingSettingsModel.fromJson(
      res.data!['data'] as Map<String, dynamic>,
    );
  });

  /// #109 PUT /billing/admin/settings/ → the saved settings. Replaces every slab in one
  /// transaction and is audited; bad values come back as 400 with field errors (`details.slabs`, …).
  Future<BillingSettingsModel> saveSettings(BillingSettingsModel settings) =>
      apiCall(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          ApiEndpoints.billingSettings,
          data: settings.toJson(),
        );
        return BillingSettingsModel.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });
}
