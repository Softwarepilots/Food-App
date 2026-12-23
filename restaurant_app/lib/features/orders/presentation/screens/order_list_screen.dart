import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../providers/order_list_provider.dart';
import '../widgets/order_history_card.dart';

/// Orders tab = Order History: every polled order (#29), filtered by chip, each opening
/// Order Details where the owner accepts / moves it on.
class OrderListScreen extends ConsumerWidget {
  const OrderListScreen({super.key});

  static String _emptyMessage(OrderHistoryFilter filter) {
    switch (filter) {
      case OrderHistoryFilter.all:
        return 'Orders will show up here as customers place them.';
      case OrderHistoryFilter.newOrders:
        return 'No orders waiting to be accepted.';
      case OrderHistoryFilter.preparing:
        return 'Nothing in the kitchen right now.';
      case OrderHistoryFilter.delivered:
        return 'No delivered orders yet.';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(orderListProvider);
    final filter = ref.watch(orderHistoryFilterProvider);
    final waiting = ref.watch(activeOrderCountsProvider).waiting;
    final orders = filter.apply(state.orders);
    final notifier = ref.read(orderListProvider.notifier);

    final Widget body;
    if (state.isLoading && state.orders.isEmpty) {
      body = const LoadingIndicator();
    } else if (state.failure != null && state.orders.isEmpty) {
      body = ErrorView(failure: state.failure!, onRetry: notifier.refresh);
    } else {
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: orders.isEmpty
            // Scrollable even when empty so pull-to-refresh still works.
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: 60),
                  EmptyView(
                    title: 'Nothing here',
                    message: _emptyMessage(filter),
                    icon: Icons.receipt_long_outlined,
                  ),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: orders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final order = orders[index];
                  return OrderHistoryCard(
                    order: order,
                    onTap: () => context.push(
                      RoutePaths.orderDetail(order.id),
                      extra: order,
                    ),
                  );
                },
              ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PartnerAppBar(title: 'Order History'),
      body: Column(
        children: [
          SizedBox(
            height: 60,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                for (final f in OrderHistoryFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _FilterChip(
                      label: f == OrderHistoryFilter.newOrders && waiting > 0
                          ? '${f.label} ($waiting)'
                          : f.label,
                      selected: f == filter,
                      onTap: () => ref
                          .read(orderHistoryFilterProvider.notifier)
                          .select(f),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Maroon when selected, white with a border otherwise (the mock's All / Preparing pills).
class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.labelLarge.copyWith(
            color: selected ? AppColors.surface : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
