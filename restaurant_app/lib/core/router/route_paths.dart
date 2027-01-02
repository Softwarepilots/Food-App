class RoutePaths {
  RoutePaths._();

  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String otp = '/otp';
  static const String forgotPassword = '/forgot-password';
  static const String setup = '/setup';

  static const String dashboard = '/dashboard';
  static const String orders = '/orders';
  static const String menu = '/menu';
  static const String profile = '/profile';

  /// Pushed over the tabs.
  static const String earnings = '/earnings';
  static const String notifications = '/notifications';

  /// App preferences (order alert sound, legal pages, logout).
  static const String settings = '/settings';

  /// The old Settings tab's page (open/close, location, documents); opened from Profile.
  static const String restaurantDetails = '/restaurant-details';

  /// Owner offers (restaurant-scoped coupons): the list ("Discount Coupons") and Create Offer.
  static const String offers = '/offers';
  static const String createOffer = '/offers/create';

  /// Orders and payout trend over 7 days / 30 days / 3 months.
  static const String analytics = '/analytics';

  /// Wallet & Payouts: balance, weekly statements, order earnings, bank account and UPI ID.
  static const String wallet = '/wallet';

  /// One weekly payout statement (#112), by its id.
  static String statementDetail(String id) => '/wallet/statements/$id';
  static const String statementDetailPattern = '/wallet/statements/:id';

  static const String support = '/support';
  static const String helpCenter = '/help';

  /// Order Details; extra: the `OrderModel` (from the list or the New Order popup).
  static String orderDetail(String id) => '/orders/$id';
  static const String orderDetailPattern = '/orders/:id';
  static const String businessHours = '/business-hours';

  /// Business Hours → Additional Options; extra: the restaurant id.
  static const String additionalOptions = '/business-hours/options';

  /// Holiday Schedule (`holidays`) or Special Timings; extra: the restaurant id.
  static const String specialDaysPattern = '/business-hours/options/:kind';
  static String specialDays({required bool holidays}) =>
      '/business-hours/options/${holidays ? 'holidays' : 'timings'}';

  /// Map picker (extra: the starting `PickedLocation?`); pops the chosen one. Reachable from
  /// Setup too, before the restaurant exists.
  static const String locationPicker = '/location-picker';

  /// Settings → Restaurant location (#72); extra: the `RestaurantModel`.
  static const String restaurantLocation = '/restaurant-location';
}
