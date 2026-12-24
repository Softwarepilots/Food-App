class RoutePaths {
  RoutePaths._();

  static const String splash = '/splash';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';

  static const String dashboard = '/dashboard';
  static const String restaurants = '/restaurants';
  static const String users = '/users';
  static const String deliveryPartners = '/delivery-partners';
  static const String orders = '/orders';
  static const String coupons = '/coupons';
  static const String banners = '/banners';
  static const String gigs = '/gigs';
  static const String foodMenus = '/food-menus';
  static const String homeCategories = '/home-categories';
  static const String billing = '/billing';
  static const String payouts = '/payouts';
  static String foodMenu(String restaurantId) => '$foodMenus?restaurant=$restaurantId';
}
