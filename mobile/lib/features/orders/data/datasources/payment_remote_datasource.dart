import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_error.dart';

class PaymentCreateResult {
  final String keyId;
  final String razorpayOrderId;
  final int amount;
  final String name;
  final String? email;
  final String contact;

  const PaymentCreateResult({
    required this.keyId,
    required this.razorpayOrderId,
    required this.amount,
    required this.name,
    this.email,
    required this.contact,
  });

  factory PaymentCreateResult.fromJson(Map<String, dynamic> json) =>
      PaymentCreateResult(
        keyId: json['key_id'] as String,
        razorpayOrderId: json['razorpay_order_id'] as String,
        amount: json['amount'] as int,
        name: json['name'] as String,
        email: json['email'] as String?,
        contact: json['contact'] as String,
      );
}

/// Online payments: #67, #68.
class PaymentRemoteDataSource {
  PaymentRemoteDataSource(this._dio);

  final Dio _dio;

  /// #67 POST /payments/{orderId}/create/ → starts (or resumes) a Razorpay order for
  /// [orderId]. The amount comes back from the server — never sent by the app.
  Future<PaymentCreateResult> createPayment(String orderId) =>
      apiCall(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          ApiEndpoints.paymentCreate(orderId),
        );
        return PaymentCreateResult.fromJson(
          res.data!['data'] as Map<String, dynamic>,
        );
      });

  /// #68 POST /payments/{orderId}/confirm/ → the fast path right after Razorpay
  /// Checkout's success callback. The server verifies the signature before trusting it.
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
