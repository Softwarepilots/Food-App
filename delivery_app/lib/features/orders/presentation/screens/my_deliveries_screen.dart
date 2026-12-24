import 'package:flutter/material.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/order_model.dart';
import '../providers/my_deliveries_provider.dart';
import '../widgets/delivery_order_card.dart';

/// My Orders (#42): active deliveries and history. Tap a card for its Order Details.
class MyDeliveriesScreen extends ConsumerStatefulWidget {
  const MyDeliveriesScreen({super.key});

  @override
  ConsumerState<MyDeliveriesScreen> createState() => _MyDeliveriesScreenState();
}

class _MyDeliveriesScreenState extends ConsumerState<MyDeliveriesScreen> {
  String? _deliveringOrderId;

  Future<void> _markDelivered(String orderId) async {
    setState(() => _deliveringOrderId = orderId);
    try {
      await ref.read(myDeliveriesProvider.notifier).markDelivered(orderId);
    } catch (e) {
      if (!mounted) return;
      final failure = Failure.fromException(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failure.message)));
    } finally {
      if (mounted) setState(() => _deliveringOrderId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(myDeliveriesProvider);

    final active = state.orders.where((o) => o.status.isActive).toList();
    final history = state.orders.where((o) => !o.status.isActive).toList();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: PilotAppBar(
          title: 'My Orders',
          bottom: TabBar(
            indicatorColor: AppColors.secondary,
            labelColor: AppColors.surface,
            unselectedLabelColor: AppColors.surface.withValues(alpha: 0.7),
            labelStyle: AppTextStyles.labelLarge,
            tabs: const [
              Tab(text: 'Active'),
              Tab(text: 'History'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildList(
              state,
              active,
              emptyMessage: 'No active deliveries right now.',
              showAction: true,
            ),
            _buildList(
              state,
              history,
              emptyMessage: 'No completed deliveries yet.',
              showAction: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(
    MyDeliveriesState state,
    List<OrderModel> orders, {
    required String emptyMessage,
    required bool showAction,
  }) {
    if (state.isLoading && state.orders.isEmpty) {
      return const LoadingIndicator();
    }
    if (state.failure != null && state.orders.isEmpty) {
      return ErrorView(
        failure: state.failure!,
        onRetry: () => ref.read(myDeliveriesProvider.notifier).refresh(),
      );
    }
    if (orders.isEmpty) {
      return EmptyView(
        title: 'Nothing here',
        message: emptyMessage,
        icon: Icons.receipt_long_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: () => ref.read(myDeliveriesProvider.notifier).refresh(),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: orders.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final order = orders[index];
          return DeliveryOrderCard(
            order: order,
            showCustomerInfo: true,
            onTap: () =>
                context.push(RoutePaths.deliveryDetail(order.id), extra: order),
            actionLabel: showAction ? 'Mark delivered' : null,
            onAction: showAction ? () => _markDelivered(order.id) : null,
            isUpdating: _deliveringOrderId == order.id,
            onShowMap: order.status == OrderStatus.outForDelivery
                ? () => context.push(RoutePaths.deliveryMap(order.id))
                : null,
            // History stays readable after delivery; the screen shows it as closed.
            onChat: () => context.push(
              RoutePaths.deliveryChat(order.id),
              extra: order.customerName.isEmpty ? null : order.customerName,
            ),
          );
        },
      ),
    );
  }
}
