import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/utils/debouncer.dart';
import '../../data/datasources/device_location_datasource.dart';
import '../../data/datasources/geocoding_remote_datasource.dart';
import '../../data/models/place_address_model.dart';

final deviceLocationDataSourceProvider = Provider<DeviceLocationDataSource>(
  (ref) => const DeviceLocationDataSource(),
);

final geocodingRemoteDataSourceProvider = Provider<GeocodingRemoteDataSource>(
  (ref) => GeocodingRemoteDataSource(
    GeocodingRemoteDataSource.createDio(),
    api: ref.watch(dioProvider),
  ),
);

class LocationPickerState extends Equatable {
  final double latitude;
  final double longitude;

  /// True once the point is the customer's (GPS or a drag), not the Karaikal default,
  /// so an address is never saved with a made-up location.
  final bool hasPin;
  final bool isLocating;
  final bool isResolving;

  /// The latest address text for the pin, used to pre-fill the form.
  final PlaceAddressModel? place;

  /// Bumped when the map should fly to [latitude]/[longitude] (a GPS fix). Drags don't
  /// bump it, since the map is already there.
  final int recenterCount;

  /// Where the phone is (the last GPS fix), drawn as a blue dot; null until known.
  final double? deviceLatitude;
  final double? deviceLongitude;
  final Failure? failure;

  const LocationPickerState({
    this.latitude = AppConstants.mapDefaultLatitude,
    this.longitude = AppConstants.mapDefaultLongitude,
    this.hasPin = false,
    this.isLocating = false,
    this.isResolving = false,
    this.place,
    this.recenterCount = 0,
    this.deviceLatitude,
    this.deviceLongitude,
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
    double? deviceLatitude,
    double? deviceLongitude,
    Failure? failure,
    bool clearFailure = false,
  }) => LocationPickerState(
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    hasPin: hasPin ?? this.hasPin,
    isLocating: isLocating ?? this.isLocating,
    isResolving: isResolving ?? this.isResolving,
    place: place ?? this.place,
    recenterCount: recenterCount ?? this.recenterCount,
    deviceLatitude: deviceLatitude ?? this.deviceLatitude,
    deviceLongitude: deviceLongitude ?? this.deviceLongitude,
    failure: clearFailure ? null : (failure ?? this.failure),
  );

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    hasPin,
    isLocating,
    isResolving,
    place,
    recenterCount,
    deviceLatitude,
    deviceLongitude,
    failure,
  ];
}

/// Add Address map picker: the pin starts on the customer's GPS position (asked once on
/// open) and follows the map as they drag it; each settled pin is turned into address text.
class LocationPickerNotifier extends AutoDisposeNotifier<LocationPickerState> {
  final _debouncer = Debouncer(delay: AppConstants.reverseGeocodeDebounce);

  /// Only the newest lookup may update the form; an older reply arriving late is dropped.
  int _lookup = 0;
  bool _disposed = false;

  @override
  LocationPickerState build() {
    ref.onDispose(() {
      _disposed = true;
      _debouncer.dispose();
    });
    Future.microtask(useCurrentLocation);
    return const LocationPickerState();
  }

  Future<void> useCurrentLocation() async {
    if (state.isLocating) return;
    state = state.copyWith(isLocating: true, clearFailure: true);
    try {
      final p = await ref
          .read(deviceLocationDataSourceProvider)
          .currentPosition();
      if (_disposed) return;
      state = state.copyWith(
        latitude: p.latitude,
        longitude: p.longitude,
        hasPin: true,
        isLocating: false,
        recenterCount: state.recenterCount + 1,
        deviceLatitude: p.latitude,
        deviceLongitude: p.longitude,
      );
      _resolveSoon();
    } catch (e) {
      if (_disposed) return;
      state = state.copyWith(
        isLocating: false,
        failure: Failure.fromException(e),
      );
    }
  }

  /// The customer dragged the map; the pin is its centre.
  void pinMoved(double latitude, double longitude) {
    state = state.copyWith(
      latitude: latitude,
      longitude: longitude,
      hasPin: true,
    );
    _resolveSoon();
  }

  Future<bool> openSettings() =>
      ref.read(deviceLocationDataSourceProvider).openSettings();

  void _resolveSoon() => _debouncer(_resolve);

  Future<void> _resolve() async {
    final id = ++_lookup;
    final lat = state.latitude, lng = state.longitude;
    state = state.copyWith(isResolving: true);
    try {
      final place = await ref
          .read(geocodingRemoteDataSourceProvider)
          .reverse(latitude: lat, longitude: lng);
      if (_disposed || id != _lookup) return;
      state = state.copyWith(isResolving: false, place: place);
    } catch (_) {
      // Address text is only a convenience: the customer can still type it, so a failed
      // lookup just stops the spinner instead of showing an error.
      if (!_disposed && id == _lookup) {
        state = state.copyWith(isResolving: false);
      }
    }
  }
}

final locationPickerProvider =
    NotifierProvider.autoDispose<LocationPickerNotifier, LocationPickerState>(
      LocationPickerNotifier.new,
    );
