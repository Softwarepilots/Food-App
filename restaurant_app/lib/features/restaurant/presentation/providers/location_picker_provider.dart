import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../data/datasources/device_location_datasource.dart';
import '../../data/datasources/geocoding_remote_datasource.dart';
import '../../data/models/place_address_model.dart';

final deviceLocationDataSourceProvider = Provider<DeviceLocationDataSource>((ref) => const DeviceLocationDataSource());

final geocodingRemoteDataSourceProvider = Provider<GeocodingRemoteDataSource>(
  (ref) => GeocodingRemoteDataSource(GeocodingRemoteDataSource.createDio()),
);

class LocationPickerState extends Equatable {
  final double latitude;
  final double longitude;

  /// True once the point is the owner's (GPS, a drag, or the saved pin), not the Karaikal
  /// default, so a restaurant is never saved at a made-up location.
  final bool hasPin;
  final bool isLocating;
  final bool isResolving;

  /// The latest address text for the pin, shown on the card and handed back on confirm.
  final PlaceAddressModel? place;

  /// Bumped when the map should fly to the point (a GPS fix); drags don't need it.
  final int recenterCount;
  final Failure? failure;

  const LocationPickerState({
    this.latitude = AppConstants.mapDefaultLatitude,
    this.longitude = AppConstants.mapDefaultLongitude,
    this.hasPin = false,
    this.isLocating = false,
    this.isResolving = false,
    this.place,
    this.recenterCount = 0,
    this.failure,
  });

  LocationPickerState copyWith({
    double? latitude,
    double? longitude,
    bool? hasPin,
    bool? isLocating,
    bool? isResolving,
    PlaceAddressModel? place,
    int? recenterCount,
    Failure? failure,
    bool clearFailure = false,
    bool clearPlace = false,
  }) =>
      LocationPickerState(
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        hasPin: hasPin ?? this.hasPin,
        isLocating: isLocating ?? this.isLocating,
        isResolving: isResolving ?? this.isResolving,
        place: clearPlace ? null : (place ?? this.place),
        recenterCount: recenterCount ?? this.recenterCount,
        failure: clearFailure ? null : (failure ?? this.failure),
      );

  @override
  List<Object?> get props => [latitude, longitude, hasPin, isLocating, isResolving, place, recenterCount, failure];
}

/// The location picker, keyed by where it opens: `null` (Setup) starts on the phone's live
/// location; a saved pin (Settings) starts there and only uses GPS when asked. Each settled
/// pin is turned into address text.
class LocationPickerNotifier extends AutoDisposeFamilyNotifier<LocationPickerState, PickedLocation?> {
  Timer? _debounce;

  /// Only the newest lookup may update the state; an older reply arriving late is dropped.
  int _lookup = 0;
  bool _disposed = false;

  @override
  LocationPickerState build(PickedLocation? initial) {
    ref.onDispose(() {
      _disposed = true;
      _debounce?.cancel();
    });
    if (initial == null) {
      Future.microtask(useCurrentLocation);
      return const LocationPickerState();
    }
    return LocationPickerState(
      latitude: initial.latitude,
      longitude: initial.longitude,
      hasPin: true,
      place: initial.place,
    );
  }

  Future<void> useCurrentLocation() async {
    if (state.isLocating) return;
    state = state.copyWith(isLocating: true, clearFailure: true);
    try {
      final p = await ref.read(deviceLocationDataSourceProvider).currentPosition();
      if (_disposed) return;
      state = state.copyWith(
        latitude: p.latitude,
        longitude: p.longitude,
        hasPin: true,
        isLocating: false,
        recenterCount: state.recenterCount + 1,
      );
      _resolveSoon();
    } catch (e) {
      if (_disposed) return;
      state = state.copyWith(isLocating: false, failure: Failure.fromException(e));
    }
  }

  /// The owner dragged the map; the pin is its centre.
  void pinMoved(double latitude, double longitude) {
    state = state.copyWith(latitude: latitude, longitude: longitude, hasPin: true);
    _resolveSoon();
  }

  Future<bool> openSettings() => ref.read(deviceLocationDataSourceProvider).openSettings();

  void _resolveSoon() {
    _debounce?.cancel();
    _debounce = Timer(AppConstants.reverseGeocodeDebounce, _resolve);
  }

  Future<void> _resolve() async {
    final id = ++_lookup;
    final lat = state.latitude, lng = state.longitude;
    state = state.copyWith(isResolving: true);
    try {
      final place = await ref.read(geocodingRemoteDataSourceProvider).reverse(latitude: lat, longitude: lng);
      if (_disposed || id != _lookup) return;
      // A spot OSM can't name clears the old text rather than showing the previous street.
      state = state.copyWith(isResolving: false, place: place, clearPlace: place == null);
    } catch (_) {
      // Address text is a convenience: the owner can type it, so a failed lookup is silent.
      if (!_disposed && id == _lookup) state = state.copyWith(isResolving: false);
    }
  }
}

final locationPickerProvider =
    NotifierProvider.autoDispose.family<LocationPickerNotifier, LocationPickerState, PickedLocation?>(
  LocationPickerNotifier.new,
);
