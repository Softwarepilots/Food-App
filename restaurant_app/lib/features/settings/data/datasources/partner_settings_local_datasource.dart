import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The owner's on-device preferences (Settings). Stored with the same secure storage the
/// tokens use; they are per device and never sent to the API.
class PartnerSettingsLocalDataSource {
  PartnerSettingsLocalDataSource([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _newOrderSoundKey = 'partner_new_order_sound';

  /// On unless the owner turned it off: a missed new order costs a sale.
  Future<bool> get newOrderSound async =>
      (await _storage.read(key: _newOrderSoundKey)) != 'false';

  Future<void> setNewOrderSound(bool value) =>
      _storage.write(key: _newOrderSoundKey, value: '$value');
}
