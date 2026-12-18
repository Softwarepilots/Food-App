import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/admin_page_header.dart';
import '../../../../core/widgets/empty_view.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../data/models/dashboard_stats_model.dart';
import '../providers/dashboard_provider.dart';

class DashboardHomeScreen extends ConsumerWidget {
  const DashboardHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(dashboardStatsProvider);

    return Scaffold(
      body: statsAsync.when(
        loading: () => const LoadingIndicator(),
        error: (error, _) => ErrorView(
          failure: Failure.fromException(error),
          onRetry: () => ref.read(dashboardStatsProvider.notifier).refresh(),
        ),
        data: (stats) => RefreshIndicator(
          onRefresh: () => ref.read(dashboardStatsProvider.notifier).refresh(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AdminPageHeader(
                    title: 'Dashboard',
                    actions: [
                      IconButton(
                        tooltip: 'Refresh',
                        icon: const Icon(Icons.refresh),
                        onPressed: () =>
                            ref.read(dashboardStatsProvider.notifier).refresh(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _HeroStatGrid(stats: stats),
                  const SizedBox(height: 32),
                  _SectionHeader('Top Performing Partners'),
                  const SizedBox(height: 12),
                  _TopRestaurantsTable(restaurants: stats.topRestaurants),
                  const SizedBox(height: 32),
                  _SectionHeader('Users'),
                  const SizedBox(height: 12),
                  _StatGrid(cards: [
                    _StatCardData('Total Users', '${stats.users.total}', Icons.people_outline, AppColors.primary),
                    _StatCardData('Customers', '${stats.users.customer}', Icons.person_outline, AppColors.secondary),
                    _StatCardData('Restaurant Owners', '${stats.users.restaurantOwner}', Icons.storefront_outlined, AppColors.secondary),
                    _StatCardData('Delivery Partners', '${stats.users.deliveryPartner}', Icons.two_wheeler_outlined, AppColors.secondary),
                    _StatCardData('Admins', '${stats.users.admin}', Icons.admin_panel_settings_outlined, AppColors.secondary),
                  ]),
                  const SizedBox(height: 32),
                  _SectionHeader('Restaurants'),
                  const SizedBox(height: 12),
                  _StatGrid(cards: [
                    _StatCardData('Total Restaurants', '${stats.restaurants.total}', Icons.storefront, AppColors.primary),
                    _StatCardData('Pending Approvals', '${stats.restaurants.pending}', Icons.hourglass_empty, AppColors.warning),
                    _StatCardData('Approved', '${stats.restaurants.approved}', Icons.check_circle_outline, AppColors.success),
                    _StatCardData('Rejected', '${stats.restaurants.rejected}', Icons.cancel_outlined, AppColors.error),
                  ]),
                  const SizedBox(height: 32),
                  _SectionHeader('Orders'),
                  const SizedBox(height: 12),
                  _StatGrid(cards: [
                    _StatCardData('Active Orders', '${stats.orders.active}', Icons.local_shipping_outlined, AppColors.primary),
                    _StatCardData("Today's Orders", '${stats.orders.todayCount}', Icons.today_outlined, AppColors.secondary),
                    _StatCardData("Today's Revenue", Formatters.currency(stats.orders.todayRevenue), Icons.payments_outlined, AppColors.success),
                    _StatCardData('Total Orders', '${stats.orders.total}', Icons.receipt_long_outlined, AppColors.secondary),
                  ]),
                  const SizedBox(height: 32),
                  _SectionHeader('Delivery'),
                  const SizedBox(height: 12),
                  _StatGrid(cards: [
                    _StatCardData('Online Riders', '${stats.delivery.online}', Icons.wifi_tethering, AppColors.success),
                    _StatCardData('Unverified Riders', '${stats.delivery.unverified}', Icons.pending_outlined, AppColors.warning),
                    _StatCardData('Total Riders', '${stats.delivery.total}', Icons.two_wheeler, AppColors.primary),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(title, style: AppTextStyles.headlineSmall);
  }
}

class _StatCardData {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCardData(this.label, this.value, this.icon, this.color);
}

class _StatGrid extends StatelessWidget {
  final List<_StatCardData> cards;

  const _StatGrid({required this.cards});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [for (final card in cards) _StatCard(data: card)],
    );
  }
}

class _StatCard extends StatelessWidget {
  final _StatCardData data;

  const _StatCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: data.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(data.icon, color: data.color, size: 22),
          ),
          const SizedBox(height: 16),
          Text(data.value, style: AppTextStyles.headlineLarge),
          const SizedBox(height: 4),
          Text(data.label, style: AppTextStyles.bodySmall),
        ],
      ),
    );
  }
}

/// The A1 Dashboard top summary row: delivered revenue + commission, total
/// orders, active restaurants, and online riders + registered customers.
class _HeroStatGrid extends StatelessWidget {
  final DashboardStatsModel stats;

  const _HeroStatGrid({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        _HeroStatCard(
          label: 'Total Delivered Revenue',
          value: Formatters.currency(stats.revenue.totalDelivered),
          subLabel: 'Admin Commission',
          subValue: Formatters.currency(stats.revenue.totalCommission),
          icon: Icons.payments_outlined,
          color: AppColors.primary,
        ),
        _HeroStatCard(
          label: 'Total Orders',
          value: '${stats.orders.total}',
          subLabel: "Today's Orders",
          subValue: '${stats.orders.todayCount}',
          icon: Icons.receipt_long_outlined,
          color: AppColors.secondaryDark,
        ),
        _HeroStatCard(
          label: 'Active Restaurants',
          value: '${stats.restaurants.approved}',
          subLabel: 'Pending Approvals',
          subValue: '${stats.restaurants.pending}',
          icon: Icons.storefront_outlined,
          color: AppColors.success,
        ),
        _HeroStatCard(
          label: 'Delivery Partners Online',
          value: '${stats.delivery.online}',
          subLabel: 'Registered Customers',
          subValue: '${stats.users.customer}',
          icon: Icons.two_wheeler_outlined,
          color: AppColors.warning,
        ),
      ],
    );
  }
}

class _HeroStatCard extends StatelessWidget {
  final String label;
  final String value;
  final String subLabel;
  final String subValue;
  final IconData icon;
  final Color color;

