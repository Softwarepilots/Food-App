import 'package:flutter/material.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/order_model.dart';
import '../../data/models/tracking_model.dart';
import '../providers/delivery_tracking_provider.dart';
import '../providers/location_sharing_provider.dart';
import '../providers/my_deliveries_provider.dart';
import '../../../profile/presentation/providers/partner_provider.dart';
import '../widgets/delivery_map_panel.dart';
import '../widgets/navigate_sheet.dart';
import '../widgets/tracking_map.dart';

/// D10 / Navigation Map: the delivery on a map, with turn-by-turn handed off to the
/// phone's maps app, and "Mark delivered" (#43) once the Pilot is at the door.
class DeliveryMapScreen extends ConsumerStatefulWidget {
  final String orderId;

  const DeliveryMapScreen({super.key, required this.orderId});

  @override
  ConsumerState<DeliveryMapScreen> createState() => _DeliveryMapScreenState();
}

class _DeliveryMapScreenState extends ConsumerState<DeliveryMapScreen> {
  bool _isDelivering = false;

  /// Navigate: straight to Google Maps for the current leg (the restaurant before pickup,
  /// then the customer), with the Pilot's vehicle as the travel mode.
  Future<void> _navigate(MapPointModel point) async {
    final vehicle = ref.read(myPartnerProfileProvider).valueOrNull?.vehicleType;
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(
        directionsUri(point, vehicle),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't open Google Maps. Check that a maps app or browser is installed.",
          ),
        ),
      );
    }
  }

  Future<void> _markDelivered() async {
    setState(() => _isDelivering = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(myDeliveriesProvider.notifier)
          .markDelivered(widget.orderId);
      messenger.showSnackBar(
        const SnackBar(content: Text('Order delivered. Great job!')),
      );
      if (mounted) context.pop();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(Failure.fromException(e).message)),
      );
      if (mounted) setState(() => _isDelivering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderId = widget.orderId;
    final tracking = ref.watch(deliveryTrackingProvider(orderId));
    final sharing = ref.watch(locationSharingProvider);
    final order = ref
        .watch(myDeliveriesProvider)
        .orders
        .where((o) => o.id == orderId)
        .firstOrNull;
    // Short id when the order isn't loaded yet (e.g. opened before #42 returned).
    final label =
        order?.orderNumber ??
        orderId
            .substring(0, orderId.length < 8 ? orderId.length : 8)
            .toUpperCase();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PilotAppBar(title: 'Delivering Order #$label'),
      body: tracking.when(
        loading: () => const LoadingIndicator(),
        error: (e, _) => ErrorView(
          failure: Failure.fromException(e),
          onRetry: () => ref.invalidate(deliveryTrackingProvider(orderId)),
        ),
        data: (t) {
          final gps = sharing.lastPosition;
          final me = gps != null
              ? MapPointModel(latitude: gps.latitude, longitude: gps.longitude)
              : t.rider;
          // Only the leg the Pilot is on: the customer's pin appears after pickup.
          final leg = currentLeg(order?.status);
          final pickupLeg = leg == NavigateTarget.restaurant;
          final target = legPoint(t, leg);
          final phone = order?.customerPhone ?? '';
          return Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: TrackingMap(
                        restaurant: pickupLeg ? t.restaurant : null,
                        delivery: pickupLeg ? null : t.delivery,
                        rider: me,
                      ),
                    ),
                    // Only while the trip runs: a delivered order has nothing to time.
                    if (order?.status == OrderStatus.outForDelivery)
                      const Positioned(
                        top: 12,
                        left: 0,
                        right: 0,
                        child: Center(child: ElapsedTimePill()),
                      ),
                  ],
                ),
              ),
              DeliveryMapPanel(
                etaMinutes: pickupLeg
                    ? null
                    : order?.minutesUntilEstimatedDelivery(),
                dropAddress: pickupLeg
                    ? [
                        order?.restaurantName ?? '',
                        order?.restaurantAddress ?? '',
                      ].where((s) => s.isNotEmpty).join(', ')
                    : order?.deliveryAddressText ?? '',
                destinationLabel: pickupLeg ? 'Pick up at' : 'Drop at',
                sharing: sharing,
                isThisOrder: sharing.orderId == orderId,
                onAllow: () async {
                  final notifier = ref.read(locationSharingProvider.notifier);
                  if (sharing.failure?.code == 'location_denied')
                    await notifier.openSettings();
                  await notifier.start();
                },
                onCall: phone.isEmpty
                    ? null
                    : () => launchUrl(Uri(scheme: 'tel', path: phone)),
                onNavigate: target == null ? null : () => _navigate(target),
                onChat: () => context.push(
                  RoutePaths.deliveryChat(orderId),
                  extra: (order?.customerName.isEmpty ?? true)
                      ? null
                      : order!.customerName,
                ),
                onMarkDelivered: order?.status == OrderStatus.outForDelivery
                    ? _markDelivered
                    : null,
                isDelivering: _isDelivering,
              ),
            ],
          );
        },
      ),
    );
  }
}
