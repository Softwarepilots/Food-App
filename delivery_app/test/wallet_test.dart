import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/core/error/failure.dart';
import 'package:garuda_delivery/core/router/route_paths.dart';
import 'package:garuda_delivery/core/theme/app_theme.dart';
import 'package:garuda_delivery/features/earnings/data/datasources/wallet_remote_datasource.dart';
import 'package:garuda_delivery/features/earnings/data/models/wallet_model.dart';
import 'package:garuda_delivery/features/earnings/presentation/providers/wallet_provider.dart';
import 'package:garuda_delivery/features/earnings/presentation/screens/statement_detail_screen.dart';
import 'package:garuda_delivery/features/earnings/presentation/screens/wallet_screen.dart';
import 'package:garuda_delivery/features/earnings/presentation/widgets/wallet_display.dart';
import 'package:garuda_delivery/features/orders/data/datasources/delivery_order_remote_datasource.dart';
import 'package:garuda_delivery/features/orders/presentation/widgets/cash_limit_dialog.dart';
import 'package:garuda_delivery/features/profile/data/datasources/partner_remote_datasource.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';
import 'package:garuda_delivery/features/profile/presentation/providers/partner_provider.dart';
import 'package:garuda_delivery/features/profile/presentation/widgets/upi_id_form.dart';
import 'package:go_router/go_router.dart';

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

