class AppConstants {
  AppConstants._();

  /// The new-order ring (Garuda team's tone, Dec 2026): loops up to 3 minutes, or until the
  /// order is accepted, rejected or cancelled. With the app in the background the push plays
  /// `res/raw/garuda_order_ring.m4a`, the same tone three times (3 minutes).
  static const String newOrderSoundFile = 'new_order_ring.m4a';
  static const Duration newOrderRingFor = Duration(minutes: 3);

  /// Shortest time the splash stays up, so its eagle intro (fly-in + light sweep) plays in full.
  static const Duration splashMinDuration = Duration(milliseconds: 2500);

  /// How long the splash waits for the server to confirm a saved login before carrying
  /// on with the account saved on the phone (no signal, or the server can't be reached).
  static const Duration startupTimeout = Duration(seconds: 8);

  static const String appName = 'Garuda Partner';
  static const String appTagline = 'Together We Deliver...';
  static const int defaultPageSize = 20;
  static const Duration orderPollInterval = Duration(seconds: 15);

  /// Prep time for an auto-accepted order when the restaurant doesn't send its own
  /// (`restaurants.avg_prep_time_minutes` defaults to 30 in the DB).
  static const int defaultPrepTimeMinutes = 30;

  /// How often the bell badge re-reads #95 (unread count) while the app is open.
  static const Duration notificationsPollInterval = Duration(seconds: 30);

  /// ponytail: placeholder support line until Garuda has a real partner helpline.
  static const String supportPhone = '+914412345678';
  static const String supportPhoneDisplay = '+91 44 1234 5678';
  static const String currencySymbol = '₹';
  static const String currencyCode = 'INR';

  /// Compliance documents (#54): same limit as the API's DOCUMENT_MAX_BYTES, checked here first
  /// so the owner isn't made to upload a file the server will refuse.
  static const int maxDocumentBytes = 5 * 1024 * 1024;
  static const List<String> documentExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

  /// Uploads over mobile data need longer than the client's default 20 s.
  static const Duration uploadTimeout = Duration(seconds: 90);

  /// Restaurant location picker (#32 Setup, #72 Settings). OpenStreetMap tiles: their policy
  /// needs an identifying user agent and the "© OpenStreetMap contributors" credit on the map.
  static const String mapTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String mapUserAgentPackage = 'com.garuda.garuda_partner';

  /// The map opens on Karaikal until the phone's own location is known.
  static const double mapDefaultLatitude = 10.9254;
  static const double mapDefaultLongitude = 79.8380;

  /// OpenStreetMap Nominatim reverse geocoding (map pin → address text). At most 1 request a
  /// second by their policy, so the picker waits for the pin to settle. Use a hosted geocoder at scale.
  static const String reverseGeocodeUrl = 'https://nominatim.openstreetmap.org/reverse';
  static const Duration reverseGeocodeDebounce = Duration(milliseconds: 1200);
}
