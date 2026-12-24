import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/order_model.dart';
import '../providers/available_orders_provider.dart';
import '../providers/new_order_alert_provider.dart';
import '../widgets/cash_limit_dialog.dart';
import '../widgets/new_order_widgets.dart';

/// New Order Request: one open order (#40) to accept (#41) or decline. Opened by Home's
/// alert or from the board. The server has no "decline": declining only stops this app
/// showing the order again.
class NewOrderRequestScreen extends ConsumerStatefulWidget {
  final String orderId;
  final OrderModel? order;

  const NewOrderRequestScreen({super.key, required this.orderId, this.order});

  @override
  ConsumerState<NewOrderRequestScreen> createState() =>
      _NewOrderRequestScreenState();
}

class _NewOrderRequestScreenState extends ConsumerState<NewOrderRequestScreen> {
  late final NewOrderAlertNotifier _alerts;
  bool _isAccepting = false;

  @override
  void initState() {
    super.initState();
    _alerts = ref.read(newOrderAlertProvider.notifier);
    // Deferred: providers can't change while the tree is building.
    Future.microtask(() => _alerts.opened(widget.orderId));
  }

  @override
  void dispose() {
    final alerts = _alerts;
    final id = widget.orderId;
    Future.microtask(() => alerts.closed(id));
    super.dispose();
  }

  void _decline() {
    _alerts.decline(widget.orderId);
    context.pop();
  }

  Future<void> _accept() async {
    setState(() => _isAccepting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final accepted = await ref
          .read(availableOrdersProvider.notifier)
          .accept(widget.orderId);
      if (!mounted) return;
      context.pushReplacement(
        RoutePaths.deliveryDetail(accepted.id),
        extra: accepted,
      );
    } catch (e) {
      final failure = Failure.fromException(e);
      if (!mounted) return;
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(availableOrdersProvider);
    final order =
        widget.order ??
        available.orders.where((o) => o.id == widget.orderId).firstOrNull;

    final Widget body;
    if (order != null) {
      body = _buildRequest(order);
    } else if (available.isLoading) {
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            NewOrderBanner(onClose: () => context.pop()),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _buildRequest(OrderModel order) {
    final minutes = order.minutesUntilEstimatedDelivery();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              AppNetworkImage(
                url: order.restaurantImageUrl,
                height: 190,
                width: double.infinity,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Column(
                  children: [
                    Text(
                      order.restaurantName,
                      style: AppTextStyles.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    if (order.deliveryAddressText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            color: AppColors.primary,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              order.deliveryAddressText,
                              style: AppTextStyles.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text('Trip pay', style: AppTextStyles.caption),
                    Text(
                      Formatters.currency(order.tripPay),
                      style: AppTextStyles.displayLarge.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${order.items.length} item${order.items.length == 1 ? '' : 's'} · '
                      '${order.paymentMethod == 'cod' ? 'Collect ${Formatters.currency(order.totalAmount)} cash' : 'Paid online'}',
                      style: AppTextStyles.bodySmall,
                    ),
                    if (minutes != null) ...[
                      const SizedBox(height: 14),
                      DeliveryWithinChip(minutes: minutes),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: DeclineAcceptButtons(
              isAccepting: _isAccepting,
              onDecline: _decline,
              onAccept: _accept,
            ),
          ),
        ),
      ],
    );
  }
}
