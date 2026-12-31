class AppConstants {
  AppConstants._();

  /// The new-order ring (OrderSounds' `newOrder`, shared by the three apps). The customer
  /// app never rings for new orders; these only keep the shared file the same everywhere.
  static const String newOrderSoundFile = 'order_accepted.m4a';
  static const Duration newOrderRingFor = Duration(seconds: 60);

  /// Shortest time the splash stays up, so its eagle intro (fly-in + light sweep) plays in full.
  static const Duration splashMinDuration = Duration(milliseconds: 2500);

  /// How long the splash waits for the server to confirm a saved login before carrying
  /// on with the account saved on the phone (no signal, or the server can't be reached).
  static const Duration startupTimeout = Duration(seconds: 8);

  static const String appName = 'Garuda';

  /// Customers sign in with Indian mobile numbers only: the login field shows this fixed
  /// prefix and takes the 10 digits after it.
  static const String phoneCountryCode = '+91';
  static const String appTagline = 'Good Food. Fast. For You.';
  static const String cityTagline = 'Karaikal First. Always.';
  static const String homeTagline = 'Good Food... Good Mood...';
  static const int defaultPageSize = 20;
  static const double defaultSearchRadiusKm = 10;
  static const Duration searchDebounce = Duration(milliseconds: 400);

  /// Checkout re-asks #107 for the bill this long after the cart, address or coupon
  /// last changed, so tapping + three times costs one request, not three.
  static const Duration billQuoteDebounce = Duration(milliseconds: 400);
  static const Duration orderPollInterval = Duration(seconds: 15);

  /// C14 live map (#71): the rider shares a point every ~5 s, so 10 s keeps the pin fresh
  /// without polling harder than the rider updates.
  static const Duration trackingPollInterval = Duration(seconds: 10);

  /// Chat with the delivery partner (#75): polled while the chat screen is open and the
  /// chat is still open. Short, so a reply shows up within a few seconds.
  static const Duration chatPollInterval = Duration(seconds: 4);

  /// Matches the order_messages.body CHECK on the server.
  static const int chatMessageMaxLength = 500;

  /// OpenStreetMap tiles. Their usage policy needs an identifying user agent and the
  /// "© OpenStreetMap contributors" credit on the map.
  static const String mapTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String mapUserAgentPackage = 'com.foodapp.foodappCustomer';

  /// Add Address map picker opens on Karaikal until the customer's own location is known.
  static const double mapDefaultLatitude = 10.9254;
  static const double mapDefaultLongitude = 79.8380;

  /// OpenStreetMap Nominatim reverse geocoding (map pin → address text). Their policy allows
  /// at most 1 request a second and asks for an identifying client, so the picker waits for
  /// the pin to settle before asking. Fine for development; use a hosted geocoder at scale.
  static const String reverseGeocodeUrl =
      'https://nominatim.openstreetmap.org/reverse';
  static const Duration reverseGeocodeDebounce = Duration(milliseconds: 1200);
  static const String currencySymbol = '₹';
  static const String currencyCode = 'INR';
  static const int otpLength = 6;

  /// Most of one dish per cart line: the server's `order_items.quantity` CHECK is 1-20.
  static const int maxItemQuantity = 20;

  /// Home's restaurant list reloads when the app comes back after this long (Open/Closed moves
  /// with the clock).
  static const Duration listStaleAfter = Duration(minutes: 2);

  // ponytail: the same placeholder support number as the Partner and Pilot apps; replace
  // it with the real Garuda support number before launch (all three apps).
  static const String supportPhoneDisplay = '+91 44 1234 5678';
}
