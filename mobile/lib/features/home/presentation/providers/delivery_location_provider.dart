import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../checkout/data/models/address_model.dart';
import '../../../checkout/presentation/providers/address_provider.dart';
import '../../../checkout/presentation/providers/location_picker_provider.dart';

/// Where the customer wants food delivered, as shown in Home's location pill: their GPS
/// position (looked up on launch) or a saved address they picked. The restaurant list
/// sends it to #13 so only restaurants that deliver there show up.
class DeliveryLocationState extends Equatable {
  final double? latitude;
  final double? longitude;

  /// Short name for the pill, e.g. "Nehru Nagar" or "Home"; null until known.
  final String? label;

  /// The line under it, e.g. "Karaikal, Puducherry 609602".
  final String? detail;

  /// The saved address in use, or null for the GPS position.
  final String? addressId;
  final bool isLocating;
  final Failure? failure;

  const DeliveryLocationState({
    this.latitude,
    this.longitude,
    this.label,
    this.detail,
    this.addressId,
    this.isLocating = false,
    this.failure,
  });

  bool get hasPoint => latitude != null && longitude != null;

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    label,
    detail,
    addressId,
    isLocating,
    failure,
  ];
}

class DeliveryLocationNotifier extends Notifier<DeliveryLocationState> {
  /// Only the newest lookup may set the state (a late GPS or address reply is dropped).
  int _request = 0;
  bool _disposed = false;

  /// True when a reply that just arrived should be dropped: a newer lookup started, or
  /// the provider is gone (e.g. logout reset it).
  bool _stale(int request) => _disposed || request != _request;

  @override
  DeliveryLocationState build() {
    ref.onDispose(() => _disposed = true);
    Future.microtask(useCurrentLocation);
    return const DeliveryLocationState(isLocating: true);
  }

  /// The phone's position: its last known point at once (when there is one), then a
  /// fresh fix, then the area name for the pill. If location is off or refused, falls
  /// back to the customer's default saved address.
  Future<void> useCurrentLocation() async {
    if (_disposed) return;
    final request = ++_request;
    final device = ref.read(deviceLocationDataSourceProvider);
    state = DeliveryLocationState(
      latitude: state.addressId == null ? state.latitude : null,
      longitude: state.addressId == null ? state.longitude : null,
      label: state.addressId == null ? state.label : null,
      detail: state.addressId == null ? state.detail : null,
      isLocating: true,
    );
    final last = await device.lastKnownPosition();
    if (_stale(request)) return;
    if (last != null && !state.hasPoint) {
      state = DeliveryLocationState(
        latitude: last.latitude,
        longitude: last.longitude,
        isLocating: true,
      );
    }
    try {
      final p = await device.currentPosition();
      if (_stale(request)) return;
      state = DeliveryLocationState(
        latitude: p.latitude,
        longitude: p.longitude,
        label: state.label,
        detail: state.detail,
        isLocating: false,
      );
      await _nameArea(request, p.latitude, p.longitude);
    } catch (e) {
      if (_stale(request)) return;
      if (_useDefaultAddress()) return;
      state = DeliveryLocationState(
        latitude: state.latitude,
        longitude: state.longitude,
        label: state.label,
        detail: state.detail,
        failure: Failure.fromException(e),
      );
      if (state.hasPoint && state.label == null) {
        await _nameArea(request, state.latitude!, state.longitude!);
      }
    }
  }

  /// A saved address picked in the location sheet. Also becomes Checkout's address.
  void useAddress(AddressModel address) {
    _request++;
    ref.read(addressListProvider.notifier).selectAddress(address.id);
    state = DeliveryLocationState(
      latitude: address.latitude,
      longitude: address.longitude,
      label: address.displayLabel,
      detail: address.fullAddress,
      addressId: address.id,
    );
  }

  bool _useDefaultAddress() {
    final addresses = ref.read(addressListProvider).addresses;
    if (addresses.isEmpty) return false;
    final address =
        addresses.where((a) => a.isDefault).firstOrNull ?? addresses.first;
    useAddress(address);
    return true;
  }

  /// Area name for the pill. Best effort: without it the pill says "Current location".
  Future<void> _nameArea(int request, double latitude, double longitude) async {
    try {
      final place = await ref
          .read(geocodingRemoteDataSourceProvider)
          .reverse(latitude: latitude, longitude: longitude);
      if (_stale(request) || place == null) return;
      final label = place.title.isNotEmpty
          ? place.title
          : (place.area.isNotEmpty ? place.area : place.city);
      state = DeliveryLocationState(
        latitude: state.latitude,
        longitude: state.longitude,
        label: label.isEmpty ? null : label,
        detail: place.subtitle.isEmpty ? null : place.subtitle,
        isLocating: state.isLocating,
        failure: state.failure,
      );
    } catch (_) {}
  }
}

final deliveryLocationProvider =
    NotifierProvider<DeliveryLocationNotifier, DeliveryLocationState>(
      DeliveryLocationNotifier.new,
    );
