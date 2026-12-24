import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/wallet/data/datasources/wallet_remote_datasource.dart';
import 'package:garuda_partner/features/wallet/data/models/bank_account_model.dart';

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

WalletRemoteDataSource _datasource(_FakeAdapter adapter) =>
    WalletRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _account = {
  'account_holder_name': 'Murugan S',
  'account_last4': '9012',
  'ifsc_code': 'SBIN0001234',
  'bank_name': null,
  'updated_at': '2026-12-20T10:00:00Z',
};

void main() {
  test('getBankAccount: null data means no account saved yet', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': null});

    final account = await _datasource(adapter).getBankAccount('r-1');

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/restaurants/r-1/bank-account/');
    expect(account, isNull);
  });

  test('getBankAccount parses the masked account', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': _account});

    final account = await _datasource(adapter).getBankAccount('r-1');

    expect(account!.maskedNumber, 'XXXX XXXX 9012');
  });

  test('saveBankAccount PUTs the #104 body', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': _account});

    final saved = await _datasource(adapter).saveBankAccount(
      'r-1',
      const BankAccountInput(
        accountHolderName: 'Murugan S',
        accountNumber: '123456789012',
        ifscCode: 'sbin0001234',
        bankName: 'SBI',
      ),
    );

    final req = adapter.requests.single;
    expect(req.method, 'PUT');
    expect(req.path, '/restaurants/r-1/bank-account/');
    expect(req.data, {
      'account_holder_name': 'Murugan S',
      'account_number': '123456789012',
      'ifsc_code': 'SBIN0001234',
      'bank_name': 'SBI',
    });
    expect(saved.accountLast4, '9012');
  });

  test(
    'saveBankAccount: server field errors come back on the exception',
    () async {
      final adapter = _FakeAdapter(400, {
        'success': false,
        'error': {
          'code': 'validation_error',
          'message': 'Please check the highlighted fields.',
          'details': {
            'ifsc_code': ['Enter a valid IFSC code.'],
          },
        },
      });

      await expectLater(
        _datasource(adapter).saveBankAccount(
          'r-1',
          const BankAccountInput(
            accountHolderName: 'A',
            accountNumber: '123456789',
            ifscCode: 'SBIN0001234',
          ),
        ),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.fieldErrors['ifsc_code'],
            'ifsc_code',
            ['Enter a valid IFSC code.'],
          ),
        ),
      );
    },
  );

  test('getPayouts reads one page of the ledger and its paging meta', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        {
          'order_id': 'o-2',
          'order_number': 'GAR10253',
          'delivered_at': '2026-12-21T08:30:00Z',
          'sales': '420.00',
          'commission': '63.00',
          'payout': '357.00',
        },
      ],
      'meta': {
        'count': 21,
        'next': 'http://test/api/v1/restaurants/r-1/payouts/?page=3',
        'previous': '...',
      },
    });

    final page = await _datasource(adapter).getPayouts('r-1', page: 2);

    final req = adapter.requests.single;
    expect(req.path, '/restaurants/r-1/payouts/');
    expect(req.queryParameters, {'page': 2});
    expect(page.items.single.payout, 357.0);
    expect(page.meta.count, 21);
    expect(page.meta.hasMore, isTrue);
  });

  test("another owner's restaurant is a 404", () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {
        'code': 'not_found',
        'message': 'Restaurant not found.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).getPayouts('r-2'),
      throwsA(isA<ServerException>()),
    );
  });
}
