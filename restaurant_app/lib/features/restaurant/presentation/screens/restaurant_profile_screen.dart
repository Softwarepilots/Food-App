import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../settings/presentation/widgets/logout_confirm.dart';
import '../providers/restaurant_provider.dart';
import '../widgets/profile_header_card.dart';
import 'restaurant_documents_screen.dart';

/// Profile tab: who the owner is and the way into everything about their restaurant.
/// The payout bank account lives under Wallet & Payouts. Change Password (owners log in by
/// phone OTP) and Language (English only) from the mock are deliberately left out.
class RestaurantProfileScreen extends ConsumerWidget {
  const RestaurantProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurantAsync = ref.watch(myRestaurantProvider);
    final user = ref.watch(authProvider).user;
    final unread = ref.watch(unreadNotificationsCountProvider);
    // Rows that need the restaurant stay disabled until it has loaded.
    final restaurant = restaurantAsync.valueOrNull;

    final Widget header;
    if (restaurant != null) {
      header = ProfileHeaderCard(
        restaurant: restaurant,
        ownerName: user?.fullName ?? '',
        partnerCode: user?.partnerCode ?? '',
      );
    } else if (restaurantAsync.hasError) {
      header = ErrorView(
        failure: Failure.fromException(restaurantAsync.error!),
        onRetry: () => ref.read(myRestaurantProvider.notifier).refresh(),
      );
    } else if (restaurantAsync.isLoading) {
      header = const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: LoadingIndicator(),
      );
    } else {
      // The router keeps owners without a restaurant on Setup; this is only a guard.
      header = const SizedBox.shrink();
    }

    return Scaffold(
      appBar: const PartnerAppBar(title: 'My Profile'),
      body: RefreshIndicator(
        onRefresh: () => ref.read(myRestaurantProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            header,
            const SizedBox(height: 16),
            MenuCard(
              children: [
                MenuRow(
                  icon: Icons.storefront_outlined,
                  title: 'Restaurant Details',
                  subtitle: 'Open / close, status',
                  onTap: () => context.push(RoutePaths.restaurantDetails),
                ),
                MenuRow(
                  icon: Icons.schedule_rounded,
                  title: 'Operating Hours',
                  onTap: restaurant == null
                      ? null
                      : () => context.push(
                          RoutePaths.businessHours,
                          extra: restaurant.id,
                        ),
                ),
                MenuRow(
                  icon: Icons.location_on_outlined,
                  title: 'Restaurant Location',
                  onTap: restaurant == null
                      ? null
                      : () => context.push(
                          RoutePaths.restaurantLocation,
                          extra: restaurant,
                        ),
                ),
                MenuRow(
                  icon: Icons.receipt_long_outlined,
                  title: 'GST / Documents',
                  onTap: restaurant == null
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => RestaurantDocumentsScreen(
                              restaurantId: restaurant.id,
                            ),
                          ),
                        ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            MenuCard(
              children: [
                MenuRow(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Earnings',
                  onTap: () => context.push(RoutePaths.earnings),
                ),
                MenuRow(
                  icon: Icons.account_balance_outlined,
                  title: 'Wallet & Payouts',
                  onTap: () => context.push(RoutePaths.wallet),
                ),
                MenuRow(
                  icon: Icons.notifications_none_rounded,
                  title: 'Notifications',
                  onTap: () => context.push(RoutePaths.notifications),
                  trailing: unread > 0
                      ? Badge(
                          key: const Key('profile-unread-badge'),
                          backgroundColor: AppColors.primary,
                          label: Text(unread > 99 ? '99+' : '$unread'),
                        )
                      : null,
                ),
                MenuRow(
                  icon: Icons.settings_outlined,
                  title: 'Settings',
                  onTap: () => context.push(RoutePaths.settings),
                ),
                MenuRow(
                  icon: Icons.headset_mic_outlined,
                  title: 'Contact Support',
                  onTap: () => context.push(RoutePaths.support),
                ),
              ],
            ),
            const SizedBox(height: 16),
            MenuCard(
              children: [
                MenuRow(
                  icon: Icons.logout_rounded,
                  title: 'Logout',
                  color: AppColors.error,
                  onTap: () => confirmLogout(context, ref),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
