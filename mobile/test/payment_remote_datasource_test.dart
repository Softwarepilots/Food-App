import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/orders/data/datasources/payment_remote_datasource.dart';

/// Answers every request with one canned response and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

PaymentRemoteDataSource _datasource(_FakeAdapter adapter) =>
    PaymentRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

void main() {
  test('createPayment posts to #53 and parses the result', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'key_id': 'rzp_test_key',
        'razorpay_order_id': 'order_abc123',
        'amount': 30300,
        'currency': 'INR',
        'order_id': 'o-77',
        'name': 'Asha',
        'email': null,
        'contact': '+919876543210',
      },
    });

    final result = await _datasource(adapter).createPayment('o-77');

    final req = adapter.requests.single;
    expect(req.method, 'POST');
    expect(req.path, '/payments/o-77/create/');
    expect(result.keyId, 'rzp_test_key');
    expect(result.razorpayOrderId, 'order_abc123');
    expect(result.amount, 30300);
    expect(result.contact, '+919876543210');
  });

  test(
    'createPayment maps an already-paid order (409) to a ServerException',
    () async {
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {'code': 'conflict', 'message': 'This order is already paid.'},
      });

      expect(
        _datasource(adapter).createPayment('o-77'),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('already paid'),
          ),
        ),
      );
    },
  );

  test('confirmPayment posts the three Razorpay ids to #54', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {'confirmed': true},
    });

    await _datasource(adapter).confirmPayment(
      orderId: 'o-77',
      razorpayOrderId: 'order_abc123',
      razorpayPaymentId: 'pay_xyz',
      razorpaySignature: 'sig123',
    );

    final req = adapter.requests.single;
    expect(req.method, 'POST');
    expect(req.path, '/payments/o-77/confirm/');
    expect(req.data, {
      'razorpay_order_id': 'order_abc123',
      'razorpay_payment_id': 'pay_xyz',
      'razorpay_signature': 'sig123',
    });
  });

  test(
    'confirmPayment maps a bad signature (400) to a ValidationException',
    () async {
      final adapter = _FakeAdapter(400, {
        'success': false,
        'error': {
          'code': 'validation_error',
          'message': "Payment couldn't be verified.",
          'details': {
            'razorpay_signature': ["Payment couldn't be verified."],
          },
        },
      });

      expect(
        _datasource(adapter).confirmPayment(
          orderId: 'o-77',
          razorpayOrderId: 'order_abc123',
          razorpayPaymentId: 'pay_xyz',
          razorpaySignature: 'bad',
        ),
        throwsA(isA<ValidationException>()),
      );
    },
  );
}
