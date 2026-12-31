class AppConstants {
  AppConstants._();

  /// A new job (Garuda team's ringtone, Dec 2026): the Pilot has this long to accept before
  /// the New Order Request closes by itself (the order goes back to other Pilots). The tone
  /// rings for the same time; in the background the push plays `res/raw/garuda_job_ring.m4a`.
  static const String newOrderSoundFile = 'new_job_ring.m4a';
  static const Duration newOrderRingFor = Duration(seconds: 40);

  /// Shortest time the splash stays up, so its eagle intro (fly-in + light sweep) plays in full.
  static const Duration splashMinDuration = Duration(milliseconds: 2500);

  /// How long the splash waits for the server to confirm a saved login before carrying
  /// on with the account saved on the phone (no signal, or the server can't be reached).
  static const Duration startupTimeout = Duration(seconds: 8);

  static const String appName = 'Garuda Pilot';
  static const String appTagline = 'Together We Deliver...';
  static const int defaultPageSize = 20;
  static const Duration availableOrdersPollInterval = Duration(seconds: 15);

  /// The job board sends the Pilot's GPS (nearby orders only, 0017); a fix is reused this long
  /// so a poll every 15 s doesn't wake the GPS each time.
  static const Duration jobBoardFixMaxAge = Duration(minutes: 1);
  static const Duration jobBoardFixTimeout = Duration(seconds: 8);

  /// Orders a Pilot may carry at once, all from one restaurant (the server's
  /// RIDER_MAX_ORDERS; the server enforces it, this only decides what the app offers).
  static const int pilotMaxOrders = 2;

  /// Average town riding speed for New Order's "N mins away" (straight-line distance).
  static const double pilotRideSpeedKmh = 20;

  /// Home's bell badge (#95) refreshes this often while the app is open.
  static const Duration notificationsPollInterval = Duration(seconds: 30);

  // ponytail: placeholder support contact from the design mock; replace with the real
  // Garuda support number before launch.
  static const String supportPhone = '+914412345678';
  static const String supportPhoneDisplay = '+91 44 1234 5678';

  /// Live tracking (#70/#71). The server allows ~1 point every 2 s; 5 s keeps the
  /// customer's pin moving without draining the battery or mobile data.
  static const Duration locationShareInterval = Duration(seconds: 5);
  static const Duration trackingPollInterval = Duration(seconds: 10);

  /// Chat with the customer (#75): polled while the chat screen is open and the chat is
  /// still open. Short, so a reply shows up within a few seconds.
  static const Duration chatPollInterval = Duration(seconds: 4);

  /// Matches the order_messages.body CHECK on the server.
  static const int chatMessageMaxLength = 500;

  /// OpenStreetMap tiles. Their usage policy needs an identifying user agent and the
  /// "© OpenStreetMap contributors" credit on the map.
  static const String mapTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String mapUserAgentPackage = 'com.garuda.garudaDelivery';

  /// Setup documents (#59). The server enforces the same limit and checks the real file type.
  static const int maxDocumentBytes = 5 * 1024 * 1024;

  /// A 5 MB file on slow mobile data needs longer than the normal request timeout.
  static const Duration uploadTimeout = Duration(seconds: 90);

  static const String currencySymbol = '₹';
  static const String currencyCode = 'INR';
}
