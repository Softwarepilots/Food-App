import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/core/network/api_response.dart';
import 'package:garuda_admin/core/theme/app_theme.dart';
import 'package:garuda_admin/features/payouts/data/datasources/payout_admin_remote_datasource.dart';
import 'package:garuda_admin/features/payouts/data/models/payout_models.dart';
import 'package:garuda_admin/features/payouts/presentation/providers/payouts_provider.dart';
import 'package:garuda_admin/features/payouts/presentation/screens/payouts_screen.dart';

/// Answers each request from [handler] and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Map<String, dynamic> body) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Dio _dio(_FakeAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

const _riderRow = {
  'party': 'rider',
  'party_id': 'u-1',
  'name': 'Ravi',
  'phone': '+919876543210',
  'balance': '-2150.00',
  'upi_id': 'ravi@okaxis',
  'bank': null,
};

const _restaurantRow = {
  'party': 'restaurant',
  'party_id': 'r-1',
  'name': 'Hotel Saravana',
  'phone': null,
  'balance': '1840.50',
  'upi_id': null,
  'bank': {
    'account_holder_name': 'Saravana Foods',
    'account_last4': '4321',
    'ifsc_code': 'SBIN0001234',
    'bank_name': 'SBI',
  },
};

const _statementJson = {
  'id': 's-1',
  'party': 'restaurant',
  'party_id': 'r-1',
  'name': 'Hotel Saravana',
  'week_ending': '2026-12-20',
  'amount': '1840.50',
  'paid_at': null,
  'reference': null,
  'created_at': '2026-12-21T01:00:00Z',
  'payout_to': {
    'upi_id': null,
    'account_holder_name': 'Saravana Foods',
    'account_number': '123456784321',
    'ifsc_code': 'SBIN0001234',
    'bank_name': 'SBI',
  },
};

Map<String, dynamic> _paid(Map<String, dynamic> s, String reference) => {
  ...s,
  'paid_at': '2026-12-24T10:00:00Z',
  'reference': reference,
};

class _FakePayoutApi extends PayoutAdminRemoteDataSource {
  _FakePayoutApi() : super(Dio());

  final List<Map<String, dynamic>> entries = [];
  final List<(String, String)> payments = [];
  Object? entryError;
  int generated = 0;

  @override
  Future<PaginatedResult<WalletBalanceModel>> getBalances({
    required WalletParty party,
    String? search,
    int page = 1,
  }) async => PaginatedResult.single([
    WalletBalanceModel.fromJson(
      party == WalletParty.rider ? _riderRow : _restaurantRow,
    ),
  ]);

  @override
  Future<WalletEntryModel> createEntry({
    required WalletParty party,
    required String partyId,
    required WalletEntryKind kind,
    required double amount,
    String? note,
  }) async {
    if (entryError != null) throw entryError!;
    entries.add({
      'party': party,
      'party_id': partyId,
      'kind': kind,
      'amount': amount,
      'note': note,
    });
    return WalletEntryModel(id: 1, kind: kind.apiValue, amount: amount);
  }

  @override
  Future<PaginatedResult<PayoutStatementModel>> getStatements({
    required String status,
    WalletParty? party,
    int page = 1,
  }) async =>
      PaginatedResult.single([PayoutStatementModel.fromJson(_statementJson)]);

  @override
  Future<List<PayoutStatementModel>> generateStatements() async {
    generated++;
    return [PayoutStatementModel.fromJson(_statementJson)];
  }

  @override
  Future<PayoutStatementModel> markPaid(String id, String reference) async {
    payments.add((id, reference));
    return PayoutStatementModel.fromJson(_paid(_statementJson, reference));
  }

  @override
  Future<StatementsCsv> exportStatements({required String status}) async =>
      StatementsCsv(
        fileName: 'garuda-statements-2026-12-24.csv',
        bytes: utf8.encode('statement_id\ns-1\n'),
      );
}

