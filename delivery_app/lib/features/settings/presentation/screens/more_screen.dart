import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/pilot_app_bar.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../widgets/logout_confirm.dart';

/// More tab: everything that doesn't fit on the bottom bar, styled like Settings.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final unread = ref.watch(unreadNotificationsCountProvider);

    return Scaffold(
      appBar: const PilotAppBar(title: 'More'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (user != null) ...[
            Text(user.fullName, style: AppTextStyles.titleLarge),
            Text('Rider ID: ${user.pilotCode}', style: AppTextStyles.bodySmall),
            const SizedBox(height: 16),
          ],
          MenuCard(
            children: [
              MenuRow(
                icon: Icons.person_outline_rounded,
                title: 'Profile',
                onTap: () => context.push(RoutePaths.profile),
              ),
              MenuRow(
                icon: Icons.receipt_long_outlined,
                title: 'My Orders',
                onTap: () => context.push(RoutePaths.deliveries),
              ),
              MenuRow(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Wallet',
                subtitle: 'Balance, cash held and weekly payouts',
                onTap: () => context.push(RoutePaths.wallet),
              ),
              MenuRow(
                icon: Icons.event_available_outlined,
                title: 'Gigs',
                subtitle: 'Book delivery shifts',
                onTap: () => context.push(RoutePaths.gigs),
              ),
              MenuRow(
                icon: Icons.notifications_none_rounded,
                title: 'Notifications',
                onTap: () => context.push(RoutePaths.notifications),
                trailing: unread > 0
                    ? Badge(
                        key: const Key('more-unread-badge'),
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
                title: 'Support',
                onTap: () => context.go(RoutePaths.support),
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
    );
  }
}
