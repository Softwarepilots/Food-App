import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/place_address_model.dart';
import '../providers/location_picker_provider.dart';

/// Full-screen "where is your restaurant?" map: a fixed pin in the centre that the owner drags
/// the map under, starting on the phone's live location ([initial] null, Setup) or on the saved
/// pin (Settings). **Confirm location** pops a [PickedLocation] for the caller to use.
class LocationPickerScreen extends ConsumerStatefulWidget {
  final PickedLocation? initial;

  const LocationPickerScreen({super.key, this.initial});

  @override
  ConsumerState<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  final _map = MapController();

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _confirm(LocationPickerState s) =>
      context.pop(PickedLocation(latitude: s.latitude, longitude: s.longitude, place: s.place));

  @override
  Widget build(BuildContext context) {
    final provider = locationPickerProvider(widget.initial);
    final s = ref.watch(provider);
    final notifier = ref.read(provider.notifier);

    // A GPS fix moves the map; drags already did.
    ref.listen(provider.select((s) => s.recenterCount), (_, _) {
      final now = ref.read(provider);
      _map.move(LatLng(now.latitude, now.longitude), 17);
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Restaurant location')),
      body: Column(
        children: [
          Expanded(
            child: ColoredBox(
              color: AppColors.chipBackground,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: LatLng(s.latitude, s.longitude),
                      initialZoom: s.hasPin ? 17 : 14,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                      onPositionChanged: (camera, hasGesture) {
                        if (hasGesture) notifier.pinMoved(camera.center.latitude, camera.center.longitude);
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: AppConstants.mapTileUrl,
                        userAgentPackageName: AppConstants.mapUserAgentPackage,
                      ),
                      RichAttributionWidget(
                        alignment: AttributionAlignment.bottomLeft,
                        attributions: [TextSourceAttribution('OpenStreetMap contributors')],
                      ),
                    ],
                  ),
                  // The pin's tip sits on the map's centre: lift the icon by its height.
                  const IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 44),
                        child: Icon(Icons.storefront, size: 44, color: AppColors.primary),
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
                      onPressed: s.isLocating ? null : notifier.useCurrentLocation,
                      icon: s.isLocating
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.my_location),
                      label: const Text('Use current location'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _ConfirmCard(state: s, onConfirm: () => _confirm(s), onOpenSettings: notifier.openSettings),
        ],
      ),
    );
  }
}

/// The spot under the pin and **Confirm location**, enabled once the pin is the owner's own.
class _ConfirmCard extends StatelessWidget {
  final LocationPickerState state;
  final VoidCallback onConfirm;
  final Future<bool> Function() onOpenSettings;

  const _ConfirmCard({required this.state, required this.onConfirm, required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    final s = state;
    final place = s.place;
    final muted = AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary);

    final (String title, String subtitle) = switch (s) {
      _ when s.isLocating => ('Finding your location…', 'Hold on, this takes a few seconds.'),
      _ when !s.hasPin => ('Move the map to your restaurant', 'Drag the map until the pin is on your entrance.'),
      _ when s.isResolving && place == null => ('Looking up this spot…', ''),
      _ when place == null => ('Pinned location', "We couldn't name this spot; you can type the address."),
      _ => (place.title, place.subtitle),
    };
    final failure = s.failure;

    return Material(
      color: AppColors.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your restaurant is here', style: muted),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(Icons.location_on, color: AppColors.primary),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: AppTextStyles.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(subtitle, style: muted),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (failure != null && !s.hasPin) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: Text(failure.message, style: muted.copyWith(color: AppColors.error))),
                    // Browsers have no app-settings page; the site's permission lives in the address bar.
                    if (failure.code == 'location_denied' && !kIsWeb)
                      TextButton(onPressed: onOpenSettings, child: const Text('Settings')),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              AppButton(label: 'Confirm location', onPressed: s.hasPin && !s.isLocating ? onConfirm : null),
            ],
          ),
        ),
      ),
    );
  }
}
