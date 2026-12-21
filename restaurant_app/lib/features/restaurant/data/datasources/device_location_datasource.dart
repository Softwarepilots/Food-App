import 'package:geolocator/geolocator.dart';

import '../../../../core/error/app_exception.dart';

/// The phone's GPS, wrapped like any other datasource so providers never touch the plugin.
/// Read once when the owner opens the location picker ("while in use" only, never background).
class DeviceLocationDataSource {
  const DeviceLocationDataSource();

  /// The current position. Throws a [ServerException] with code `location_disabled` /
  /// `location_denied` / `location_unavailable`, so the picker says why and the owner can
  /// still drag the map to the restaurant by hand.
  Future<({double latitude, double longitude})> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ServerException(
        'Turn on location services, or move the map to your restaurant.',
        code: 'location_disabled',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw const ServerException(
        'Allow location access, or move the map to your restaurant.',
        code: 'location_denied',
      );
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      return (latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      // Timeouts and platform errors: the map stays usable, so one message covers them.
      throw const ServerException(
        "Couldn't find your location. Move the map to your restaurant.",
        code: 'location_unavailable',
      );
    }
  }

  /// Opens the phone's settings page for this app, for an owner who denied permission for good.
  Future<bool> openSettings() => Geolocator.openAppSettings();
}
