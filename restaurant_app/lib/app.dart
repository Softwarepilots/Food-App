import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/push/push_notifications.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

class GarudaPartnerApp extends ConsumerWidget {
  const GarudaPartnerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    ref.watch(pushNotificationsProvider); // FCM push follows sign-in for the app's whole life

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    );
  }
}
