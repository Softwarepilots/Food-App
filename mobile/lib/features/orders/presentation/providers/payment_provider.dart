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

/// Drives one "pay for this order" attempt: create (or resume) the Razorpay order,
/// open Checkout, then confirm on success. Cancel/fail outcomes are returned, not
/// thrown — only a network/API failure from create or confirm propagates, since
/// those mean the attempt never really happened.
class PaymentOrchestrator {
  PaymentOrchestrator(this._payments, this._checkout);

  final PaymentRemoteDataSource _payments;
  final RazorpayCheckoutDataSource _checkout;

  Future<PaymentAttemptResult> payForOrder(OrderModel order) async {
    final created = await _payments.createPayment(order.id);
    final result = await _checkout.open(
      keyId: created.keyId,
      razorpayOrderId: created.razorpayOrderId,
      amountPaise: created.amount,
      name: created.name,
      email: created.email,
      contact: created.contact,
    );

    switch (result.outcome) {
      case RazorpayOutcome.success:
        await _payments.confirmPayment(
          orderId: order.id,
          razorpayOrderId: created.razorpayOrderId,
          razorpayPaymentId: result.razorpayPaymentId!,
          razorpaySignature: result.razorpaySignature!,
        );
        return const PaymentAttemptResult(PaymentAttemptOutcome.paid);
      case RazorpayOutcome.cancelled:
        return const PaymentAttemptResult(PaymentAttemptOutcome.cancelled);
      case RazorpayOutcome.failed:
        return PaymentAttemptResult(
          PaymentAttemptOutcome.failed,
          message: result.message,
        );
    }
  }
}

final paymentOrchestratorProvider = Provider<PaymentOrchestrator>((ref) {
  return PaymentOrchestrator(
    ref.watch(paymentRemoteDataSourceProvider),
    ref.watch(razorpayCheckoutDataSourceProvider),
  );
});
