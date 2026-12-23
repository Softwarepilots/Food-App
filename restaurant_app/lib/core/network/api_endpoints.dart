import 'package:flutter/foundation.dart';

/// Every backend path in one place. Paths match docs/api-db/README.md section 2 exactly
/// (trailing slash included); the /api/v1 prefix lives in [baseUrl].
class ApiEndpoints {
  ApiEndpoints._();

  /// Override per build: flutter run --dart-define=API_URL=https://api.garuda.in/api/v1.
  static const String _fromEnv = String.fromEnvironment('API_URL');

  /// The deployed backend (Hostinger VPS): the default for every build.
  static const String liveUrl = 'https://api.191.215.53.171.sslip.io/api/v1';

  /// Local backend instead: `flutter run --dart-define=USE_LOCAL=true`
  /// (web -> localhost, Android emulator -> 10.0.2.2, the host machine).
  static const bool _useLocal = bool.fromEnvironment('USE_LOCAL');

  static String get baseUrl {
    if (_fromEnv.isNotEmpty) return _fromEnv;
    if (!_useLocal) return liveUrl;
    return kIsWeb
        ? 'http://localhost:8000/api/v1'
        : 'http://10.0.2.2:8000/api/v1';
  }

  // Auth. Partners sign in with phone + Firebase OTP (#66), then #5-#8 with the issued tokens.
  static const String firebaseAuth = '/auth/firebase/';

  /// #4 - email + password, kept for owners who have one.
  static const String login = '/auth/login/';

  /// #77 / #78 - Forgot password: email a 6-digit code, then reset with it (no token).
  static const String forgotPassword = '/auth/password/forgot/';
  static const String resetPassword = '/auth/password/reset/';
  static const String tokenRefresh = '/auth/token/refresh/';
  static const String logout = '/auth/logout/';
  static const String me = '/auth/me/';

  // Restaurant management (#31-#36)
  static const String myRestaurants = '/restaurants/mine/';
  static const String restaurants = '/restaurants/';

  /// #98 GET `?period=today|week|month` - payout (delivered food sales minus Garuda's
  /// commission) and a 7-day trend.
  static String restaurantEarnings(String id) => '/restaurants/$id/earnings/';

  /// #33 GET /restaurants/{id}/dashboard/ - today's figures.
  static String restaurantDashboard(String id) => '/restaurants/$id/dashboard/';

  /// #34 PATCH /restaurants/{id}/status/ - accepting-orders switch.
  static String restaurantStatus(String id) => '/restaurants/$id/status/';

  /// #72 PATCH /restaurants/{id}/location/ - address text and map pin (Settings).
  static String restaurantLocation(String id) => '/restaurants/$id/location/';

  /// #35 GET / #36 PUT /restaurants/{id}/business-hours/ - weekly hours.
  static String businessHours(String id) => '/restaurants/$id/business-hours/';

  /// #53 GET / #54 POST (multipart) /restaurants/{id}/documents/ - FSSAI, PAN and GSTIN proofs.
  static String restaurantDocuments(String id) => '/restaurants/$id/documents/';

  // Owner menu (#21-#23)
  /// #21 GET / #22 POST /menu/restaurants/{id}/foods/ - the owner's dishes.
  static String ownerFoods(String restaurantId) =>
      '/menu/restaurants/$restaurantId/foods/';

  /// #23 PATCH - dish on/off switch.
  static String foodAvailability(String restaurantId, String foodId) =>
      '/menu/restaurants/$restaurantId/foods/$foodId/availability/';

  /// #85 POST (multipart `file`) - set or replace a dish photo.
  static String foodImage(String restaurantId, String foodId) =>
      '/menu/restaurants/$restaurantId/foods/$foodId/image/';

  // Orders, restaurant side (#29, #30)
  /// #29 GET - the caller's restaurant's orders, newest first.
  static const String restaurantOrders = '/orders/restaurant-orders/';

  /// #30 PATCH - accept / start preparing / mark ready / reject.
  static String orderStatus(String orderId) => '/orders/$orderId/status/';

  // Notifications (#94-#97)
  static const String notifications = '/notifications/';
  static const String notificationsUnreadCount = '/notifications/unread-count/';
  static String readNotification(String id) => '/notifications/$id/read/';
  static const String readAllNotifications = '/notifications/read-all/';

  /// Calls that never carry a Bearer token. A 401 from these means bad credentials,
  /// not an expired session, so the interceptor must not try to refresh.
  static const Set<String> public = {firebaseAuth, login, forgotPassword, resetPassword, tokenRefresh};
}
