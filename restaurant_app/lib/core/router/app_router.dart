import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/analytics/presentation/screens/analytics_screen.dart';
import '../../features/offers/presentation/screens/create_offer_screen.dart';
import '../../features/offers/presentation/screens/offers_screen.dart';
import '../../features/support/presentation/screens/help_center_screen.dart';
import '../../features/support/presentation/screens/support_screen.dart';
import '../../features/wallet/presentation/screens/statement_detail_screen.dart';
import '../../features/wallet/presentation/screens/wallet_screen.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/otp_verify_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/earnings/presentation/screens/earnings_screen.dart';
import '../../features/menu/presentation/screens/menu_list_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/orders/data/models/order_model.dart';
import '../../features/orders/presentation/screens/order_details_screen.dart';
import '../../features/orders/presentation/screens/order_list_screen.dart';
import '../../features/restaurant/data/models/place_address_model.dart';
import '../../features/restaurant/data/models/restaurant_model.dart';
import '../../features/orders/presentation/providers/order_list_provider.dart';
import '../../features/restaurant/presentation/providers/restaurant_provider.dart';
import '../../features/restaurant/presentation/screens/additional_options_screen.dart';
import '../../features/restaurant/presentation/screens/business_hours_screen.dart';
import '../../features/restaurant/presentation/screens/special_days_screen.dart';
import '../../features/restaurant/presentation/screens/location_picker_screen.dart';
import '../../features/restaurant/presentation/screens/restaurant_profile_screen.dart';
import '../../features/restaurant/presentation/screens/restaurant_location_screen.dart';
import '../../features/restaurant/presentation/screens/restaurant_settings_screen.dart';
import '../../features/restaurant/presentation/screens/restaurant_setup_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';
import '../widgets/loading_indicator.dart';
import 'main_shell.dart';
import 'route_paths.dart';

