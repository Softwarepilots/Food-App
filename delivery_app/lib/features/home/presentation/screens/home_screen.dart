import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/providers/order_sounds.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../earnings/presentation/widgets/incentive_home_widgets.dart';
import '../../../earnings/presentation/widgets/incentive_widgets.dart';
import '../../../earnings/data/datasources/earnings_remote_datasource.dart';
import '../../../earnings/presentation/providers/earnings_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../orders/data/models/order_model.dart';
import '../../../orders/presentation/providers/available_orders_provider.dart';
import '../../../orders/presentation/providers/my_deliveries_provider.dart';
import '../../../orders/presentation/providers/new_order_alert_provider.dart';
import '../../../profile/data/models/partner_profile_model.dart';
import '../../../profile/presentation/providers/partner_provider.dart';
import '../../../settings/presentation/providers/pilot_settings_provider.dart';
import '../providers/auto_online_provider.dart';
import '../widgets/home_dashboard_widgets.dart';
import '../widgets/home_header.dart';
import '../widgets/home_status_cards.dart';

/// Dashboard / Home. Also the place New Order Requests pop up from: Home is the first shell
/// tab, so it stays mounted (under any pushed page) for as long as the Pilot is signed in.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _isToggling = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final failure = await ref.read(autoOnlineProvider.notifier).run();
      if (failure != null) _showError(failure);
    });
  }

  void _showError(Failure failure) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failure.message)));
  }

  Future<void> _setOnline(bool online) async {
    setState(() => _isToggling = true);
    final notifier = ref.read(myPartnerProfileProvider.notifier);
    try {
      online ? await notifier.goOnline() : await notifier.goOffline();
    } catch (e) {
      // e.g. not verified yet: the server says why.
      _showError(Failure.fromException(e));
    } finally {
      if (mounted) setState(() => _isToggling = false);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(earningsProvider);
    unawaited(ref.read(unreadNotificationsCountProvider.notifier).refresh());
    await Future.wait([
      ref.read(myPartnerProfileProvider.notifier).refresh(),
      ref.read(availableOrdersProvider.notifier).refresh(),
      ref.read(myDeliveriesProvider.notifier).refresh(),
    ]);
  }

  /// Pushes the next unseen open order as a New Order Request, one request at a time. Other
  /// new orders from the same restaurant come along (up to the Pilot's room, 2 when free) as
  /// "New Orders (2 Orders)".
  void _onAvailableOrders(AvailableOrdersState? _, AvailableOrdersState next) {
    if (!next.isOnline || next.orders.isEmpty) return;
    final room = roomForOrders(ref.read(myDeliveriesProvider).orders);
    if (room == 0) return;
    final group = ref
        .read(newOrderAlertProvider.notifier)
        .takeNextGroup(next.orders, room: room);
    if (group.isEmpty) return;
    final order = group.first;
    if (ref.read(pilotSettingsProvider).valueOrNull?.notificationSound ??
        true) {
      // A real sound: Android plays nothing for SystemSoundType.alert.
      unawaited(ref.read(orderSoundsProvider).play(order.id, OrderSound.newOrder));
    }
    final sounds = ref.read(orderSoundsProvider);
    // Answered, denied or timed out (40 s): the new-job ring stops.
    context
        .push(RoutePaths.newOrder(order.id), extra: group)
        .whenComplete(() => sounds.stop(order.id));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(availableOrdersProvider, _onAvailableOrders);
    final unread = ref.watch(unreadNotificationsCountProvider);
    final profileAsync = ref.watch(myPartnerProfileProvider);
    final profile = profileAsync.valueOrNull;

    final Widget body;
    if (profile != null) {
      body = RefreshIndicator(
        onRefresh: _refresh,
        child: _buildDashboard(profile),
      );
    } else if (profileAsync.isLoading) {
      body = const LoadingIndicator();
    } else if (profileAsync.hasError) {
      body = ErrorView(
        failure: Failure.fromException(profileAsync.error!),
        onRetry: () => ref.read(myPartnerProfileProvider.notifier).refresh(),
      );
    } else {
      body = const EmptyView(
        title: 'No Pilot profile yet',
        icon: Icons.person_off_outlined,
      );
    }

    final user = ref.watch(authProvider).user;
    final name = user?.fullName.isNotEmpty == true
        ? user!.fullName
        : (profile?.fullName ?? '');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            HomeHeader(
              name: name,
              status: profile?.status ?? PartnerStatus.offline,
              isUpdating: _isToggling || profile == null,
              onStatusChanged: _setOnline,
              unreadCount: unread,
              onNotifications: () => context.push(RoutePaths.notifications),
              onSupport: () => context.go(RoutePaths.support),
              onProfile: () => context.push(RoutePaths.profile),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboard(PartnerProfileModel profile) {
    final available = ref.watch(availableOrdersProvider);
    final active = ref
        .watch(myDeliveriesProvider)
        .orders
        // Riding to the restaurant (ready_for_pickup, mine) counts as active too.
        .where((o) => o.awaitingPickup || o.status == OrderStatus.outForDelivery)
        .firstOrNull;
    final today = ref.watch(earningsProvider(EarningsPeriod.today));
    final earnedToday = today.valueOrNull?.total;
    final completedToday = today.valueOrNull?.deliveries;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        if (!profile.isVerified) ...[
          const NotVerifiedNotice(),
          const SizedBox(height: 12),
        ],
        if (active != null) ...[
          ActiveDeliveryCard(
            order: active,
            onTap: () => context.push(
              RoutePaths.deliveryDetail(active.id),
              extra: active,
            ),
          ),
          const SizedBox(height: 12),
        ],
        DailyGuaranteeCard(onTap: () => context.push(RoutePaths.incentives)),
        const SizedBox(height: 12),
        TodayEarningsCard(
          earned: earnedToday,
          failure: today.hasError && !today.hasValue
              ? Failure.fromException(today.error!)
              : null,
          onViewDetails: () => context.go(RoutePaths.earnings),
        ),
        const SizedBox(height: 12),
        PendingOrdersCard(
          count: available.isOnline ? available.orders.length : null,
          onTap: () => context.push(RoutePaths.available),
        ),
        const SizedBox(height: 12),
        IncentiveSection(
          title: 'Daily Incentive Highlights',
          icon: Icons.star_rounded,
          onTap: () => context.push(RoutePaths.incentives),
          child: const IncentiveHighlight(),
        ),
        const SizedBox(height: 12),
        HomeRateCardSection(
          earnedToday: earnedToday,
          completedToday: completedToday,
          onOpenRateCard: () => context.push(RoutePaths.incentives),
          onOpenConditions: () => context.push(RoutePaths.offerConditions),
        ),
        const SizedBox(height: 12),
        IncentiveSection(
          title: 'Important Conditions',
          icon: Icons.info_rounded,
          onTap: () => context.push(RoutePaths.offerConditions),
          child: const ImportantConditionsList(),
        ),
      ],
    );
  }
}
