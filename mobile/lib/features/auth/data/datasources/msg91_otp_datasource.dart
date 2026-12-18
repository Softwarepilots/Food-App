import 'package:sendotp_flutter_sdk/sendotp_flutter_sdk.dart';

import '../../../../core/error/app_exception.dart';

/// Wraps MSG91's OTP Widget SDK: it sends and verifies the SMS code entirely
/// client-side via MSG91. The resulting access-token is handed to
/// [AuthRemoteDataSource.msg91Login] so the backend can verify it server-side
/// (control.msg91.com) and issue Garuda's own tokens.
class Msg91OtpDataSource {
  Msg91OtpDataSource() {
    OTPWidget.initializeWidget(_widgetId, _authToken);
  }

  // Per-account widget config, not the server-side MSG91_AUTH_KEY (that one stays
  // backend-only). Override per build: flutter run --dart-define=MSG91_WIDGET_ID=...
  // --dart-define=MSG91_AUTH_TOKEN=...
  static const String _widgetId = String.fromEnvironment('MSG91_WIDGET_ID');
  static const String _authToken = String.fromEnvironment('MSG91_AUTH_TOKEN');

  /// Starts phone verification. [phoneNumber] must be digits only with country
  /// code, no `+` (e.g. `917708525921`). Returns a request id to pass to
  /// [confirmCode].
  Future<String> sendCode(String phoneNumber) async {
    final response = await _call(
      () => OTPWidget.sendOTP({'identifier': phoneNumber}),
    );
    if (response == null || response['type'] != 'success') {
      throw ValidationException(
        _message(response) ?? 'Could not send OTP. Please try again.',
      );
    }
    final reqId = response['message'];
    if (reqId is! String || reqId.isEmpty) {
      throw const ValidationException('Could not send OTP. Please try again.');
    }
    return reqId;
  }

  /// Confirms the user-entered SMS code and returns MSG91's access-token, which
  /// the backend verifies server-side — this app never trusts a client-side
  /// "verified" result on its own.
  Future<String> confirmCode({
    required String reqId,
    required String otp,
  }) async {
    final response = await _call(
      () => OTPWidget.verifyOTP({'reqId': reqId, 'otp': otp}),
    );
    if (response == null || response['type'] != 'success') {
      throw ValidationException(
        _message(response) ??
            'Invalid or expired OTP. Please request a new one.',
        fieldErrors: const {
          'otp': ['Invalid OTP.'],
        },
      );
    }
    // MSG91's docs describe the verified access-token as the widget's "message"
    // field by the time verification succeeds; some flows expose it under an
    // explicit 'access-token' key instead, so check that first.
    final token = response['access-token'] ?? response['message'];
    if (token is! String || token.isEmpty) {
      throw const ValidationException(
        'Could not verify OTP. Please try again.',
      );
    }
    return token;
  }

  Future<void> resend(String reqId) async {
    final response = await _call(() => OTPWidget.retryOTP({'reqId': reqId}));
    if (response == null || response['type'] != 'success') {
      throw ValidationException(
        _message(response) ?? 'Could not resend OTP. Please try again.',
      );
    }
  }

  String? _message(Map<String, dynamic>? response) {
    final m = response?['message'];
    return m is String ? m : null;
  }

  /// The SDK throws a plain [Exception] (never a typed one) for network/HTTP
  /// failures, so map on the message text rather than the exception type.
  Future<Map<String, dynamic>?> _call(
    Future<Map<String, dynamic>?> Function() fn,
  ) async {
    try {
      return await fn();
    } catch (e) {
      final text = e.toString().toLowerCase();
      if (text.contains('timeout')) throw const TimeoutAppException();
      if (text.contains('socket') ||
          text.contains('network') ||
          text.contains('failed host lookup')) {
        throw const NetworkException();
      }
      throw UnknownException(e.toString());
    }
  }
}
