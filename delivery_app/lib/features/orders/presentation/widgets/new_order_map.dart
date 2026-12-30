import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';

/// New Order's map: the Pilot's scooter pin, the restaurant's fork-and-knife pin and a dashed
/// curve between them, framed to show both. Either point may be missing (no GPS yet, an old
/// restaurant without a pin); with neither it shows a plain cream panel.
class NewOrderMap extends StatelessWidget {
  final LatLng? pilot;
  final LatLng? restaurant;

  /// Room kept clear of pins at the top (Deny + logo) and bottom (the card's tab).
  final EdgeInsets framePadding;

  const NewOrderMap({
    super.key,
    this.pilot,
    this.restaurant,
    this.framePadding = const EdgeInsets.fromLTRB(56, 120, 56, 72),
  });

  @override
  Widget build(BuildContext context) {
    final points = [pilot, restaurant].whereType<LatLng>().toList();
    if (points.isEmpty) {
      return const ColoredBox(
        color: AppColors.chipBackground,
        child: Center(
          child: Icon(
            Icons.map_outlined,
            size: 56,
            color: AppColors.textDisabled,
          ),
        ),
      );
    }
    final from = pilot, to = restaurant;
    return FlutterMap(
      // Key on the points: the camera fit only applies on first build.
      key: ValueKey(points),
      options: MapOptions(
        initialCenter: points.last,
        initialZoom: 15,
        initialCameraFit: points.length > 1
            ? CameraFit.coordinates(
                coordinates: points,
                padding: framePadding,
                maxZoom: 17,
              )
            : null,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: AppConstants.mapTileUrl,
          userAgentPackageName: AppConstants.mapUserAgentPackage,
        ),
        if (from != null && to != null)
          PolylineLayer(
            polylines: [
              Polyline(
                points: curveBetween(from, to),
                color: AppColors.primary,
                strokeWidth: 3.5,
                pattern: StrokePattern.dashed(segments: const [12, 8]),
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (to != null) _pin(to, Icons.restaurant_rounded),
            if (from != null) _pin(from, Icons.delivery_dining_rounded),
          ],
        ),
        RichAttributionWidget(
          attributions: [
            TextSourceAttribution(
              'OpenStreetMap contributors',
              onTap: () =>
                  launchUrl(Uri.parse('https://openstreetmap.org/copyright')),
            ),
          ],
        ),
      ],
    );
  }

  /// A maroon map pin with a white icon, its tip on [point].
  static Marker _pin(LatLng point, IconData icon) => Marker(
    point: point,
    width: 64,
    height: 64,
    alignment: Alignment.topCenter,
    child: Stack(
      alignment: Alignment.topCenter,
      children: [
        const Icon(Icons.location_on, size: 64, color: AppColors.primary),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Icon(icon, size: 24, color: AppColors.surface),
        ),
      ],
    ),
  );
}

/// A gentle arc from [a] to [b] (quadratic Bézier, control point pushed sideways by a
/// quarter of the distance), so the route reads as "travel" rather than a ruler line.
List<LatLng> curveBetween(LatLng a, LatLng b, {int steps = 24}) {
  final midLat = (a.latitude + b.latitude) / 2;
  final midLng = (a.longitude + b.longitude) / 2;
  final dLat = b.latitude - a.latitude;
  final dLng = b.longitude - a.longitude;
  final c = LatLng(midLat - dLng * 0.25, midLng + dLat * 0.25);
  return [
    for (var i = 0; i <= steps; i++)
      () {
        final t = i / steps, u = 1 - t;
        return LatLng(
          u * u * a.latitude + 2 * u * t * c.latitude + t * t * b.latitude,
          u * u * a.longitude + 2 * u * t * c.longitude + t * t * b.longitude,
        );
      }(),
  ];
}
