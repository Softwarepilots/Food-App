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
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../earnings/data/datasources/earnings_remote_datasource.dart';
import '../../../earnings/presentation/providers/earnings_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../orders/data/models/order_model.dart';
import '../../../orders/presentation/providers/new_order_alert_provider.dart';
import '../../../orders/presentation/providers/order_list_provider.dart';
import '../../../orders/presentation/widgets/new_order_request_sheet.dart';
import '../../../restaurant/data/models/restaurant_model.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../../data/models/dashboard_model.dart';
import '../providers/dashboard_provider.dart';
import '../widgets/dashboard_cards.dart';
import '../widgets/dashboard_header.dart';
import '../widgets/dashboard_quick_actions.dart';
import '../widgets/grow_business_banner.dart';

/// Home. Also where New Order Requests pop up from: Home is the first shell tab, so it
/// stays mounted (under the other tabs and any pushed page) while the owner is signed in,
/// and watching the order list here keeps its poll running.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _isToggling = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(orderListProvider, _onOrders, fireImmediately: true);
  }

  /// Only a finished, successful poll counts: the first one just records what was waiting.
  void _onOrders(OrderListState? _, OrderListState next) {
    if (next.isLoading || next.failure != null) return;
    // Deferred: the alert provider can't change while the list is notifying listeners.
    Future.microtask(() => _showNextRequest(next.orders));
  }

  Future<void> _showNextRequest(List<OrderModel> orders) async {
    if (!mounted) return;
    final alerts = ref.read(newOrderAlertProvider.notifier);
    final order = alerts.takeNext(orders);
    if (order == null) return;
    // The order list already plays the alert sound for new orders; add a buzz.
    unawaited(HapticFeedback.heavyImpact());
    if (await _autoAccepted(alerts, order)) {
      // Two orders in one poll: handle the next one now rather than on the next tick.
      await _showNextRequest(ref.read(orderListProvider).orders);
      return;
    }
    if (!mounted) return;
    final accepted = await showNewOrderRequest(context, order);
    alerts.closed(order.id);
    if (!mounted) return;
    if (accepted) {
      final latest = ref
          .read(orderListProvider)
          .orders
          .where((o) => o.id == order.id)
          .firstOrNull;
      unawaited(
        context.push(RoutePaths.orderDetail(order.id), extra: latest ?? order),
      );
      return;
    }
    // Two orders in one poll: show the next one now rather than on the next tick.
    await _showNextRequest(ref.read(orderListProvider).orders);
  }

  /// Settings → Auto Accept Orders. True when [order] was dealt with here (accepted, or the
  /// accept failed and it was left under Orders → New) so no request should pop.
  Future<bool> _autoAccepted(
    NewOrderAlertNotifier alerts,
    OrderModel order,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (!await alerts.autoAcceptIfEnabled(order)) return false;
      messenger.showSnackBar(
        SnackBar(content: Text('Order #${order.orderNumber} auto-accepted')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            "Couldn't auto-accept order #${order.orderNumber}: ${Failure.fromException(e).message}",
          ),
        ),
      );
    }
    alerts.closed(order.id);
    return true;
  }

  /// #34. The switch keeps its old position on failure, so the SnackBar is the only signal.
  /// On success myRestaurantProvider changes, which makes dashboardProvider refetch #33.
  Future<void> _setAcceptingOrders(bool value) async {
    setState(() => _isToggling = true);
    try {
      await ref.read(myRestaurantProvider.notifier).setAcceptingOrders(value);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(Failure.fromException(e).message)));
    } finally {
      if (mounted) setState(() => _isToggling = false);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(earningsProvider);
    unawaited(ref.read(unreadNotificationsCountProvider.notifier).refresh());
    unawaited(ref.read(orderListProvider.notifier).refresh());
    // Also refresh myRestaurantProvider: approval_status/display_status come from
    // there, and it only fetches once at login otherwise, so an owner already signed
    // in when admin approves their restaurant would never see the change update.
    await ref.read(myRestaurantProvider.notifier).refresh();
    await ref.read(dashboardProvider.notifier).refresh();
  }

  void _openOrders(OrderHistoryFilter filter) {
    ref.read(orderHistoryFilterProvider.notifier).select(filter);
    context.go(RoutePaths.orders);
  }

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(dashboardProvider);
    final restaurant = ref.watch(myRestaurantProvider).valueOrNull;
    final unread = ref.watch(unreadNotificationsCountProvider);

    final Widget body;
    final dashboard = dashboardAsync.valueOrNull;
    if (dashboard != null && restaurant != null) {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: _buildDashboard(dashboard, restaurant),
      );
    } else if (dashboardAsync.isLoading) {
      body = const LoadingIndicator();
    } else if (dashboardAsync.hasError) {
      body = ErrorView(
        failure: Failure.fromException(dashboardAsync.error!),
        onRetry: () => ref.read(dashboardProvider.notifier).refresh(),
      );
    } else {
      body = const EmptyView(
        title: 'No restaurant yet',
        icon: Icons.storefront_outlined,
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            DashboardHeader(
              unreadCount: unread,
              onMenu: () => context.push(RoutePaths.settings),
              onNotifications: () => context.push(RoutePaths.notifications),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboard(DashboardModel dashboard, RestaurantModel restaurant) {
    final counts = ref.watch(activeOrderCountsProvider);
    final earnings = ref.watch(earningsProvider(EarningsPeriod.today));
    final earningsText = earnings.when(
      data: (e) => Formatters.currency(e.total),
      loading: () => '…',
      error: (_, _) => '—',
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        RestaurantStatusCard(
          restaurant: restaurant,
          isUpdating: _isToggling,
          onChanged: _setAcceptingOrders,
          onTap: () => context.push(RoutePaths.restaurantDetails),
        ),
        const SizedBox(height: 14),
        TodayOrdersCard(
          count: dashboard.todayOrdersCount,
          waiting: counts.waiting,
          onTap: () => _openOrders(
            counts.waiting > 0
                ? OrderHistoryFilter.newOrders
                : OrderHistoryFilter.all,
          ),
        ),
        const SizedBox(height: 14),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          // Fixed height rather than an aspect ratio, so narrow phones don't squash the tiles.
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 116,
          ),
          children: [
            DashboardStatTile(
              icon: Icons.soup_kitchen_rounded,
              color: AppColors.primary,
              label: 'Preparing',
              value: '${counts.preparing}',
              onTap: () => _openOrders(OrderHistoryFilter.preparing),
            ),
            DashboardStatTile(
              icon: Icons.delivery_dining_rounded,
              color: AppColors.warning,
              label: 'Out for Delivery',
              value: '${counts.outForDelivery}',
              onTap: () => _openOrders(OrderHistoryFilter.all),
            ),
            DashboardStatTile(
              icon: Icons.check_circle_rounded,
              color: AppColors.success,
              label: 'Delivered',
              value: '${dashboard.completedOrdersCount}',
              onTap: () => _openOrders(OrderHistoryFilter.delivered),
            ),
            DashboardStatTile(
              icon: Icons.insert_chart_rounded,
              color: AppColors.secondaryDark,
              label: 'Total Earnings',
              value: earningsText,
              onTap: () => context.push(RoutePaths.earnings),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const DashboardQuickActions(),
        const SizedBox(height: 14),
        GrowBusinessBanner(onTap: () => context.go(RoutePaths.menu)),
        const SizedBox(height: 14),
        _PerformanceCard(dashboard: dashboard),
      ],
    );
  }
}

/// The rest of #33 (not in the mock, but real numbers the owner had before the redesign).
class _PerformanceCard extends StatelessWidget {
  final DashboardModel dashboard;

  const _PerformanceCard({required this.dashboard});

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (dashboard.todaySales != null)
        ("Today's sales", Formatters.currency(dashboard.todaySales!)),
      if (dashboard.averageOrderValue != null)
        (
          'Average order value',
          Formatters.currency(dashboard.averageOrderValue!),
        ),
      (
        'Cancellation',
        '${dashboard.cancellationRatePercent.toStringAsFixed(1)}%',
      ),
      ('Rating', dashboard.rating.toStringAsFixed(1)),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: dashboardCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Today's performance", style: AppTextStyles.titleMedium),
          const SizedBox(height: 8),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    label,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(value, style: AppTextStyles.titleMedium),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
