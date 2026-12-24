import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/wallet/data/datasources/wallet_remote_datasource.dart';
import 'package:garuda_partner/core/utils/validators.dart';
import 'package:garuda_partner/features/wallet/data/models/bank_account_model.dart';
import 'package:garuda_partner/features/wallet/data/models/wallet_model.dart';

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

  test('getPayouts reads GST on commission and the restaurant offer', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [
        {
          'order_id': 'o-3',
          'order_number': 'GAR10300',
          'delivered_at': '2026-12-24T08:30:00Z',
          'sales': '300.00',
          'commission': '34.22',
          'commission_gst': '5.22',
          'restaurant_discount': '30.00',
          'payout': '255.78',
        },
        {
          'order_id': 'o-1',
          'order_number': 'GAR10001',
          'delivered_at': '2026-12-01T08:30:00Z',
          'sales': '420.00',
          'commission': '63.00',
          'commission_gst': null,
          'restaurant_discount': '0.00',
          'payout': '357.00',
        },
      ],
      'meta': {'count': 2, 'next': null, 'previous': null},
    });

    final page = await _datasource(adapter).getPayouts('r-1', page: 1);

    final billed = page.items.first;
    expect(billed.commissionGst, 5.22);
    expect(billed.commissionBeforeGst, closeTo(29.0, 0.001));
    expect(billed.restaurantDiscount, 30.0);
    final old = page.items.last;
    expect(old.commissionGst, isNull);
    expect(old.commissionBeforeGst, 63.0);
    expect(old.restaurantDiscount, 0);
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

  test('getWallet parses balance, entries and statements (#111)', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'balance': '-25.50',
        'app_owes_you': '0.00',
        'you_owe_app': '25.50',
        'cash_limit': null,
        'recent': [
          {
            'id': 7,
            'kind': 'earning',
            'amount': '357.00',
            'order_id': 'o-1',
            'order_number': 'GRD-12',
            'note': null,
            'created_at': '2026-12-21T08:30:00Z',
          },
          {
            'id': 8,
            'kind': 'adjustment',
            'amount': '-382.50',
            'order_id': null,
            'order_number': null,
            'note': 'Refund',
            'created_at': '2026-12-22T08:30:00Z',
          },
        ],
        'statements': [
          {
            'id': 's-1',
            'week_ending': '2026-12-20',
            'amount': '1250.00',
            'paid_at': null,
            'reference': null,
            'created_at': '2026-12-21T01:00:00Z',
          },
        ],
      },
    });

    final wallet = await _datasource(adapter).getWallet('r-1');

    expect(adapter.requests.single.path, '/restaurants/r-1/wallet/');
    expect(wallet.balance, -25.5);
    expect(wallet.owesGaruda, isTrue);
    expect(wallet.youOweApp, 25.5);
    expect(wallet.cashLimit, isNull);
    expect(wallet.recent.first.title, 'Order #GRD-12');
    expect(wallet.recent.last.title, 'Adjustment · Refund');
    expect(wallet.recent.last.amount, -382.5);
    final statement = wallet.statements.single;
    expect(statement.weekEnding, DateTime(2026, 12, 20));
    expect(statement.amount, 1250.0);
    expect(statement.isPaid, isFalse);
  });

  test('getStatement reads a paid statement and its entries (#112)', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'id': 's-1',
        'week_ending': '2026-12-20',
        'amount': '357.00',
        'paid_at': '2026-12-22T09:00:00Z',
        'reference': 'UTR998877',
        'created_at': '2026-12-21T01:00:00Z',
        'entries': [
          {
            'id': 7,
            'kind': 'earning',
            'amount': '357.00',
            'order_id': 'o-1',
            'order_number': 'GRD-12',
            'note': null,
            'created_at': '2026-12-21T08:30:00Z',
          },
        ],
      },
    });

    final s = await _datasource(adapter).getStatement('s-1');

    expect(adapter.requests.single.path, '/wallet/statements/s-1/');
    expect(s.isPaid, isTrue);
    expect(s.reference, 'UTR998877');
    expect(s.entries.single.orderNumber, 'GRD-12');
  });

  test(
    'UPI ID: GET reads it, PUT trims and sends null to remove (#119)',
    () async {
      final get = _FakeAdapter(200, {
        'success': true,
        'data': {'upi_id': null},
      });
      expect(await _datasource(get).getUpiId('r-1'), isNull);
      expect(get.requests.single.path, '/restaurants/r-1/upi/');

      final put = _FakeAdapter(200, {
        'success': true,
        'data': {'upi_id': 'murugan@okaxis'},
      });
      final saved = await _datasource(put).saveUpiId('r-1', ' murugan@okaxis ');
      expect(saved, 'murugan@okaxis');
      expect(put.requests.single.method, 'PUT');
      expect(put.requests.single.data, {'upi_id': 'murugan@okaxis'});

      final remove = _FakeAdapter(200, {
        'success': true,
        'data': {'upi_id': null},
      });
      await _datasource(remove).saveUpiId('r-1', '  ');
      expect(remove.requests.single.data, {'upi_id': null});
    },
  );

  test('a payout entry without a note reads "Paid to you"', () {
    final e = WalletEntryModel.fromJson({
      'id': 9,
      'kind': 'payout',
      'amount': '-100.00',
      'note': ' ',
    });
    expect(e.title, 'Paid to you');
    expect(e.note, isNull);
  });

  test('UPI validator matches the server pattern', () {
    expect(Validators.upiId(''), isNull);
    expect(Validators.upiId('murugan@okaxis'), isNull);
    expect(Validators.upiId('a.b-c_9@ybl'), isNull);
    expect(Validators.upiId('murugan'), isNotNull);
    expect(Validators.upiId('m@okaxis'), isNotNull);
    expect(Validators.upiId('murugan@1bank'), isNotNull);
  });
}
