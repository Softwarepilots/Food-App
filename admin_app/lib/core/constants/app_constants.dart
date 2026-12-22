class AppConstants {
  AppConstants._();

  /// Shortest time the splash stays up, so its eagle intro (fly-in + light sweep) plays in full.
  static const Duration splashMinDuration = Duration(milliseconds: 2500);

  static const String appName = 'Garuda Admin';
  static const String appTagline = 'Manage restaurants, orders, and people across Garuda.';
  static const int defaultPageSize = 20;

  /// Document links expire after 5 minutes (backend SIGNED_URL_SECONDS); an open
  /// Documents dialog fetches new ones a little before that.
  static const Duration documentLinkRefresh = Duration(minutes: 4);
  static const String currencySymbol = '₹';
  static const String currencyCode = 'INR';
}
