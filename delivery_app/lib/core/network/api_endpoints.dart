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

  // Auth. Pilots sign in with phone + Firebase OTP (#66), then #5-#8 with the issued tokens.
  static const String firebaseAuth = '/auth/firebase/';
  static const String tokenRefresh = '/auth/token/refresh/';
  static const String logout = '/auth/logout/';
  static const String me = '/auth/me/';

  /// #123: this phone's FCM token, for push.
  static const String pushDevices = '/notifications/devices/';

  // Rider profile (#37 GET, #38 POST)
  static const String myPartner = '/delivery/partners/me/';
  static const String myPartnerStatus = '/delivery/partners/me/status/'; // #39

  /// #58 GET / #59 POST - the rider's Setup files.
  static const String myDocuments = '/delivery/partners/me/documents/';

  /// #60 PUT - where the rider's earnings are paid.
  static const String myBankAccount = '/delivery/partners/me/bank-account/';

  /// #93 GET `?period=today|week|month` - the Pilot's earnings (delivery fees) and a
  /// 7-day trend.
  static const String myEarnings = '/delivery/partners/me/earnings/';

  /// #110 GET - the Pilot's wallet: balance, cash limit, recent entries and weekly statements.
  static const String myWallet = '/delivery/partners/me/wallet/';

  /// #112 GET - one weekly payout statement with its entries.
  static String walletStatement(String id) => '/wallet/statements/$id/';

  /// #120 PUT `{upi_id|null}` - the optional UPI ID payouts can go to.
  static const String myUpi = '/delivery/partners/me/upi/';

  // Rider orders (#40-#43)
  static const String myDeliveries = '/delivery/orders/mine/';
  static String deliverOrder(String orderId) =>
      '/delivery/orders/$orderId/deliver/';
  static const String availableOrders = '/delivery/orders/available/';
  static String acceptOrder(String orderId) =>
      '/delivery/orders/$orderId/accept/';

  /// #127 POST - the Pilot denied the New Order Request: #40 stops offering it to them.
  static String declineOrder(String orderId) =>
      '/delivery/orders/$orderId/decline/';

  /// #124 POST - the Pilot is at the restaurant (the Partner app shows "has arrived").
  static String arrivedAtRestaurant(String orderId) =>
      '/delivery/orders/$orderId/arrived/';

  /// #125 POST `{code}` - the restaurant's 4-digit pickup code → out_for_delivery.
  static String pickUpOrder(String orderId) => '/delivery/orders/$orderId/pickup/';

  /// #70 PUT - the rider's latest GPS point while a delivery is in progress.
  static const String myLocation = '/delivery/partners/me/location/';

  /// #71 GET - restaurant, drop-off and rider pins for the tracking map.
  static String orderTracking(String orderId) => '/orders/$orderId/tracking/';

  /// #75 GET (thread, `?after=` to poll) / #76 POST - chat with the customer.
  static String orderMessages(String orderId) => '/orders/$orderId/messages/';

  // Notifications (#94-#97)
  static const String notifications = '/notifications/';
  static const String notificationsUnreadCount = '/notifications/unread-count/';
  static String readNotification(String id) => '/notifications/$id/read/';
  static const String readAllNotifications = '/notifications/read-all/';

  // Gigs (P1-P4)
  static const String shifts = '/delivery/shifts/';
  static const String myShifts = '/delivery/shifts/mine/';
  static String bookShift(String id) => '/delivery/shifts/$id/book/';
  static String cancelShift(String id) => '/delivery/shifts/$id/cancel/';

  /// Calls that never carry a Bearer token. A 401 from these means bad credentials,
  /// not an expired session, so the interceptor must not try to refresh.
  static const Set<String> public = {firebaseAuth, tokenRefresh};
}
