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
import '../../../../core/widgets/pilot_app_bar.dart';
import '../providers/pilot_settings_provider.dart';
import '../widgets/logout_confirm.dart';
import 'legal_page_screen.dart';

/// Settings: on-device preferences (no API), help, legal pages, about and logout.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(pilotSettingsProvider);

    return Scaffold(
      appBar: const PilotAppBar(title: 'Settings'),
      body: settingsAsync.when(
        loading: () => const LoadingIndicator(),
        error: (e, _) => ErrorView(
          failure: Failure.fromException(e),
          onRetry: () => ref.invalidate(pilotSettingsProvider),
        ),
        data: (settings) {
          final notifier = ref.read(pilotSettingsProvider.notifier);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              MenuCard(
                children: [
                  MenuRow(
                    icon: Icons.timer_outlined,
                    title: 'Go Online Automatically',
                    trailing: Switch(
                      key: const Key('settings-auto-online'),
                      value: settings.autoOnline,
                      activeTrackColor: AppColors.success,
                      onChanged: notifier.setAutoOnline,
                    ),
                  ),
                  MenuRow(
                    icon: Icons.volume_up_outlined,
                    title: 'Notification Sound',
                    trailing: Switch(
                      key: const Key('settings-notification-sound'),
                      value: settings.notificationSound,
                      activeTrackColor: AppColors.success,
                      onChanged: notifier.setNotificationSound,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              MenuCard(
                children: [
                  MenuRow(
                    icon: Icons.help_outline_rounded,
                    title: 'Help & Support',
                    onTap: () => context.go(RoutePaths.support),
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
