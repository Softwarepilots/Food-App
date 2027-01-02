import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/models/tracking_model.dart';

/// OpenStreetMap with the restaurant, drop-off and rider pins, framed to show all of them.
/// Pure display: the caller passes the points (from #71 and the phone's GPS).
class TrackingMap extends StatelessWidget {
  final MapPointModel? restaurant;
  final MapPointModel? delivery;
  final MapPointModel? rider;

  const TrackingMap({super.key, this.restaurant, this.delivery, this.rider});

  static LatLng _ll(MapPointModel p) => LatLng(p.latitude, p.longitude);

  @override
  Widget build(BuildContext context) {
    final points = [restaurant, delivery, rider].whereType<MapPointModel>().map(_ll).toList();
    if (points.isEmpty) {
      return const Center(child: Icon(Icons.map_outlined, size: 48, color: AppColors.textDisabled));
    }
    final rest = restaurant, drop = delivery, me = rider;
    return FlutterMap(
      options: MapOptions(
        initialCenter: points.first,
        initialZoom: 15,
        initialCameraFit: points.length > 1
            ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(56), maxZoom: 17)
            : null,
      ),
      children: [
        TileLayer(urlTemplate: AppConstants.mapTileUrl, userAgentPackageName: AppConstants.mapUserAgentPackage),
        // The line runs to where the Pilot is heading: the drop, or the restaurant when the
        // map shows only the pickup leg.
        if (me != null && (drop ?? rest) != null)
          PolylineLayer(
            polylines: [
              Polyline(points: [_ll(me), _ll((drop ?? rest)!)], color: AppColors.primary.withValues(alpha: 0.5), strokeWidth: 3),
            ],
          ),
        MarkerLayer(
          markers: [
            if (rest != null) _pin(_ll(rest), Icons.storefront, AppColors.secondaryDark),
            if (drop != null) _pin(_ll(drop), Icons.home, AppColors.primary),
            if (me != null) _pin(_ll(me), Icons.two_wheeler, AppColors.success),
          ],
        ),
        RichAttributionWidget(
          attributions: [
            TextSourceAttribution(
              'OpenStreetMap contributors',
              onTap: () => launchUrl(Uri.parse('https://openstreetmap.org/copyright')),
            ),
          ],
        ),
      ],
    );
  }

  static Marker _pin(LatLng point, IconData icon, Color color) => Marker(
    point: point,
    width: 40,
    height: 40,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
      child: Icon(icon, color: color, size: 22),
    ),
  );
}
