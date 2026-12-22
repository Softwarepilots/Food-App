import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/tracking_model.dart';
import '../providers/delivery_tracking_provider.dart';
import '../providers/location_sharing_provider.dart';
import '../widgets/tracking_map.dart';

/// D10: the delivery on a map, with turn-by-turn handed off to the phone's maps app.
class DeliveryMapScreen extends ConsumerWidget {
  final String orderId;

  const DeliveryMapScreen({super.key, required this.orderId});

  /// Google Maps directions (app or browser) to [p]; OpenStreetMap has no navigation.
  static Future<void> _navigateTo(MapPointModel p) => launchUrl(
    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.latitude},${p.longitude}&travelmode=driving'),
    mode: LaunchMode.externalApplication,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracking = ref.watch(deliveryTrackingProvider(orderId));
    final sharing = ref.watch(locationSharingProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Delivery map')),
      body: tracking.when(
        loading: () => const LoadingIndicator(),
        error: (e, _) => ErrorView(
          failure: Failure.fromException(e),
          onRetry: () => ref.invalidate(deliveryTrackingProvider(orderId)),
        ),
        data: (t) {
          final gps = sharing.lastPosition;
          final me = gps != null ? MapPointModel(latitude: gps.latitude, longitude: gps.longitude) : t.rider;
          final destination = t.delivery;
          return Column(
            children: [
              Expanded(child: TrackingMap(restaurant: t.restaurant, delivery: destination, rider: me)),
              _SharingPanel(
                state: sharing,
                isThisOrder: sharing.orderId == orderId,
                onAllow: () async {
                  final notifier = ref.read(locationSharingProvider.notifier);
                  if (sharing.failure?.code == 'location_denied') await notifier.openSettings();
                  await notifier.start();
                },
                onNavigate: destination == null ? null : () => _navigateTo(destination),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SharingPanel extends StatelessWidget {
  final LocationSharingState state;
  final bool isThisOrder;
  final VoidCallback onAllow;
  final VoidCallback? onNavigate;

  const _SharingPanel({required this.state, required this.isThisOrder, required this.onAllow, this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final String text;
    final Color color;
    if (!isThisOrder) {
      text = 'Location is shared only while this order is out for delivery.';
      color = AppColors.textSecondary;
    } else if (state.failure != null) {
      text = state.failure!.message;
      color = AppColors.error;
    } else if (state.lastSharedAt != null) {
      text = 'Sharing your location with the customer · updated ${Formatters.relative(state.lastSharedAt!)}';
      color = AppColors.success;
    } else {
      text = 'Finding your location…';
      color = AppColors.textSecondary;
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(text, style: AppTextStyles.bodySmall.copyWith(color: color)),
            const SizedBox(height: 12),
            Row(
              children: [
                if (isThisOrder && state.needsPermission) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onAllow,
                      icon: const Icon(Icons.my_location),
                      label: const Text('Allow location'),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onNavigate,
                    icon: const Icon(Icons.navigation_outlined),
                    label: const Text('Navigate'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