class GoRouterRefreshNotifier extends ChangeNotifier {
  GoRouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authProvider, (previous, next) {
      if (previous?.status != next.status) notifyListeners();
    });
    ref.listen<AsyncValue<dynamic>>(myRestaurantProvider, (previous, next) {
      if (previous?.isLoading != next.isLoading || previous?.value != next.value) notifyListeners();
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
      final isAuthRoute = currentPath == RoutePaths.login || currentPath == RoutePaths.register ||
          currentPath == RoutePaths.otp ||
          currentPath == RoutePaths.forgotPassword;

      if (authState.status == AuthStatus.unknown) {
        return currentPath == RoutePaths.splash ? null : RoutePaths.splash;
      }
      if (authState.status == AuthStatus.unauthenticated) {
        return isAuthRoute ? null : RoutePaths.login;
      }

      // Authenticated — gate on whether a restaurant has been set up yet.
      // Uses valueOrNull (not value): AsyncValue.value rethrows the error
      // when the provider is in an AsyncError state, which would otherwise
      // crash routing on any transient fetch failure.
      final restaurantAsync = ref.read(myRestaurantProvider);
      // A first load that failed (offline, server error) waits on the splash, which says
      // so and offers Retry, rather than sending the owner to Setup as if they had none.
      if (restaurantAsync.isLoading ||
          (restaurantAsync.hasError && !restaurantAsync.hasValue)) {
        return currentPath == RoutePaths.splash ? null : RoutePaths.splash;
      }
      final hasRestaurant = restaurantAsync.valueOrNull != null;
      if (!hasRestaurant) {
        // Setup opens the map picker on top of itself, so that one route stays reachable.
        final onSetup = currentPath == RoutePaths.setup || currentPath == RoutePaths.locationPicker;
        return onSetup ? null : RoutePaths.setup;
      }
      if (currentPath == RoutePaths.splash || isAuthRoute || currentPath == RoutePaths.setup) {
        return RoutePaths.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(path: RoutePaths.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(path: RoutePaths.login, builder: (context, state) => const LoginScreen()),
      GoRoute(path: RoutePaths.register, builder: (context, state) => const RegisterScreen()),
      GoRoute(path: RoutePaths.otp, builder: (context, state) => const OtpVerifyScreen()),
      GoRoute(
        path: RoutePaths.forgotPassword,
        builder: (context, state) => ForgotPasswordScreen(initialEmail: state.extra as String?),
      ),
      GoRoute(path: RoutePaths.setup, builder: (context, state) => const RestaurantSetupScreen()),
      GoRoute(
        path: RoutePaths.locationPicker,
        builder: (context, state) => LocationPickerScreen(initial: state.extra as PickedLocation?),
      ),
      GoRoute(
        path: RoutePaths.restaurantLocation,
        builder: (context, state) => _WithRestaurant(
          passed: state.extra as RestaurantModel?,
          builder: (restaurant) => RestaurantLocationScreen(restaurant: restaurant),
        ),
      ),
      GoRoute(
        path: RoutePaths.businessHours,
        builder: (context, state) {
          final id = state.extra as String?;
          if (id != null) return BusinessHoursScreen(restaurantId: id);
          return _WithRestaurant(builder: (restaurant) => BusinessHoursScreen(restaurantId: restaurant.id));
        },
      ),
      GoRoute(
        path: RoutePaths.additionalOptions,
        builder: (context, state) {
          final id = state.extra as String?;
          if (id != null) return AdditionalOptionsScreen(restaurantId: id);
          return _WithRestaurant(builder: (restaurant) => AdditionalOptionsScreen(restaurantId: restaurant.id));
        },
      ),
      GoRoute(
        path: RoutePaths.specialDaysPattern,
        builder: (context, state) {
          final holidays = state.pathParameters['kind'] == 'holidays';
          final id = state.extra as String?;
          if (id != null) return SpecialDaysScreen(restaurantId: id, holidays: holidays);
          return _WithRestaurant(
            builder: (restaurant) => SpecialDaysScreen(restaurantId: restaurant.id, holidays: holidays),
          );
        },
      ),
      GoRoute(path: RoutePaths.offers, builder: (context, state) => const OffersScreen()),
      GoRoute(path: RoutePaths.createOffer, builder: (context, state) => const CreateOfferScreen()),
      GoRoute(path: RoutePaths.wallet, builder: (context, state) => const WalletScreen()),
      GoRoute(
        path: RoutePaths.statementDetailPattern,
        builder: (context, state) => StatementDetailScreen(statementId: state.pathParameters['id']!),
      ),
      GoRoute(path: RoutePaths.support, builder: (context, state) => const SupportScreen()),
      GoRoute(path: RoutePaths.helpCenter, builder: (context, state) => const HelpCenterScreen()),
      GoRoute(path: RoutePaths.earnings, builder: (context, state) => const EarningsScreen()),
      GoRoute(path: RoutePaths.notifications, builder: (context, state) => const NotificationsScreen()),
      GoRoute(path: RoutePaths.settings, builder: (context, state) => const SettingsScreen()),
      GoRoute(path: RoutePaths.restaurantDetails, builder: (context, state) => const RestaurantSettingsScreen()),
      GoRoute(
        path: RoutePaths.orderDetailPattern,
        builder: (context, state) => _WithOrder(
          passed: state.extra as OrderModel?,
          orderId: state.pathParameters['id']!,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.dashboard, builder: (context, state) => const DashboardScreen())]),
          // Analytics is a tab (the design's bottom bar), no longer a page pushed from Home.
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.analytics, builder: (context, state) => const AnalyticsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.orders, builder: (context, state) => const OrderListScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.menu, builder: (context, state) => const MenuListScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: RoutePaths.profile, builder: (context, state) => const RestaurantProfileScreen())]),
        ],
      ),
    ],
  );
});

/// Routes opened with the restaurant in `extra`. The router rebuilds its pages when the
/// restaurant changes (e.g. saving a new location), and that rebuild comes without
/// `extra`: then the signed-in owner's restaurant is used, never a crash.
class _WithRestaurant extends ConsumerWidget {
  final RestaurantModel? passed;
  final Widget Function(RestaurantModel restaurant) builder;

  const _WithRestaurant({this.passed, required this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurant = passed ?? ref.watch(myRestaurantProvider).valueOrNull;
    if (restaurant == null) return const Scaffold(body: LoadingIndicator());
    return builder(restaurant);
  }
}

/// Order Details, opened with the order in `extra`; without it (a router rebuild) the
/// order comes from the polled order list by the id in the path.
class _WithOrder extends ConsumerWidget {
  final OrderModel? passed;
  final String orderId;

  const _WithOrder({this.passed, required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = passed ??
        ref.watch(orderListProvider.select((s) => s.orders.where((o) => o.id == orderId).firstOrNull));
    if (order == null) return const Scaffold(body: LoadingIndicator());
    return OrderDetailsScreen(order: order);
  }
}
