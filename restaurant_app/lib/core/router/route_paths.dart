class RoutePaths {
  RoutePaths._();

  static const String splash = '/splash';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String register = '/register';
  static const String setup = '/setup';

  static const String dashboard = '/dashboard';
  static const String orders = '/orders';
  static const String menu = '/menu';
  static const String settings = '/settings';
  static const String businessHours = '/business-hours';

  /// Map picker (extra: the starting `PickedLocation?`); pops the chosen one. Reachable from
  /// Setup too, before the restaurant exists.
  static const String locationPicker = '/location-picker';

  /// Settings → Restaurant location (#72); extra: the `RestaurantModel`.
  static const String restaurantLocation = '/restaurant-location';
}
