class AppConstants {
  AppConstants._();

  static const String appName = 'Garuda Partner';
  static const String appTagline = 'Manage your restaurant on Garuda.';
  static const int defaultPageSize = 20;
  static const Duration orderPollInterval = Duration(seconds: 15);
  static const String currencySymbol = '₹';
  static const String currencyCode = 'INR';

  /// Compliance documents (#54): same limit as the API's DOCUMENT_MAX_BYTES, checked here first
  /// so the owner isn't made to upload a file the server will refuse.
  static const int maxDocumentBytes = 5 * 1024 * 1024;
  static const List<String> documentExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

  /// Uploads over mobile data need longer than the client's default 20 s.
  static const Duration uploadTimeout = Duration(seconds: 90);
}
