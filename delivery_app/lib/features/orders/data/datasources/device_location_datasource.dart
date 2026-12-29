import 'dart:async';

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
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const ServerException(
        'Allow location access so the customer can follow the delivery.',
        code: 'location_denied',
      );
    }
  }

  /// Position updates as the rider moves. [distanceFilterMeters] skips GPS jitter while
  /// standing still (e.g. waiting at the restaurant).
  Stream<Position> positions({int distanceFilterMeters = 10}) =>
      Geolocator.getPositionStream(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterMeters,
        ),
      );

  /// One fresh, accurate fix for Arrived (#124) / Delivered (#43): the server checks it is
  /// near the restaurant / customer. A fake-GPS app's point is refused here (Android marks
  /// it as mocked), and no fix within [timeout] is a `location_timeout`.
  Future<Position> currentFix({
    Duration timeout = const Duration(seconds: 20),
  }) async {
    await ensurePermission();
    final Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeout,
        ),
      );
    } on TimeoutException {
      throw const ServerException(
        "Couldn't get your GPS position. Move to an open spot and try again.",
        code: 'location_timeout',
      );
    }
    if (position.isMocked) {
      throw const ServerException(
        'Turn off any fake GPS app. Garuda needs your real location here.',
        code: 'location_mocked',
      );
    }
    return position;
  }

  /// Opens the phone's settings page for this app, for a rider who denied permission for good.
  Future<bool> openSettings() => Geolocator.openAppSettings();
}
