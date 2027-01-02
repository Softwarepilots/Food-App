import 'package:flutter/material.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/order_model.dart';
import '../../data/models/tracking_model.dart';
import '../providers/delivery_tracking_provider.dart';
import '../providers/my_deliveries_provider.dart';
import '../widgets/order_details_widgets.dart';
import '../widgets/order_support_card.dart';
import '../widgets/pickup_actions.dart';
import '../widgets/navigate_sheet.dart';
import '../widgets/tracking_map.dart';

/// Order Details for one of the Pilot's deliveries (#42). Prefers the copy in
/// [myDeliveriesProvider] over the one passed as `extra`, so marking it delivered on the
/// map screen shows up here on the way back.
class OrderDetailsScreen extends ConsumerWidget {
  final String orderId;
  final OrderModel? order;

  const OrderDetailsScreen({super.key, required this.orderId, this.order});

  /// Straight-line restaurant → customer distance, when #71 has both pins.
  static double? _distanceKm(OrderTrackingModel? t) {
    final from = t?.restaurant, to = t?.delivery;
    if (from == null || to == null) return null;
    return const Distance().as(
          LengthUnit.Meter,
          LatLng(from.latitude, from.longitude),
          LatLng(to.latitude, to.longitude),
        ) /
        1000;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deliveries = ref.watch(myDeliveriesProvider);
    final current =
        deliveries.orders.where((o) => o.id == orderId).firstOrNull ?? order;

    final Widget body;
    if (deliveries.releasedIds.contains(orderId)) {
      body = const EmptyView(
        title: 'Order given to another Pilot',
        message:
            "You didn't move for 10 minutes after accepting, so a nearby Pilot is taking "
            'this order. Keep moving after you accept to keep your orders.',
        icon: Icons.directions_bike_outlined,
      );
    } else if (current != null) {
      body = _Details(order: current);
    } else if (deliveries.isLoading) {
      body = const LoadingIndicator();
    } else if (deliveries.failure != null) {
      body = ErrorView(
        failure: deliveries.failure!,
        onRetry: () => ref.read(myDeliveriesProvider.notifier).refresh(),
      );
    } else {
      body = const EmptyView(
        title: 'Order not found',
        icon: Icons.receipt_long_outlined,
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PilotAppBar(title: 'Order Details'),
      body: body,
    );
  }
}

class _Details extends ConsumerWidget {
  final OrderModel order;

  const _Details({required this.order});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // #71 is for live deliveries; a finished order needs no map.
    final tracking = order.status.isActive
        ? ref.watch(deliveryTrackingProvider(order.id))
        : null;
    final points = tracking?.valueOrNull;

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              if (order.status.isActive)
                ref.invalidate(deliveryTrackingProvider(order.id));
              await ref.read(myDeliveriesProvider.notifier).refresh();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                OrderNumberChip(orderNumber: order.orderNumber),
                const SizedBox(height: 14),
                RestaurantSummaryCard(
                  order: order,
                  distanceKm: OrderDetailsScreen._distanceKm(points),
                ),
                const SizedBox(height: 12),
                CustomerAddressCard(
                  order: order,
                  onCopy: () async {
                    await Clipboard.setData(
                      ClipboardData(text: order.deliveryAddressText),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Address copied.')),
                    );
                  },
                  onCall: order.customerPhone.isEmpty
                      ? null
                      : () => launchUrl(
                          Uri(scheme: 'tel', path: order.customerPhone),
                        ),
                  onChat: () => context.push(
                    RoutePaths.deliveryChat(order.id),
                    extra: order.customerName.isEmpty
                        ? null
                        : order.customerName,
                  ),
                ),
                if (!order.status.isActive) ...[
                  const SizedBox(height: 12),
                  const OrderSupportCard(),
                ],
                if (tracking != null) ...[
                  const SizedBox(height: 12),
                  _MapPreview(
                    tracking: tracking,
                    pickupLeg:
                        currentLeg(order.status) == NavigateTarget.restaurant,
                    onTap: () => context.push(RoutePaths.deliveryMap(order.id)),
                  ),
                ],
                const SizedBox(height: 12),
                OrderMoneyRow(order: order),
                if (order.items.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  OrderItemsCard(items: order.items),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: switch (order.status) {
              OrderStatus.delivered ||
              OrderStatus.cancelled => OrderFinishedBanner(order: order),
              // Accepted, food still at the restaurant: Arrived, then the pickup code.
              OrderStatus.readyForPickup => PickupActions(order: order),
              OrderStatus.outForDelivery => AppButton(
                label: 'Start Delivery',
                icon: Icons.navigation_rounded,
                onPressed: () => context.push(RoutePaths.deliveryMap(order.id)),
              ),
              _ => const SizedBox.shrink(),
            },
          ),
        ),
      ],
    );
  }
}

/// A small, non-interactive map; tapping it opens the full navigation map. A failed #71
/// only hides the pins (the full map screen has its own retry).
class _MapPreview extends StatelessWidget {
  final AsyncValue<OrderTrackingModel> tracking;
  final VoidCallback onTap;

  /// Before pickup only the restaurant is pinned; the customer's pin comes after.
  final bool pickupLeg;

  const _MapPreview({
    required this.tracking,
    required this.onTap,
    required this.pickupLeg,
  });

  @override
  Widget build(BuildContext context) {
    final t = tracking.valueOrNull;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 170,
        child: tracking.isLoading && t == null
            ? const ColoredBox(
                color: AppColors.chipBackground,
                child: LoadingIndicator(),
              )
            : GestureDetector(
                onTap: onTap,
                child: AbsorbPointer(
                  child: TrackingMap(
                    restaurant: pickupLeg ? t?.restaurant : null,
                    delivery: pickupLeg ? null : t?.delivery,
                    rider: t?.rider,
                  ),
                ),
              ),
      ),
    );
  }
}
