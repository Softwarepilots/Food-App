import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/error_view.dart';
import '../../../../core/widgets/loading_indicator.dart';
import '../../../../core/widgets/logo_badge.dart';
import '../../../../core/widgets/menu_card.dart';
import '../../../../core/widgets/partner_app_bar.dart';
import '../../../restaurant/presentation/providers/restaurant_provider.dart';
import '../providers/partner_settings_provider.dart';
import '../widgets/delivery_radius_sheet.dart';
import '../widgets/logout_confirm.dart';
import 'legal_page_screen.dart';

/// Settings: restaurant shortcuts (business hours, delivery radius #106), on-device
/// preferences (alert sound, auto-accept; no API), help, legal pages, about and logout.
/// Bank details live under Wallet & Payouts; Language is left out (English-only for now).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(partnerSettingsProvider);
    final restaurant = ref.watch(myRestaurantProvider).valueOrNull;

    return Scaffold(
      appBar: const PartnerAppBar(title: 'Settings'),
      body: settingsAsync.when(
        loading: () => const LoadingIndicator(),
        error: (e, _) => ErrorView(
          failure: Failure.fromException(e),
          onRetry: () => ref.invalidate(partnerSettingsProvider),
        ),
        data: (settings) {
          final notifier = ref.read(partnerSettingsProvider.notifier);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              MenuCard(
                children: [
                  MenuRow(
                    icon: Icons.storefront_outlined,
                    title: 'Restaurant Information',
                    onTap: () => context.push(RoutePaths.restaurantDetails),
                  ),
                  if (restaurant != null) ...[
                    MenuRow(
                      icon: Icons.schedule_rounded,
                      title: 'Business Hours',
                      onTap: () => context.push(
                        RoutePaths.businessHours,
                        extra: restaurant.id,
                      ),
                    ),
                    MenuRow(
                      icon: Icons.radar_rounded,
                      title: 'Delivery Radius',
                      subtitle: deliveryRadiusLabel(
                        restaurant.deliveryRadiusKm,
                      ),
                      onTap: () => showDeliveryRadiusSheet(
                        context,
                        restaurant.deliveryRadiusKm,
                      ),
                    ),
                  ],
                  MenuRow(
                    icon: Icons.bolt_rounded,
                    title: 'Auto Accept Orders',
                    subtitle:
                        'Uses your usual prep time · only while the app is open',
                    trailing: Switch(
                      key: const Key('settings-auto-accept'),
                      value: settings.autoAcceptOrders,
                      activeTrackColor: AppColors.success,
                      onChanged: notifier.setAutoAcceptOrders,
                    ),
                  ),
                  MenuRow(
                    icon: Icons.notifications_active_outlined,
                    title: 'New Order Alert Sound',
                    subtitle: 'Saved on this phone',
                    trailing: Switch(
                      key: const Key('settings-new-order-sound'),
                      value: settings.newOrderSound,
                      activeTrackColor: AppColors.success,
                      onChanged: notifier.setNewOrderSound,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              MenuCard(
                children: [
                  MenuRow(
                    icon: Icons.help_outline_rounded,
                    title: 'Help Center',
                    onTap: () => context.push(RoutePaths.helpCenter),
                  ),
                  MenuRow(
                    icon: Icons.description_outlined,
                    title: 'Terms & Conditions',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LegalPageScreen.terms(),
                      ),
                    ),
                  ),
                  MenuRow(
                    icon: Icons.privacy_tip_outlined,
                    title: 'Privacy Policy',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LegalPageScreen.privacy(),
                      ),
                    ),
                  ),
                  MenuRow(
                    icon: Icons.info_outline_rounded,
                    title: 'About ${AppConstants.appName}',
                    onTap: () => showAboutDialog(
                      context: context,
                      applicationName: AppConstants.appName,
                      applicationLegalese: AppConstants.appTagline,
                      applicationIcon: const LogoBadge(width: 64, height: 48),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              AppButton(
                label: 'Logout',
                icon: Icons.logout_rounded,
                onPressed: () => confirmLogout(context, ref),
              ),
            ],
          );
        },
      ),
    );
  }
}
