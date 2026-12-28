import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../../../core/error/app_exception.dart';

/// The phone's GPS, wrapped like any other datasource so providers never touch the plugin.
/// Used once per Add Address visit ("use my current location"), so it asks for
/// "while in use" permission only and never tracks in the background.
class DeviceLocationDataSource {
  const DeviceLocationDataSource();

  /// A fix this close is street level: stop listening and use it.
  static const double _goodEnoughMeters = 30;

  /// How long to keep listening for a better fix; the best one so far is used after it.
  static const Duration _maxWait = Duration(seconds: 12);

  /// An older "last known" point may be from somewhere else entirely.
  static const Duration _maxLastKnownAge = Duration(minutes: 5);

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
    await _requirePrecise();
    try {
      final p = await _bestFix();
      return (latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      // Indoors a fresh fix often times out: a recent last known point is close enough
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

  /// Android 12+ lets people allow only "Approximate" location, which is 1-3 km off and
  /// names the wrong area. Asking again offers "Precise"; if it stays approximate, say so
  /// rather than show a wrong place.
  Future<void> _requirePrecise() async {
    if (kIsWeb) return;
    try {
      if (await Geolocator.getLocationAccuracy() != LocationAccuracyStatus.reduced) return;
      await Geolocator.requestPermission();
      if (await Geolocator.getLocationAccuracy() != LocationAccuracyStatus.reduced) return;
    } catch (_) {
      return; // the platform can't tell: carry on with what it gives
    }
    throw const ServerException(
      'Garuda has only approximate location. Turn on "Precise location" for Garuda in Settings, or move the map to your address.',
      code: 'location_approximate',
    );
  }

  /// Listens to the GPS until a fix is street level ([_goodEnoughMeters]), or [_maxWait]
  /// passes and the best one so far is used. A single reading is often the network's
  /// rough guess, a few hundred metres to kilometres off.
  Future<Position> _bestFix() async {
    final settings = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(accuracy: LocationAccuracy.best)
        : const LocationSettings(accuracy: LocationAccuracy.best);
    Position? best;
    final good = Completer<Position>();
    final sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (p) {
        if (best == null || p.accuracy < best!.accuracy) best = p;
        if (p.accuracy <= _goodEnoughMeters && !good.isCompleted) good.complete(p);
      },
      onError: (Object e) {
        if (!good.isCompleted) good.completeError(e);
      },
    );
    try {
      return await good.future.timeout(
        _maxWait,
        onTimeout: () => best ?? (throw TimeoutException('No location fix')),
      );
    } finally {
      await sub.cancel();
    }
  }

  /// The phone's last known point, instantly and without asking (null when there is none,
  /// it is older than [_maxLastKnownAge], permission isn't granted yet, or the platform
  /// can't say, e.g. web).
  Future<({double latitude, double longitude})?> lastKnownPosition() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final p = await Geolocator.getLastKnownPosition();
      if (p == null || DateTime.now().difference(p.timestamp) > _maxLastKnownAge) {
        return null;
      }
      return (latitude: p.latitude, longitude: p.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Opens the phone's settings page for this app, for a customer who denied permission for good.
  Future<bool> openSettings() => Geolocator.openAppSettings();
}
