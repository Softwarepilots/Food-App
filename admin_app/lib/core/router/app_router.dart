import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/billing/presentation/screens/billing_settings_screen.dart';
import '../../features/banners/presentation/screens/banners_screen.dart';
import '../../features/food_menus/presentation/screens/food_menus_screen.dart';
import '../../features/home_categories/presentation/screens/home_categories_screen.dart';
import '../../features/coupons/presentation/screens/coupons_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_home_screen.dart';
import '../../features/delivery_partners/presentation/screens/delivery_partners_screen.dart';
import '../../features/gigs/presentation/screens/gigs_screen.dart';
import '../../features/orders/presentation/screens/orders_screen.dart';
import '../../features/payouts/presentation/screens/payouts_screen.dart';
import '../../features/restaurants/presentation/screens/restaurants_screen.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';
import '../../features/users/presentation/screens/users_screen.dart';
import 'main_shell.dart';
import 'route_paths.dart';

class GoRouterRefreshNotifier extends ChangeNotifier {
  GoRouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (previous?.status != next.status) notifyListeners();
    });
  }
}

final goRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = GoRouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: RoutePaths.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final currentPath = state.matchedLocation;
      final isAuthRoute = currentPath == RoutePaths.login || currentPath == RoutePaths.forgotPassword;

      if (authState.status == AuthStatus.unknown) {
        return currentPath == RoutePaths.splash ? null : RoutePaths.splash;
      }
      if (authState.status == AuthStatus.unauthenticated) {
        return isAuthRoute ? null : RoutePaths.login;
      }

      // Authenticated means admin: login refuses other roles on the server (#4 role: admin)
      // and the Splash's /auth/me/ check logs out any non-admin stored session.
      if (currentPath == RoutePaths.splash || isAuthRoute) {
        return RoutePaths.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(path: RoutePaths.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(path: RoutePaths.login, builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: RoutePaths.forgotPassword,
        builder: (context, state) => ForgotPasswordScreen(initialEmail: state.extra as String?),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.dashboard, builder: (context, state) => const DashboardHomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.restaurants, builder: (context, state) => const RestaurantsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.users, builder: (context, state) => const UsersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.deliveryPartners, builder: (context, state) => const DeliveryPartnersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.orders, builder: (context, state) => const OrdersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.coupons, builder: (context, state) => const CouponsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.banners, builder: (context, state) => const BannersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.gigs, builder: (context, state) => const GigsScreen())]),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RoutePaths.foodMenus,
                builder: (context, state) => FoodMenusScreen(
                  key: ValueKey(state.uri.queryParameters['restaurant']),
                  restaurantId: state.uri.queryParameters['restaurant'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.homeCategories, builder: (context, state) => const HomeCategoriesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.billing, builder: (context, state) => const BillingSettingsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.payouts, builder: (context, state) => const PayoutsScreen())]),
        ],
      ),
    ],
  );
});
