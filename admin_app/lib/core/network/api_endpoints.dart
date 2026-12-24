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

  // Auth (#4, #5, #6, #7). Admins are never self-registered, so there is no register path.
  static const String login = '/auth/login/';

  /// #77 / #78 - Forgot password: email a 6-digit code, then reset with it (no token).
  static const String forgotPassword = '/auth/password/forgot/';
  static const String resetPassword = '/auth/password/reset/';
  static const String tokenRefresh = '/auth/token/refresh/';
  static const String logout = '/auth/logout/';
  static const String me = '/auth/me/';

  // Admin users (#48, #49)
  static const String adminUsers = '/auth/admin/users/';
  static String adminUserStatus(String id) => '/auth/admin/users/$id/status/';

  // Restaurant approvals (#45-#47)
  static const String adminRestaurants = '/restaurants/admin/all/';
  static String approveRestaurant(String id) => '/restaurants/$id/approve/';
  static String rejectRestaurant(String id) => '/restaurants/$id/reject/';

  /// #55 GET - the restaurant's uploaded FSSAI / PAN / GSTIN files.
  static String restaurantDocuments(String id) =>
      '/restaurants/admin/$id/documents/';

  /// #56 / #57 POST - decide on one document.
  static String approveDocument(String id, String documentId) =>
      '/restaurants/admin/$id/documents/$documentId/approve/';
  static String rejectDocument(String id, String documentId) =>
      '/restaurants/admin/$id/documents/$documentId/reject/';

  // Riders (#50, #51)
  static const String adminPartners = '/delivery/admin/partners/';

  /// #61 GET - the rider's Setup files, licence number and bank account.
  static String partnerDocuments(String riderId) =>
      '/delivery/admin/partners/$riderId/documents/';
  static String verifyPartner(String riderId) =>
      '/delivery/admin/partners/$riderId/verify/';

  /// #73 GET / #74 POST - rider gig slots.
  static const String adminShifts = '/delivery/admin/shifts/';

  // Dashboard (#44) and all orders (#52)
  static const String dashboardStats = '/dashboard/stats/';
  static const String adminOrders = '/orders/admin/all/';

  // Restaurant commission (#63) and the dashboard leaderboard (#64)
  static String restaurantCommission(String id) =>
      '/restaurants/$id/commission/';
  static const String topRestaurants = '/restaurants/admin/top/';

  // Coupons admin CRUD (#55-#57)
  static const String adminCoupons = '/coupons/admin/all/';
  static const String createCoupon = '/coupons/admin/';
  static String adminCoupon(String id) => '/coupons/admin/$id/';

  // Home categories ("What's on your mind?") CRUD + photo (#88-#92)
  static const String homeCategories = '/restaurants/admin/categories/';
  static String homeCategory(String id) => '/restaurants/admin/categories/$id/';
  static String homeCategoryImage(String id) => '/restaurants/admin/categories/$id/image/';

  // Home categories a restaurant appears under (#86 GET, #87 PUT)
  static String restaurantCategories(String restaurantId) => '/restaurants/admin/$restaurantId/categories/';

  // Food menus: admin menu editor (#79-#84)
  static String adminMenu(String restaurantId) => '/menu/admin/restaurants/$restaurantId/foods/';
  static String adminMenuCategories(String restaurantId) => '/menu/admin/restaurants/$restaurantId/categories/';
  static String adminFood(String foodId) => '/menu/admin/foods/$foodId/';
  static String adminFoodImage(String foodId) => '/menu/admin/foods/$foodId/image/';

  /// #108 GET / #109 PUT - delivery slabs, GST rates, minimum order and rider pay (one row).
  static const String billingSettings = '/billing/admin/settings/';

  // Wallets & weekly payout statements (#113-#118)
  static const String walletBalances = '/wallet/admin/balances/';
  static const String walletEntries = '/wallet/admin/entries/';
  static const String payoutStatements = '/wallet/admin/statements/';
  static const String generateStatements = '/wallet/admin/statements/generate/';
  static String payStatement(String id) => '/wallet/admin/statements/$id/pay/';
  static const String exportStatements = '/wallet/admin/statements/export/';

  // Banners admin CRUD (#59-#62) and image upload (#65)
  static const String adminBanners = '/banners/admin/all/';
  static const String createBanner = '/banners/admin/';
  static String adminBanner(String id) => '/banners/admin/$id/';
  static const String uploadBannerImage = '/banners/admin/image/';

  /// Calls that never carry a Bearer token. A 401 from these means bad credentials,
  /// not an expired session, so the interceptor must not try to refresh.
  static const Set<String> public = {login, tokenRefresh, forgotPassword, resetPassword};
}