void main() {
  group('payout datasource', () {
    test('#113 sends party/search/page and reads balances + bank', () async {
      final adapter = _FakeAdapter(
        (_) => _json(200, {
          'success': true,
          'data': [_restaurantRow, _riderRow],
          'meta': {'count': 30, 'next': 'http://x/?page=2', 'previous': null},
        }),
      );
      final page = await PayoutAdminRemoteDataSource(
        _dio(adapter),
      ).getBalances(party: WalletParty.restaurant, search: ' sar ', page: 1);

      final sent = adapter.requests.single;
      expect(sent.path, '/wallet/admin/balances/');
      expect(sent.queryParameters, {
        'party': 'restaurant',
        'search': 'sar',
        'page': 1,
      });
      expect(page.meta.hasMore, isTrue);
      expect(page.items.first.balance, 1840.5);
      expect(page.items.first.bank!.accountLast4, '4321');
      expect(page.items.last.party, WalletParty.rider);
      expect(page.items.last.balance, -2150);
      expect(page.items.last.upiId, 'ravi@okaxis');
    });

    test('#114 posts a 2-dp amount string and drops a blank note', () async {
      final adapter = _FakeAdapter(
        (_) => _json(201, {
          'success': true,
          'data': {
            'id': 7,
            'kind': 'cash_deposit',
            'amount': '500.00',
            'order_id': null,
            'order_number': null,
            'note': null,
            'created_at': '2026-12-24T10:00:00Z',
          },
        }),
      );
      final entry = await PayoutAdminRemoteDataSource(_dio(adapter))
          .createEntry(
            party: WalletParty.rider,
            partyId: 'u-1',
            kind: WalletEntryKind.cashDeposit,
            amount: 500,
            note: '  ',
          );

      final sent = adapter.requests.single;
      expect(sent.method, 'POST');
      expect(sent.path, '/wallet/admin/entries/');
      expect(sent.data, {
        'party': 'rider',
        'party_id': 'u-1',
        'kind': 'cash_deposit',
        'amount': '500.00',
      });
      expect(entry.id, 7);
      expect(entry.amount, 500);
    });

    test('#114 400 keeps details as field errors', () async {
      final adapter = _FakeAdapter(
        (_) => _json(400, {
          'success': false,
          'error': {
            'code': 'validation_error',
            'message': 'Check the note.',
            'details': {
              'note': ['A note is required for an adjustment.'],
            },
          },
        }),
      );
      await expectLater(
        PayoutAdminRemoteDataSource(_dio(adapter)).createEntry(
          party: WalletParty.restaurant,
          partyId: 'r-1',
          kind: WalletEntryKind.adjustment,
          amount: -50,
        ),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.fieldErrors['note'],
            'note',
            ['A note is required for an adjustment.'],
          ),
        ),
      );
    });

    test('#115 filters and reads payout_to; #116 and #117', () async {
      final adapter = _FakeAdapter((options) {
        if (options.path.endsWith('/generate/')) {
          return _json(200, {
            'success': true,
            'data': {
              'created': 1,
              'statements': [_statementJson],
            },
          });
        }
        if (options.path.endsWith('/pay/')) {
          return _json(200, {
            'success': true,
            'data': _paid(_statementJson, 'UTR123'),
          });
        }
        return _json(200, {
          'success': true,
          'data': [_statementJson],
          'meta': {'count': 1, 'next': null, 'previous': null},
        });
      });
      final api = PayoutAdminRemoteDataSource(_dio(adapter));

      final page = await api.getStatements(status: 'unpaid');
      expect(adapter.requests.last.path, '/wallet/admin/statements/');
      expect(adapter.requests.last.queryParameters, {
        'status': 'unpaid',
        'party': 'all',
        'page': 1,
      });
      final s = page.items.single;
      expect(s.weekEnding, DateTime(2026, 12, 20));
      expect(s.amount, 1840.5);
      expect(s.isPaid, isFalse);
      expect(s.payoutTo!.accountNumber, '123456784321');

      expect((await api.generateStatements()).length, 1);
      expect(adapter.requests.last.method, 'POST');
      expect(adapter.requests.last.path, '/wallet/admin/statements/generate/');

      final paid = await api.markPaid('s-1', ' UTR123 ');
      expect(adapter.requests.last.path, '/wallet/admin/statements/s-1/pay/');
      expect(adapter.requests.last.data, {'reference': 'UTR123'});
      expect(paid.isPaid, isTrue);
      expect(paid.reference, 'UTR123');
    });

    test('#118 returns the CSV bytes and the server file name', () async {
      final adapter = _FakeAdapter(
        (_) => ResponseBody.fromBytes(
          utf8.encode('statement_id,name\ns-1,\'=Kitchen\n'),
          200,
          headers: {
            Headers.contentTypeHeader: ['text/csv'],
            'content-disposition': [
              'attachment; filename="garuda-statements-2026-12-24.csv"',
            ],
          },
        ),
      );
      final csv = await PayoutAdminRemoteDataSource(
        _dio(adapter),
      ).exportStatements(status: 'unpaid');

      expect(adapter.requests.single.path, '/wallet/admin/statements/export/');
      expect(adapter.requests.single.queryParameters, {'status': 'unpaid'});
      expect(adapter.requests.single.responseType, ResponseType.bytes);
      expect(csv.fileName, 'garuda-statements-2026-12-24.csv');
      expect(utf8.decode(csv.bytes), contains("'=Kitchen"));
    });

    test(
      '#118 error envelope (sent as bytes) keeps the server message',
      () async {
        final adapter = _FakeAdapter(
          (_) => _json(403, {
            'success': false,
            'error': {'code': 'permission_denied', 'message': 'Admins only.'},
          }),
        );
        await expectLater(
          PayoutAdminRemoteDataSource(
            _dio(adapter),
          ).exportStatements(status: 'unpaid'),
          throwsA(
            isA<ServerException>()
                .having((e) => e.message, 'message', 'Admins only.')
                .having((e) => e.code, 'code', 'permission_denied'),
          ),
        );
      },
    );
  });

  group('client-side validation', () {
    test('cash deposit must be positive; note optional', () {
      expect(
        validateWalletEntry(
          kind: WalletEntryKind.cashDeposit,
          amount: 500,
          note: '',
        ),
        isEmpty,
      );
      expect(
        validateWalletEntry(
          kind: WalletEntryKind.cashDeposit,
          amount: -5,
          note: '',
        ).keys,
        ['amount'],
      );
    });

    test('adjustment: any non-zero amount, note required', () {
      expect(
        validateWalletEntry(
          kind: WalletEntryKind.adjustment,
          amount: -50,
          note: 'Penalty',
        ),
        isEmpty,
      );
      expect(
        validateWalletEntry(
          kind: WalletEntryKind.adjustment,
          amount: 0,
          note: ' ',
        ).keys,
        containsAll(['amount', 'note']),
      );
      expect(
        validateWalletEntry(
          kind: WalletEntryKind.adjustment,
          amount: null,
          note: 'x',
        ).keys,
        ['amount'],
      );
    });

    test('payment reference is 3-60 characters', () {
      expect(validatePaymentReference(' ab '), isNotNull);
      expect(validatePaymentReference('UTR'), isNull);
      expect(validatePaymentReference('x' * 61), isNotNull);
    });
  });

  group('Payouts screen', () {
    late _FakePayoutApi api;
    late List<(String, Uint8List)> saved;

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      api = _FakePayoutApi();
      saved = [];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            payoutAdminRemoteDataSourceProvider.overrideWithValue(api),
            fileSaverProvider.overrideWithValue(
              (name, bytes) async => saved.add((name, bytes)),
            ),
          ],
          // The real theme: its buttons' infinite minimum width breaks Rows that don't size them.
          child: MaterialApp(
            theme: AppTheme.light,
            home: const PayoutsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('wallets: balances, adjustment errors, cash deposit', (
      tester,
    ) async {
      await pump(tester);

      expect(find.text('Payouts'), findsOneWidget);
      expect(find.text('Hotel Saravana'), findsOneWidget);
      expect(find.text('Garuda owes them'), findsOneWidget);
      expect(find.text('SBI ••4321 · SBIN0001234'), findsOneWidget);
      expect(find.text('Record cash deposit'), findsNothing);

      // Adjustment: blocked client-side, then a server field error shows under the note.
      await tester.tap(find.text('Adjustment'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pump();
      expect(find.text('Enter an amount.'), findsOneWidget);
      expect(api.entries, isEmpty);

      api.entryError = const ValidationException(
        'Check the note.',
        fieldErrors: {
          'note': ['Too long.'],
        },
      );
      await tester.enterText(find.byKey(const ValueKey('entry-amount')), '-50');
      await tester.enterText(find.byKey(const ValueKey('entry-note')), 'Late');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Too long.'), findsOneWidget);

      api.entryError = null;
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();
      expect(api.entries.single['amount'], -50);
      expect(api.entries.single['kind'], WalletEntryKind.adjustment);
      expect(find.text('Adjustment saved for Hotel Saravana.'), findsOneWidget);

      // Riders: owed-to-Garuda balance and the cash deposit action.
      await tester.tap(find.text('Riders'));
      await tester.pumpAndSettle();
      expect(find.text('Owes Garuda'), findsOneWidget);
      await tester.tap(find.text('Record cash deposit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('entry-amount')),
        '2150',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Record'));
      await tester.pumpAndSettle();
      expect(api.entries.last['kind'], WalletEntryKind.cashDeposit);
      expect(api.entries.last['party_id'], 'u-1');
      expect(find.text('Cash deposit recorded for Ravi.'), findsOneWidget);
    });

    testWidgets('statements: create, mark paid, download CSV', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Statements'));
      await tester.pumpAndSettle();

      expect(find.text('Unpaid'), findsWidgets);
      expect(find.text('Saravana Foods · A/c 123456784321'), findsOneWidget);

      await tester.tap(find.text('Create statements'));
      await tester.pumpAndSettle();
      expect(api.generated, 1);
      expect(find.text('Created 1 statement for last week.'), findsOneWidget);

      await tester.tap(find.text('Mark paid'));
      await tester.pumpAndSettle();
      expect(find.textContaining('can\'t be undone'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('paid-reference')), 'U');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Mark paid'));
      await tester.pump();
      expect(find.text('Enter 3 to 60 characters.'), findsOneWidget);
      expect(api.payments, isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('paid-reference')),
        'UTR998877',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Mark paid'));
      await tester.pumpAndSettle();
      expect(api.payments.single, ('s-1', 'UTR998877'));
      expect(find.text('Ref UTR998877'), findsOneWidget);
      expect(find.text('Paid 24 Dec 2026'), findsOneWidget);

      await tester.tap(find.text('Download CSV'));
      await tester.pumpAndSettle();
      expect(saved.single.$1, 'garuda-statements-2026-12-24.csv');
      expect(utf8.decode(saved.single.$2), startsWith('statement_id'));
    });
  });
}
