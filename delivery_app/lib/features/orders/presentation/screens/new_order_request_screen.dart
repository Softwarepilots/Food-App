import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/order_model.dart';
import '../providers/available_orders_provider.dart';
import '../providers/location_sharing_provider.dart';
import '../providers/new_order_alert_provider.dart';
import '../providers/new_order_trip.dart';
import '../widgets/cash_limit_dialog.dart';
import '../widgets/new_order_details.dart';
import '../widgets/new_order_map.dart';
import '../widgets/new_order_widgets.dart';

/// New Order Request: one open order (#40), or two from the same restaurant, to accept (#41)
/// with a swipe or deny. Opened by Home's alert or from the board. The server has no
/// "decline": denying only stops this app showing the orders again. Not accepted within
/// [AppConstants.newOrderRingFor] (40 s), the request closes by itself as a deny, and the
/// order stays open for other Pilots.
class NewOrderRequestScreen extends ConsumerStatefulWidget {
  final String orderId;

  /// The orders to offer, first = [orderId]. Null when opened by link: looked up on the board.
  final List<OrderModel>? orders;

  const NewOrderRequestScreen({super.key, required this.orderId, this.orders});

  @override
  ConsumerState<NewOrderRequestScreen> createState() =>
      _NewOrderRequestScreenState();
}

class _NewOrderRequestScreenState extends ConsumerState<NewOrderRequestScreen> {
  late final NewOrderAlertNotifier _alerts;
  bool _isAccepting = false;
  Timer? _countdown;
  int _secondsLeft = AppConstants.newOrderRingFor.inSeconds;

  /// The orders on screen at the last build: what the countdown declines when it runs out.
  List<OrderModel> _shown = const [];

  @override
  void initState() {
    super.initState();
    _alerts = ref.read(newOrderAlertProvider.notifier);
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    // Deferred: providers can't change while the tree is building.
    Future.microtask(() => _alerts.opened(widget.orderId));
  }

  void _tick() {
    if (!mounted || _isAccepting) return; // a swipe in progress finishes first
    if (_secondsLeft > 1) {
      setState(() => _secondsLeft--);
      return;
    }
    _countdown?.cancel();
    if (_shown.isEmpty) return; // "no longer available" is already on screen
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Time is up. The order went to other Pilots.'),
      ),
    );
    _deny(_shown);
  }

  @override
  void dispose() {
    _countdown?.cancel();
    final alerts = _alerts;
    final id = widget.orderId;
    Future.microtask(() => alerts.closed(id));
    super.dispose();
  }

  void _deny(List<OrderModel> orders) {
    final board = ref.read(availableOrdersProvider.notifier);
    for (final order in orders) {
      _alerts.decline(order.id);
      unawaited(
        board.decline(order.id),
      ); // #127: the server stops offering it to this Pilot
    }
    // Opened straight from a link (nothing under it): go Home instead of a pop that can't.
    context.canPop() ? context.pop() : context.go(RoutePaths.home);
  }

  /// Accepts each order in turn. The first failing stops everything (cash limit, someone else
  /// was faster); a later one failing keeps what was already accepted and says which one.
  Future<void> _accept(List<OrderModel> orders) async {
    setState(() => _isAccepting = true);
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(availableOrdersProvider.notifier);
    final accepted = <OrderModel>[];
    for (final order in orders) {
      try {
        accepted.add(await notifier.accept(order.id));
      } catch (e) {
        final failure = Failure.fromException(e);
        if (!mounted) return;
        if (accepted.isNotEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                'Order #${order.orderNumber} could not be added: ${failure.message}',
              ),
            ),
          );
          break;
        }
        if (failure.code == cashLimitErrorCode) {
          // Holding too much COD cash: the order is still open, so stay on the request.
          setState(() => _isAccepting = false);
          await showCashLimitDialog(context, failure);
          return;
        }
        if (failure.code == 'conflict') {
          // Another Pilot took it first: it's gone from the board, so close the request.
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Another Pilot already took this order.'),
            ),
          );
          context.pop();
          return;
        }
        messenger.showSnackBar(SnackBar(content: Text(failure.message)));
        setState(() => _isAccepting = false);
        return;
      }
    }
    if (!mounted) return;
    if (accepted.length == 1) {
      context.pushReplacement(
        RoutePaths.deliveryDetail(accepted.first.id),
        extra: accepted.first,
      );
    } else {
      context.pushReplacement(RoutePaths.deliveries);
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(availableOrdersProvider);
    final orders =
        widget.orders ??
        [...available.orders.where((o) => o.id == widget.orderId)];

    _shown = orders;
    if (orders.isNotEmpty) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: AppColors.cream,
          body: _buildRequest(orders),
        ),
      );
    }

    final Widget body;
    if (available.isLoading) {
      body = const LoadingIndicator();
    } else if (available.failure != null) {
      body = ErrorView(
        failure: available.failure!,
        onRetry: () => ref.read(availableOrdersProvider.notifier).refresh(),
      );
    } else {
      body = const EmptyView(
        title: 'Order no longer available',
        message: 'Another Pilot may have taken it.',
        icon: Icons.two_wheeler_outlined,
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('New Order')),
      body: body,
    );
  }

  Widget _buildRequest(List<OrderModel> orders) {
    final position = ref.watch(pilotPositionProvider).valueOrNull;
    final first = orders.first;
    final trip = NewOrderTrip.of(
      orders,
      pilotLat: position?.latitude,
      pilotLng: position?.longitude,
    );
    final restaurant =
        first.restaurantLatitude != null && first.restaurantLongitude != null
        ? LatLng(first.restaurantLatitude!, first.restaurantLongitude!)
        : null;
    final pilot = position == null
        ? null
        : LatLng(position.latitude, position.longitude);

    final top = MediaQuery.paddingOf(context).top;
    final mapHeight = MediaQuery.sizeOf(context).height * 0.40;
    const tabOverlap = 26.0;

    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: mapHeight + 24,
          child: NewOrderMap(pilot: pilot, restaurant: restaurant),
        ),
        Positioned(
          top: top + 10,
          left: 16,
          child: AcceptCountdown(secondsLeft: _secondsLeft),
        ),
        Positioned(
          top: top + 10,
          right: 16,
          child: DenyPill(onPressed: _isAccepting ? null : () => _deny(orders)),
        ),
        Positioned(
          top: top + 70,
          right: 16,
          child: Image.asset(
            'assets/images/logo.png',
            height: 64,
            semanticLabel: 'Garuda',
          ),
        ),
        Positioned(
          top: mapHeight,
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              border: Border.all(color: AppColors.secondary, width: 2),
            ),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      18,
                      tabOverlap + 18,
                      18,
                      12,
                    ),
                    children: [NewOrderDetails(orders: orders, trip: trip)],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    child: SwipeToAccept(
                      label: orders.length > 1
                          ? 'Accept Orders'
                          : 'Accept Order',
                      busy: _isAccepting,
                      onAccepted: () => _accept(orders),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: mapHeight - tabOverlap,
          left: 0,
          right: 0,
          child: Center(child: NewOrderTab(count: orders.length)),
        ),
      ],
    );
  }
}
