import 'package:geolocator/geolocator.dart';

import '../../../../core/error/app_exception.dart';

/// The phone's GPS, wrapped like any other datasource so providers never touch the plugin.
/// Used once per Add Address visit ("use my current location"), so it asks for
/// "while in use" permission only and never tracks in the background.
class DeviceLocationDataSource {
  const DeviceLocationDataSource();

  /// The current position. Throws a [ServerException] with code `location_disabled` /
  /// `location_denied` when location is off or refused, so the screen can say why and
  /// the customer can still drag the map by hand.
  Future<({double latitude, double longitude})> currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ServerException(
        'Turn on location services, or move the map to your address.',
        code: 'location_disabled',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const ServerException(
        'Allow location access, or move the map to your address.',
        code: 'location_denied',
      );
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return (latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      // Indoors a fresh fix often times out: the phone's last known point is close enough
      // to start from (the customer fine-tunes the pin on the map).
      final last = await lastKnownPosition();
      if (last != null) return last;
      // Timeouts and platform errors: the map stays usable, so one generic message is enough.
      throw const ServerException(
        "Couldn't find your location. Move the map to your address.",
        code: 'location_unavailable',
      );
    }
  }

  /// The phone's last known point, instantly and without asking (null when there is none,
  /// permission isn't granted yet, or the platform can't say, e.g. web).
  Future<({double latitude, double longitude})?> lastKnownPosition() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final p = await Geolocator.getLastKnownPosition();
      return p == null ? null : (latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Opens the phone's settings page for this app, for a customer who denied permission for good.
  Future<bool> openSettings() => Geolocator.openAppSettings();
}
