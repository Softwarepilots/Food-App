import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../data/datasources/payment_remote_datasource.dart';
import '../../data/datasources/razorpay_checkout_datasource.dart';
import '../../data/models/order_model.dart';

final paymentRemoteDataSourceProvider = Provider<PaymentRemoteDataSource>((
  ref,
) {
  return PaymentRemoteDataSource(ref.watch(dioProvider));
});

final razorpayCheckoutDataSourceProvider = Provider<RazorpayCheckoutDataSource>(
  (ref) {
    return RazorpayCheckoutDataSource();
  },
);

enum PaymentAttemptOutcome { paid, cancelled, failed }

class PaymentAttemptResult {
  final PaymentAttemptOutcome outcome;
  final String? message;

  const PaymentAttemptResult(this.outcome, {this.message});
}

/// Shared by Checkout (right after placing an online order) and Order Detail's "Complete
/// Payment" retry: #67 starts/resumes a Razorpay order, opens Checkout, then #68 confirms a
/// successful payment with the server before anything's considered paid.
class PaymentOrchestrator {
  PaymentOrchestrator(this._remote, this._razorpay);

  final PaymentRemoteDataSource _remote;
  final RazorpayCheckoutDataSource _razorpay;

  Future<PaymentAttemptResult> payForOrder(OrderModel order) async {
    final payment = await _remote.createPayment(order.id);
    final result = await _razorpay.open(
      keyId: payment.keyId,
      razorpayOrderId: payment.razorpayOrderId,
      amountPaise: payment.amount,
      name: payment.name,
      email: payment.email,
      contact: payment.contact,
    );
    switch (result.outcome) {
      case RazorpayOutcome.cancelled:
        return const PaymentAttemptResult(PaymentAttemptOutcome.cancelled);
      case RazorpayOutcome.failed:
        return PaymentAttemptResult(
          PaymentAttemptOutcome.failed,
          message: result.message,
        );
      case RazorpayOutcome.success:
        await _remote.confirmPayment(
          orderId: order.id,
          razorpayOrderId: result.razorpayOrderId!,
          razorpayPaymentId: result.paymentId!,
          razorpaySignature: result.signature!,
        );
        return const PaymentAttemptResult(PaymentAttemptOutcome.paid);
    }
  }
}

final paymentOrchestratorProvider = Provider<PaymentOrchestrator>((ref) {
  return PaymentOrchestrator(
    ref.watch(paymentRemoteDataSourceProvider),
    ref.watch(razorpayCheckoutDataSourceProvider),
  );
});
