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

  // Auth (#5-#8). Customers log in via Firebase Phone Auth (ID token exchanged here);
  // msg91Auth is kept wired but currently unused by any screen (see AuthRemoteDataSource).
  // #1 (otp/request) is still used, but only to verify a *new* number in Edit Profile (#8).
  static const String msg91Auth = '/auth/msg91/';
  static const String firebaseAuth = '/auth/firebase/';
  static const String otpRequest = '/auth/otp/request/';
  static const String tokenRefresh = '/auth/token/refresh/';
  static const String logout = '/auth/logout/';
  static const String me = '/auth/me/';

  /// #123: this phone's FCM token, for push.
  static const String pushDevices = '/notifications/devices/';

  // Addresses (#9-#12)
  static const String addresses = '/auth/addresses/';
  static String address(String id) => '/auth/addresses/$id/';
  static const String geocode = '/auth/addresses/geocode/'; // #122, Google via the API

  // Restaurants, customer side (#13, #14, #17, #18)
  static const String restaurants = '/restaurants/';
  static const String restaurantCategories = '/restaurants/categories/';
  static const String favorites = '/restaurants/favorites/';
  static String favorite(String restaurantId) =>
      '/restaurants/$restaurantId/favorite/';
  static String restaurant(String id) => '/restaurants/$id/';

  // Menu, customer side (#19, #20)
  static String foodReviews(String foodId) => '/menu/foods/$foodId/reviews/';
  static String restaurantMenu(String restaurantId) =>
      '/menu/restaurants/$restaurantId/menu/';

  // Banners, customer side (#58)
  static const String banners = '/banners/';

  // Coupons, customer side (#53, #54). #53 takes `?restaurant_id=` to add that
  // restaurant's own offers to the platform ones.
  static const String coupons = '/coupons/';
  static const String couponValidate = '/coupons/validate/';
  static const String couponOffers = '/coupons/offers/'; // #121, Home → Offers

  // Orders, customer side (#24-#28)
  static const String orders = '/orders/';
  static String order(String id) => '/orders/$id/';

  /// #107 POST - the server's bill for a cart before it's placed (no writes).
  static const String orderQuote = '/orders/quote/';
  static String cancelOrder(String id) => '/orders/$id/cancel/';
  static String orderReview(String id) => '/orders/$id/review/';

  /// #71 GET - restaurant, drop-off and live rider pins for the C14 map.
  static String orderTracking(String id) => '/orders/$id/tracking/';

  /// #75 GET (thread, `?after=` to poll) / #76 POST - chat with the delivery partner.
  static String orderMessages(String id) => '/orders/$id/messages/';

  // Payments, customer side (#67, #68)
  static String paymentCreate(String orderId) => '/payments/$orderId/create/';
  static String paymentConfirm(String orderId) => '/payments/$orderId/confirm/';

  /// Calls that never carry a Bearer token. A 401 from these means bad credentials,
  /// not an expired session, so the interceptor must not try to refresh.
  static const Set<String> public = {
    msg91Auth,
    firebaseAuth,
    otpRequest,
    tokenRefresh,
  };
}
