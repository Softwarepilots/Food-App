import 'package:geolocator/geolocator.dart';

import '../../../../core/error/app_exception.dart';

/// The phone's GPS, wrapped like any other datasource so providers never touch the plugin.
/// Foreground only: the rider agreed to share location while the app is open, so this asks
/// for "while in use" permission and never for background access.
class DeviceLocationDataSource {
  const DeviceLocationDataSource();

  /// Ensures location services are on and permission is granted, asking once if needed.
  /// Throws a [ServerException] with code `location_disabled` / `location_denied` otherwise.
  Future<void> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ServerException(
        'Turn on location services to share your position with the customer.',
        code: 'location_disabled',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw const ServerException(
        'Allow location access so the customer can follow the delivery.',
        code: 'location_denied',
      );
    }
  }

  /// Position updates as the rider moves. [distanceFilterMeters] skips GPS jitter while
  /// standing still (e.g. waiting at the restaurant).
  Stream<Position> positions({int distanceFilterMeters = 10}) => Geolocator.getPositionStream(
    locationSettings: LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: distanceFilterMeters),
  );

  /// Opens the phone's settings page for this app, for a rider who denied permission for good.
  Future<bool> openSettings() => Geolocator.openAppSettings();
}
