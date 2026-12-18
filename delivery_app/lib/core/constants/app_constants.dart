class AppConstants {
  AppConstants._();

  static const String appName = 'Garuda Rider';
  static const String appTagline = 'Deliver orders on Garuda.';
  static const int defaultPageSize = 20;
  static const Duration availableOrdersPollInterval = Duration(seconds: 15);

  /// Setup documents (#59). The server enforces the same limit and checks the real file type.
  static const int maxDocumentBytes = 5 * 1024 * 1024;
  static const List<String> documentExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

  /// A 5 MB file on slow mobile data needs longer than the normal request timeout.
  static const Duration uploadTimeout = Duration(seconds: 90);

  static const String currencySymbol = '₹';
  static const String currencyCode = 'INR';
}
