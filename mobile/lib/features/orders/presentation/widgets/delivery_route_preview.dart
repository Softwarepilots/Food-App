import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../data/models/order_tracking_model.dart';
import '../providers/order_tracking_provider.dart';

/// C14 live map while the order is out for delivery: the restaurant, the drop-off and the
/// rider's latest point (#71, polled). OpenStreetMap tiles, credited as their policy asks.
class DeliveryRoutePreview extends ConsumerWidget {
  final String orderId;

  const DeliveryRoutePreview({super.key, required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracking = ref.watch(orderTrackingProvider(orderId));
    final t = tracking.valueOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 220,
          decoration: BoxDecoration(
            color: AppColors.chipBackground,
            borderRadius: BorderRadius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: t == null
              ? Center(
                  child: tracking.isLoading
                      ? const CircularProgressIndicator()
                      : const Icon(Icons.map_outlined, size: 40, color: AppColors.textDisabled),
                )
              : _LiveMap(tracking: t),
        ),
        const SizedBox(height: 8),
        Text(
          _caption(t),
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }

  static String _caption(OrderTrackingModel? t) {
    if (t == null) return 'Loading the map…';
    final at = t.riderRecordedAt;
    if (t.rider == null || at == null) return 'Waiting for the rider to share their location…';
    return 'Rider location updated ${Formatters.relative(at)}';
  }
}

class _LiveMap extends StatelessWidget {
  final OrderTrackingModel tracking;

  const _LiveMap({required this.tracking});

  static LatLng _ll(MapPointModel p) => LatLng(p.latitude, p.longitude);

  @override
  Widget build(BuildContext context) {
    final rest = tracking.restaurant, drop = tracking.delivery, rider = tracking.rider;
    final points = [rest, drop, rider].whereType<MapPointModel>().map(_ll).toList();
    if (points.isEmpty) {
      return const Center(child: Icon(Icons.map_outlined, size: 40, color: AppColors.textDisabled));
    }
    return FlutterMap(
      // Re-frame when the rider first appears; later moves only shift the pin.
      key: ValueKey(rider != null),
      options: MapOptions(
        initialCenter: points.first,
        initialZoom: 15,
        initialCameraFit: points.length > 1
            ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(36), maxZoom: 17)
            : null,
      ),
      children: [
        TileLayer(urlTemplate: AppConstants.mapTileUrl, userAgentPackageName: AppConstants.mapUserAgentPackage),
        if (rider != null && drop != null)
          PolylineLayer(
            polylines: [
              Polyline(points: [_ll(rider), _ll(drop)], color: AppColors.primary.withValues(alpha: 0.5), strokeWidth: 3),
            ],
          ),
        MarkerLayer(
          markers: [
            if (rest != null) _pin(_ll(rest), Icons.storefront, AppColors.secondaryDark),
            if (drop != null) _pin(_ll(drop), Icons.home, AppColors.primary),
            if (rider != null) _pin(_ll(rider), Icons.two_wheeler, AppColors.success),
          ],
        ),
        RichAttributionWidget(
          attributions: [
            TextSourceAttribution('OpenStreetMap contributors'),
          ],
        ),
      ],
    );
  }

  static Marker _pin(LatLng point, IconData icon, Color color) => Marker(
    point: point,
    width: 36,
    height: 36,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
      child: Icon(icon, color: color, size: 20),
    ),
  );
}