Dio _dio(_FakeAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

Map<String, dynamic> _entry(
  int id,
  String kind,
  String amount, {
  String? orderNumber,
  String? note,
}) => {
  'id': id,
  'kind': kind,
  'amount': amount,
  'order_id': orderNumber == null ? null : 'o-$id',
  'order_number': orderNumber,
  'note': note,
  'created_at': '2026-12-23T10:00:00Z',
};

final _walletJson = <String, dynamic>{
  'balance': '-1500.00',
  'app_owes_you': '0.00',
  'you_owe_app': '1500.00',
  'cash_limit': '2000.00',
  'recent': [
    _entry(3, 'cash_collected', '-540.00', orderNumber: 'GRD-12'),
    _entry(2, 'rider_earning', '40.00', orderNumber: 'GRD-12'),
    _entry(1, 'payout', '-320.00', note: 'UTR998877'),
  ],
  'statements': [
    {
      'id': 's-2',
      'week_ending': '2026-12-20',
      'amount': '320.00',
      'paid_at': '2026-12-22T09:30:00Z',
      'reference': 'UTR998877',
      'created_at': '2026-12-21T01:00:00Z',
    },
  ],
};

WalletModel get _wallet => WalletModel.fromJson(_walletJson);

final _profile = PartnerProfileModel.fromJson(const {
  'user_id': 'u-1',
  'vehicle_type': 'motorcycle',
  'is_verified': true,
  'upi_id': 'karthik@okaxis',
});

class _Profile extends MyPartnerProfileNotifier {
  @override
  Future<PartnerProfileModel?> build() async => _profile;
}

class _FakePartnerApi extends PartnerRemoteDataSource {
  _FakePartnerApi() : super(Dio());

  final List<String?> saved = [];

  @override
  Future<String?> saveUpiId(String? upiId) async {
    saved.add(upiId);
    return upiId;
  }
}

void main() {
  group('datasources', () {
    test(
      '#110 reads the wallet: entries, statements and the cash limit',
      () async {
        final adapter = _FakeAdapter(200, {
          'success': true,
          'data': _walletJson,
        });

        final wallet = await WalletRemoteDataSource(_dio(adapter)).getWallet();

        expect(adapter.requests.single.path, '/delivery/partners/me/wallet/');
        expect(wallet.balance, -1500);
        expect(wallet.cashHeld, 1500);
        expect(wallet.cashLimit, 2000);
        expect(wallet.recent.first.id, '3');
        expect(wallet.recent.first.kind, WalletEntryKind.cashCollected);
        expect(wallet.statements.single.isPaid, isTrue);
        expect(wallet.statements.single.entries, isEmpty);
      },
    );

    test('#112 reads one statement with its entries', () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          'id': 's-1',
          'week_ending': '2026-12-20',
          'amount': '80.00',
          'paid_at': null,
          'reference': null,
          'created_at': '2026-12-21T01:00:00Z',
          'entries': [
            _entry(5, 'rider_earning', '40.00', orderNumber: 'GRD-7'),
            _entry(6, 'rider_earning', '40.00', orderNumber: 'GRD-8'),
          ],
        },
      });

      final s = await WalletRemoteDataSource(_dio(adapter)).getStatement('s-1');

      expect(adapter.requests.single.path, '/wallet/statements/s-1/');
      expect(s.isPaid, isFalse);
      expect(s.amount, 80);
      expect(s.entries.map((e) => e.orderNumber), ['GRD-7', 'GRD-8']);
    });

    test(
      '#120 sends the UPI ID (null removes it) and #37 reads it back',
      () async {
        final adapter = _FakeAdapter(200, {
          'success': true,
          'data': {'upi_id': null},
        });

        final saved = await PartnerRemoteDataSource(
          _dio(adapter),
        ).saveUpiId(null);

        expect(adapter.requests.single.method, 'PUT');
        expect(adapter.requests.single.path, '/delivery/partners/me/upi/');
        expect(adapter.requests.single.data, {'upi_id': null});
        expect(saved, isNull);
        expect(_profile.upiId, 'karthik@okaxis');
        expect(
          _profile.withContact(fullName: 'K', phoneNumber: '1').upiId,
          'karthik@okaxis',
        );
      },
    );

    test('#41 keeps the cash_limit code and the server message', () async {
      const message =
          "You're holding ₹2000.00 in cash. Deposit it with Garuda before taking another cash order.";
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {'code': 'cash_limit', 'message': message},
      });

      final call = DeliveryOrderRemoteDataSource(
        _dio(adapter),
      ).acceptOrder('o-1');

      await expectLater(
        call,
        throwsA(
          isA<ServerException>()
              .having((e) => e.code, 'code', cashLimitErrorCode)
              .having((e) => e.message, 'message', message),
        ),
      );
    });
  });

  group('WalletDisplay', () {
    test('balance headline names who owes whom', () {
      expect(WalletDisplay.balanceHeadline(250), 'Garuda owes you ₹250.00');
      expect(WalletDisplay.balanceHeadline(-1500), 'You owe Garuda ₹1,500.00');
      expect(WalletDisplay.balanceHeadline(0), "You're all settled");
      expect(WalletDisplay.balanceExplainer(-1), isNotNull);
      expect(WalletDisplay.balanceExplainer(1), isNull);
    });

    test('entry titles follow the kind', () {
      final titles = _wallet.recent.map(WalletDisplay.entryTitle).toList();
      expect(titles, [
        'Cash collected · Order #GRD-12',
        'Order #GRD-12 · Trip pay',
        'Paid to you · UTR998877',
      ]);
      WalletEntryModel e(String kind, {String? note}) =>
          WalletEntryModel.fromJson(_entry(9, kind, '10', note: note));
      expect(WalletDisplay.entryTitle(e('cash_deposit')), 'Cash deposited');
      expect(
        WalletDisplay.entryTitle(e('adjustment', note: 'Fuel bonus')),
        'Adjustment · Fuel bonus',
      );
      expect(WalletDisplay.entryTitle(e('adjustment')), 'Adjustment');
    });

    test('signed amounts and statement status', () {
      expect(WalletDisplay.signedAmount(40), '+₹40.00');
      expect(WalletDisplay.signedAmount(-540), '−₹540.00');
      final s = _wallet.statements.single;
      expect(WalletDisplay.weekEnding(s), 'Week ending 20 Dec 2026');
      expect(WalletDisplay.statementStatus(s), startsWith('Paid on '));
      expect(WalletDisplay.statementStatus(s), endsWith(' · UTR998877'));
    });

    test('the cash bar only shows while holding cash under a limit', () {
      expect(WalletDisplay.cashLimitFraction(_wallet), 0.75);
      expect(WalletDisplay.atCashLimit(_wallet), isFalse);
      final over = WalletModel.fromJson({..._walletJson, 'balance': '-2500'});
      expect(WalletDisplay.cashLimitFraction(over), 1);
      expect(WalletDisplay.atCashLimit(over), isTrue);
      final owed = WalletModel.fromJson({..._walletJson, 'balance': '300'});
      expect(WalletDisplay.cashLimitFraction(owed), isNull);
      final noLimit = WalletModel.fromJson({
        ..._walletJson,
        'cash_limit': null,
      });
      expect(WalletDisplay.cashLimitFraction(noLimit), isNull);
    });
  });

  group('Wallet screen', () {
    Future<void> pump(
      WidgetTester tester,
      Size size,
      WalletModel wallet,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: RoutePaths.wallet,
        routes: [
          GoRoute(
            path: RoutePaths.wallet,
            builder: (_, _) => const WalletScreen(),
          ),
          GoRoute(
            path: RoutePaths.statementPattern,
            builder: (_, state) =>
                StatementDetailScreen(statementId: state.pathParameters['id']!),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            walletProvider.overrideWith((ref) => Stream.value(wallet)),
            statementProvider.overrideWith(
              (ref, id) async => PayoutStatementModel.fromJson({
                ...(_walletJson['statements'] as List).single
                    as Map<String, dynamic>,
                'entries': [
                  _entry(2, 'rider_earning', '320.00', orderNumber: 'GRD-12'),
                ],
              }),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final size in const [Size(360, 640), Size(1280, 800)]) {
      testWidgets('lays out a negative balance at ${size.width.toInt()}', (
        tester,
      ) async {
        await pump(tester, size, _wallet);

        expect(tester.takeException(), isNull);
        expect(find.text('You owe Garuda ₹1,500.00'), findsOneWidget);
        expect(find.byKey(const Key('wallet-cash-bar')), findsOneWidget);
        expect(
          find.text('Deposit cash with Garuda to keep taking cash orders.'),
          findsOneWidget,
        );
        expect(find.text('Week ending 20 Dec 2026'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Paid to you · UTR998877'),
          200,
        );
        expect(find.text('−₹540.00'), findsOneWidget);
        expect(find.text('+₹40.00'), findsOneWidget);
      });
    }

    testWidgets('a positive balance has no cash bar', (tester) async {
      await pump(
        tester,
        const Size(360, 640),
        WalletModel.fromJson({
          ..._walletJson,
          'balance': '320.00',
          'recent': [],
          'statements': [],
        }),
      );

      expect(find.text('Garuda owes you ₹320.00'), findsOneWidget);
      expect(find.byKey(const Key('wallet-cash-bar')), findsNothing);
      expect(find.text('No statements yet'), findsOneWidget);
    });

    testWidgets('a statement opens its entries', (tester) async {
      await pump(tester, const Size(360, 640), _wallet);
      await tester.tap(find.text('Week ending 20 Dec 2026'));
      await tester.pumpAndSettle();

      expect(find.text('Statement'), findsOneWidget);
      expect(find.text('Order #GRD-12 · Trip pay'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the cash limit dialog shows the server message', (tester) async {
    const message =
        "You're holding ₹2000.00 in cash. Deposit it with Garuda before taking another cash order.";
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showCashLimitDialog(
              context,
              const Failure(message, code: 'cash_limit'),
            ),
            child: const Text('accept'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('accept'));
    await tester.pumpAndSettle();

    expect(find.text('Cash limit reached'), findsOneWidget);
    expect(find.text(message), findsOneWidget);
    expect(find.text('Open Wallet'), findsOneWidget);
  });

  group('UPI ID form', () {
    Future<_FakePartnerApi> pump(WidgetTester tester) async {
      final api = _FakePartnerApi();
      final container = ProviderContainer(
        overrides: [
          partnerRemoteDataSourceProvider.overrideWithValue(api),
          myPartnerProfileProvider.overrideWith(_Profile.new),
        ],
      );
      addTearDown(container.dispose);
      await container.read(myPartnerProfileProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: SingleChildScrollView(child: UpiIdForm()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return api;
    }

    testWidgets('starts with the saved ID and rejects a bad one', (
      tester,
    ) async {
      final api = await pump(tester);
      expect(find.text('karthik@okaxis'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('upi-id-field')),
        'not-a-upi',
      );
      await tester.tap(find.text('Save UPI ID'));
      await tester.pumpAndSettle();

      expect(find.text('For example: name@okaxis'), findsOneWidget);
      expect(api.saved, isEmpty);
    });

    testWidgets('saves a new ID, and an empty field removes it', (
      tester,
    ) async {
      final api = await pump(tester);

      await tester.enterText(
        find.byKey(const Key('upi-id-field')),
        'karthik.r@ybl',
      );
      await tester.tap(find.text('Save UPI ID'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('upi-id-field')), '');
      await tester.tap(find.text('Save UPI ID'));
      await tester.pumpAndSettle();

      expect(api.saved, ['karthik.r@ybl', null]);
      expect(find.text('UPI ID removed'), findsOneWidget);
    });
  });
}