  const _HeroStatCard({
    required this.label,
    required this.value,
    required this.subLabel,
    required this.subValue,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, color.withValues(alpha: 0.82)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: AppTextStyles.bodySmall.copyWith(color: Colors.white.withValues(alpha: 0.85))),
              Icon(icon, color: Colors.white, size: 20),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: AppTextStyles.headlineLarge.copyWith(color: Colors.white)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$subLabel: $subValue',
              style: AppTextStyles.caption.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopRestaurantsTable extends StatelessWidget {
  final List<TopRestaurantModel> restaurants;

  const _TopRestaurantsTable({required this.restaurants});

  @override
  Widget build(BuildContext context) {
    if (restaurants.isEmpty) {
      return const EmptyView(
        title: 'No approved restaurants yet',
        message: 'Top performers appear here once restaurants are approved and delivering orders.',
        icon: Icons.storefront_outlined,
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: const Offset(0, 5)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('#')),
            DataColumn(label: Text('Restaurant')),
            DataColumn(label: Text('Cuisine')),
            DataColumn(label: Text('City')),
            DataColumn(label: Text('Rating')),
            DataColumn(label: Text('Commission %')),
            DataColumn(label: Text('Completed Orders')),
            DataColumn(label: Text('Status')),
          ],
          rows: [
            for (final (index, r) in restaurants.indexed)
              DataRow(
                cells: [
                  DataCell(Text('${index + 1}')),
                  DataCell(
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, style: AppTextStyles.bodyMedium),
                        Text(r.ownerPhone, style: AppTextStyles.caption),
                      ],
                    ),
                  ),
                  DataCell(Text(r.cuisineTags.isEmpty ? '—' : r.cuisineTags.join(', '))),
                  DataCell(Text(r.city)),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, size: 16, color: AppColors.ratingGold),
                        const SizedBox(width: 4),
                        Text(r.averageRating.toStringAsFixed(2)),
                      ],
                    ),
                  ),
                  DataCell(Text('${r.commissionRatePercent.toStringAsFixed(2)}%')),
                  DataCell(Text('${r.completedOrders}')),
                  DataCell(
                    Icon(
                      r.isActive ? Icons.check_circle : Icons.cancel,
                      color: r.isActive ? AppColors.success : AppColors.error,
                      size: 18,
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
