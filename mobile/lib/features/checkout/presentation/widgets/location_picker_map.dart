import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../providers/location_picker_provider.dart';

/// Add Address step 1 map: a fixed pin in the middle of an OpenStreetMap the customer
/// drags under it, plus a "use my current location" button. Fills its parent; the
/// pin's point is what gets saved.
class LocationPickerMap extends ConsumerStatefulWidget {
  const LocationPickerMap({super.key});

  @override
  ConsumerState<LocationPickerMap> createState() => _LocationPickerMapState();
}

class _LocationPickerMapState extends ConsumerState<LocationPickerMap> {
  final _controller = MapController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final picker = ref.watch(locationPickerProvider);
    final notifier = ref.read(locationPickerProvider.notifier);

    // A GPS fix moves the map; drags already did.
    ref.listen(locationPickerProvider.select((s) => s.recenterCount), (_, _) {
      final s = ref.read(locationPickerProvider);
      _controller.move(LatLng(s.latitude, s.longitude), 17);
    });

    return ColoredBox(
      color: AppColors.chipBackground,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: LatLng(picker.latitude, picker.longitude),
              initialZoom: picker.hasPin ? 17 : 14,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) {
                  notifier.pinMoved(
                    camera.center.latitude,
                    camera.center.longitude,
                  );
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: AppConstants.mapTileUrl,
                userAgentPackageName: AppConstants.mapUserAgentPackage,
              ),
              if (picker.deviceLatitude != null &&
                  picker.deviceLongitude != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: LatLng(
                        picker.deviceLatitude!,
                        picker.deviceLongitude!,
                      ),
                      width: 44,
                      height: 44,
                      child: const _YouAreHereDot(),
                    ),
                  ],
                ),
              RichAttributionWidget(
                alignment: AttributionAlignment.bottomLeft,
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
          // The pin's tip sits on the map's centre: lift the icon by its height.
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 44),
                child: Icon(
                  Icons.location_on,
                  size: 44,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              heroTag: null,
              backgroundColor: AppColors.surface,
              foregroundColor: AppColors.primary,
              onPressed: picker.isLocating ? null : notifier.useCurrentLocation,
              icon: picker.isLocating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              label: const Text('Use current location'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The phone's position under the pin: a blue dot in a soft halo, as map apps show it.
class _YouAreHereDot extends StatelessWidget {
  const _YouAreHereDot();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.locationBlue.withValues(alpha: 0.18),
      ),
      child: Center(
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.locationBlue,
            border: Border.all(color: AppColors.surface, width: 2.5),
          ),
        ),
      ),
    );
  }
}
