class RoutePaths {
  RoutePaths._();

  static const String splash = '/splash';

  /// No longer shown: signed-out users go from the splash straight to [phoneEntry].
  static const String welcome = '/welcome';
  static const String phoneEntry = '/phone-entry';
  static const String otpVerify = '/otp-verify';

  static const String home = '/home';
  static const String orders = '/orders';
  static const String cart = '/cart';

  /// The cart opened from a restaurant's menu: on top of it, so Back returns there.
  static const String viewCart = '/view-cart';
  static const String profile = '/profile';

  static const String restaurants = '/restaurants';
  static String restaurantDetail(String id) => '/restaurants/$id';
  static const String foodDetails = '/food-details';

  static const String checkout = '/checkout';
  static const String addAddress = '/checkout/add-address';

  static String orderDetail(String id) => '/orders/$id';
  static String orderChat(String id) => '/orders/$id/chat';

  static const String editProfile = '/profile/edit';
  static const String addressList = '/profile/addresses';
  static const String favorites = '/favorites';
  static const String offers = '/offers'; // Home → Offers (#121)

  /// Account → Terms & policies, and one policy by its id (`terms`, `privacy`, …). Open
  /// while signed out too: the login screen links to them.
  static const String legal = '/legal';
  static String legalPage(String id) => '/legal/$id';

  /// The Terms & Conditions with the agreement card; pops `true` once accepted.
  static const String termsAcceptance = '/terms-acceptance';
}
