import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';

/// Everything razorpay_flutter's Checkout needs to open, from #53.
class PaymentCreateResult {
  final String keyId;
  final String razorpayOrderId;
  final int amount; // paise
  final String name;
  final String? email;
  final String? contact;

  const PaymentCreateResult({
    required this.keyId,
    required this.razorpayOrderId,
    required this.amount,
    required this.name,
    this.email,
    this.contact,
  });

  factory PaymentCreateResult.fromJson(Map<String, dynamic> json) =>
      PaymentCreateResult(
        keyId: json['key_id'] as String? ?? '',
        razorpayOrderId: json['razorpay_order_id'] as String,
        amount: json['amount'] as int,
        name: json['name'] as String? ?? '',
        email: json['email'] as String?,
        contact: json['contact'] as String?,
      );
}

/// Online payments, customer side (#53, #54).
class PaymentRemoteDataSource {
  PaymentRemoteDataSource(this._dio);

  final Dio _dio;

  /// #53 POST /payments/{orderId}/create/ → creates (or resumes a still-pending)
  /// Razorpay order sized from the order's own total on the server.
  Future<PaymentCreateResult> createPayment(String orderId) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.paymentCreate(orderId),
        );
        return PaymentCreateResult.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  /// #54 POST /payments/{orderId}/confirm/ → verifies the Razorpay Checkout success
  /// callback server-side before marking the order paid.
  Future<void> confirmPayment({
    required String orderId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) => apiCall(() async {
    await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.paymentConfirm(orderId),
      data: {
        'razorpay_order_id': razorpayOrderId,
        'razorpay_payment_id': razorpayPaymentId,
        'razorpay_signature': razorpaySignature,
      },
    );
  });
}
