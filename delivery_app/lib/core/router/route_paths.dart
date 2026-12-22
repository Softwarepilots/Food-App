class RoutePaths {
  RoutePaths._();

  static const String splash = '/splash';
  static const String login = '/login';
  static const String forgotPassword = '/forgot-password';
  static const String register = '/register';
  static const String setup = '/setup';

  static const String available = '/available';
  static const String gigs = '/gigs';
  static const String deliveries = '/deliveries';
  static const String profile = '/profile';

  /// D10 map for one delivery, full screen above the tabs.
  static const String deliveryMapPattern = '/deliveries/:id/map';
  static String deliveryMap(String orderId) => '/deliveries/$orderId/map';
  static const String deliveryChatPattern = '/deliveries/:id/chat';
  static String deliveryChat(String orderId) => '/deliveries/$orderId/chat';
}
