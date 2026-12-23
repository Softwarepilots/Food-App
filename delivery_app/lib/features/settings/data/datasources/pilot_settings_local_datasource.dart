import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The Pilot's on-device preferences (Settings). Stored with the same secure storage the
/// tokens use; they are per device and never sent to the API.
class PilotSettingsLocalDataSource {
  PilotSettingsLocalDataSource([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _autoOnlineKey = 'pilot_auto_online';
  static const String _soundKey = 'pilot_notification_sound';

  Future<bool> get autoOnline async => (await _storage.read(key: _autoOnlineKey)) == 'true';

  /// On unless the Pilot turned it off.
  Future<bool> get notificationSound async => (await _storage.read(key: _soundKey)) != 'false';

  Future<void> setAutoOnline(bool value) => _storage.write(key: _autoOnlineKey, value: '$value');

  Future<void> setNotificationSound(bool value) => _storage.write(key: _soundKey, value: '$value');
}
