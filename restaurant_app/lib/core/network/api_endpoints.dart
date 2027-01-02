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

  /// #123: this phone's FCM token, for push.
  static const String pushDevices = '/notifications/devices/';

  // Restaurant management (#31-#36)
  static const String myRestaurants = '/restaurants/mine/';
  static const String restaurants = '/restaurants/';

  /// #98 GET `?period=today|week|month` - payout (delivered food sales minus Garuda's
  /// commission) and a 7-day trend.
  static String restaurantEarnings(String id) => '/restaurants/$id/earnings/';

  /// #103 GET / #104 PUT /restaurants/{id}/bank-account/ - payout account (number masked).
  static String restaurantBankAccount(String id) =>
      '/restaurants/$id/bank-account/';

  /// #105 GET /restaurants/{id}/payouts/ - payout ledger: one row per delivered order, paged.
  static String restaurantPayouts(String id) => '/restaurants/$id/payouts/';

  /// #111 GET /restaurants/{id}/wallet/ - balance, 30 newest entries, 12 newest statements.
  static String restaurantWallet(String id) => '/restaurants/$id/wallet/';

  /// #112 GET /wallet/statements/{id}/ - one weekly statement and its entries.
  static String walletStatement(String id) => '/wallet/statements/$id/';

  /// #119 GET / PUT /restaurants/{id}/upi/ - optional payout UPI ID.
  static String restaurantUpi(String id) => '/restaurants/$id/upi/';

  /// #33 GET /restaurants/{id}/dashboard/ - today's figures.
  static String restaurantDashboard(String id) => '/restaurants/$id/dashboard/';

  /// #34 PATCH /restaurants/{id}/status/ - accepting-orders switch.
  static String restaurantStatus(String id) => '/restaurants/$id/status/';

  /// #72 PATCH /restaurants/{id}/location/ - address text and map pin (Settings).
  static String restaurantLocation(String id) => '/restaurants/$id/location/';

  /// #35 GET / #36 PUT /restaurants/{id}/business-hours/ - weekly hours.
  static String businessHours(String id) => '/restaurants/$id/business-hours/';

  /// #128 GET / #129 PUT /restaurants/{id}/schedule/ - meal slots + open weekdays (0019).
  static String restaurantSchedule(String id) => '/restaurants/$id/schedule/';

  /// #130 GET /restaurants/{id}/special-days/ - holidays and special timings from today on.
  static String specialDays(String id) => '/restaurants/$id/special-days/';

  /// #131 PUT / #132 DELETE one date ("2027-01-14").
  static String specialDay(String id, String day) =>
      '/restaurants/$id/special-days/$day/';

  /// #133 PATCH /restaurants/{id}/pause/ - Busy Mode and Temporary Closure.
  static String restaurantPause(String id) => '/restaurants/$id/pause/';

  /// #53 GET / #54 POST (multipart) /restaurants/{id}/documents/ - FSSAI, PAN and GSTIN proofs.
  static String restaurantDocuments(String id) => '/restaurants/$id/documents/';

  /// #99 GET / #100 POST /restaurants/{id}/coupons/ - the restaurant's own offers (coupons
  /// valid only on its orders), newest first.
  static String restaurantCoupons(String id) => '/restaurants/$id/coupons/';

  /// #101 PATCH - edit an offer or switch it on/off (`is_active`).
  static String restaurantCoupon(String id, String couponId) =>
      '/restaurants/$id/coupons/$couponId/';

  /// #102 GET `?range=7d|30d|90d` - delivered orders and payout vs the previous window.
  static String restaurantAnalytics(String id) => '/restaurants/$id/analytics/';

  /// #106 PATCH `{ delivery_radius_km: number|null }` - null means no limit.
  static String restaurantDeliveryRadius(String id) =>
      '/restaurants/$id/delivery-radius/';

  // Owner menu (#21-#23)
  /// #21 GET / #22 POST /menu/restaurants/{id}/foods/ - the owner's dishes.
  static String ownerFoods(String restaurantId) =>
      '/menu/restaurants/$restaurantId/foods/';

  /// #126 PATCH - edit a dish (name, price, type, description).
  static String ownerFood(String restaurantId, String foodId) =>
      '/menu/restaurants/$restaurantId/foods/$foodId/';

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
  static const Set<String> public = {
    firebaseAuth,
    login,
    forgotPassword,
    resetPassword,
    tokenRefresh,
  };
}
