class RoutePaths {
  RoutePaths._();

  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String otp = '/otp';
  static const String setup = '/setup';

  // Bottom-bar tabs.
  static const String home = '/home';
  static const String earnings = '/earnings';
  static const String support = '/support';
  static const String more = '/more';

  // Full-screen pages pushed above the tabs.
  /// The open-orders board (#40); Home's "Pending Orders" card opens it.
  static const String available = '/available';

  /// New Order Request (accept / decline one open order). The order is passed as `extra`.
  static const String newOrderPattern = '/available/:id';
  static String newOrder(String orderId) => '/available/$orderId';

  /// My Orders (#42).
  static const String deliveries = '/deliveries';

  /// Order Details for one of the Pilot's deliveries; the order is passed as `extra`.
  static const String deliveryDetailPattern = '/deliveries/:id';
  static String deliveryDetail(String orderId) => '/deliveries/$orderId';

  /// Navigation map for one delivery.
  static const String deliveryMapPattern = '/deliveries/:id/map';
  static String deliveryMap(String orderId) => '/deliveries/$orderId/map';
  static const String deliveryChatPattern = '/deliveries/:id/chat';
  static String deliveryChat(String orderId) => '/deliveries/$orderId/chat';

  /// Wallet (#110): what Garuda owes the Pilot or the cash they hold, and weekly statements.
  static const String wallet = '/wallet';

  /// One weekly payout statement (#112).
  static const String statementPattern = '/wallet/statements/:id';
  static String statement(String id) => '/wallet/statements/$id';

  /// Rate Card & Incentives and its Offer Conditions (display-only rate card).
  static const String incentives = '/incentives';
  static const String offerConditions = '/incentives/conditions';

  static const String gigs = '/gigs';
  static const String profile = '/profile';
  static const String notifications = '/notifications';
  static const String settings = '/settings';
}
