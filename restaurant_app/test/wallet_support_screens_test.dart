import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/constants/app_constants.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/core/theme/app_theme.dart';
import 'package:garuda_partner/features/earnings/data/models/earnings_model.dart';
import 'package:garuda_partner/features/earnings/presentation/providers/earnings_provider.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/restaurant_provider.dart';
import 'package:garuda_partner/features/support/presentation/screens/help_center_screen.dart';
import 'package:garuda_partner/features/support/presentation/screens/support_screen.dart';
import 'package:garuda_partner/features/wallet/data/datasources/wallet_remote_datasource.dart';
import 'package:garuda_partner/features/wallet/data/models/bank_account_model.dart';
import 'package:garuda_partner/features/wallet/data/models/payout_entry_model.dart';
import 'package:garuda_partner/features/wallet/data/models/wallet_model.dart';
import 'package:garuda_partner/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:garuda_partner/features/wallet/presentation/screens/bank_account_screen.dart';
import 'package:garuda_partner/features/wallet/presentation/screens/statement_detail_screen.dart';
import 'package:garuda_partner/features/wallet/presentation/screens/wallet_screen.dart';
import 'package:garuda_partner/features/wallet/presentation/widgets/payout_entry_tile.dart';

const _restaurant = RestaurantModel(
  id: 'r-1',
  name: 'Hotel Sri Murugan',
  coverImageUrl: '',
  addressLine: 'No.12 Gandhi Nagar',
  city: 'Karaikal',
  averageRating: 4.5,
  totalReviews: 120,
  isActive: true,
  isAcceptingOrders: true,
  approvalStatus: 'approved',
  displayStatus: 'open',
);

class _MyRestaurant extends MyRestaurantNotifier {
  @override
  Future<RestaurantModel?> build() async => _restaurant;
}

const _month = EarningsModel(
  period: 'month',
  total: 2580,
  sales: 3000,
  commission: 420,
  completedOrders: 12,
  previousTotal: 0,
  changePercent: null,
  daily: [],
);

final _wallet = WalletModel(
  balance: 432.5,
  appOwesYou: 432.5,
  youOweApp: 0,
  recent: [
    WalletEntryModel(
      id: 3,
      kind: 'payout',
      amount: -1250,
      note: 'UTR998877',
      createdAt: DateTime.utc(2026, 12, 22, 9),
    ),
    const WalletEntryModel(
      id: 2,
      kind: 'earning',
      amount: 357,
      orderId: 'o-1',
      orderNumber: 'GRD-12',
    ),
    const WalletEntryModel(
      id: 1,
      kind: 'adjustment',
      amount: -20,
      note: 'Refund for missing item',
    ),
  ],
  statements: [
    PayoutStatementModel(
      id: 's-2',
      weekEnding: DateTime(2026, 12, 20),
      amount: 1250,
      paidAt: DateTime.utc(2026, 12, 22, 9),
      reference: 'UTR998877',
    ),
    PayoutStatementModel(
      id: 's-1',
      weekEnding: DateTime(2026, 12, 13),
      amount: 800,
    ),
  ],
);

/// No account saved; every save is refused with a field error on the IFSC.
class _FakeWallet extends WalletRemoteDataSource {
  _FakeWallet({WalletModel? wallet}) : _walletModel = wallet, super(Dio());

  final WalletModel? _walletModel;
  String? upi;
  int saves = 0;
  final List<String?> upiSaves = [];

  @override
  Future<BankAccountModel?> getBankAccount(String restaurantId) async => null;

  @override
  Future<WalletModel> getWallet(String restaurantId) async =>
      _walletModel ?? _wallet;

  @override
  Future<PayoutStatementModel> getStatement(String statementId) async =>
      PayoutStatementModel(
        id: statementId,
        weekEnding: DateTime(2026, 12, 20),
        amount: 337,
        paidAt: DateTime.utc(2026, 12, 22, 9),
        reference: 'UTR998877',
        entries: const [
          WalletEntryModel(
            id: 2,
            kind: 'earning',
            amount: 357,
            orderNumber: 'GRD-12',
          ),
          WalletEntryModel(
            id: 1,
            kind: 'adjustment',
            amount: -20,
            note: 'Refund for missing item',
          ),
        ],
      );

  @override
  Future<String?> getUpiId(String restaurantId) async => upi;

  @override
  Future<String?> saveUpiId(String restaurantId, String? upiId) async {
    upiSaves.add(upiId);
    if (upiId == 'taken@bank') {
      throw const ValidationException(
        'Please check the highlighted fields.',
        fieldErrors: {
          'upi_id': ['Enter a valid UPI ID.'],
        },
      );
    }
    upi = upiId;
    return upi;
  }

  @override
  Future<BankAccountModel> saveBankAccount(
    String restaurantId,
    BankAccountInput input,
  ) async {
    saves++;
    throw const ValidationException(
      'Please check the highlighted fields.',
      fieldErrors: {
        'ifsc_code': ['Unknown IFSC code.'],
      },
    );
  }
}

void main() {
  test(
    'support URIs: WhatsApp gets digits only, the dialer the full number',
    () {
      final digits = AppConstants.supportPhone.replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      expect(SupportScreen.whatsAppUri().toString(), 'https://wa.me/$digits');
      expect(SupportScreen.whatsAppUri().path, isNot(contains('+')));
      expect(SupportScreen.callUri().scheme, 'tel');
      expect(SupportScreen.callUri().path, AppConstants.supportPhone);
    },
  );

  testWidgets('Support shows the help copy and both contact buttons', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SupportScreen()));

    expect(find.text("We're here to help!"), findsOneWidget);
    expect(find.text('Get quick support for your restaurant.'), findsOneWidget);
    expect(find.text('Chat with Us'), findsOneWidget);
    expect(find.text('Call Support'), findsOneWidget);
  });

  testWidgets('Help Center lists its pages and opens a static guide', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HelpCenterScreen()));

    for (final row in [
      'FAQs',
      'How to Manage Orders',
      'Menu Guidelines',
      'Contact Us',
      'About Garuda',
    ]) {
      expect(find.text(row), findsOneWidget, reason: row);
    }
    await tester.tap(find.text('How to Manage Orders'));
    await tester.pumpAndSettle();
    expect(find.text('Order steps'), findsOneWidget);
  });

  Widget walletApp(_FakeWallet wallet, Widget home) => ProviderScope(
    overrides: [
      myRestaurantProvider.overrideWith(_MyRestaurant.new),
      earningsProvider.overrideWith((ref, period) => Stream.value(_month)),
      walletRemoteDataSourceProvider.overrideWithValue(wallet),
    ],
    child: MaterialApp(theme: AppTheme.light, home: home),
  );

  testWidgets(
    'Wallet shows what Garuda owes, statements, recent activity and Add bank account',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(walletApp(_FakeWallet(), const WalletScreen()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Garuda owes you'), findsOneWidget);
      expect(find.text('₹432.50'), findsOneWidget);
      expect(
        find.text('Paid every Monday for the previous week'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('wallet-month-payout')), findsOneWidget);
      expect(find.text('Bank & UPI'), findsOneWidget);
      expect(find.text('Add bank account or UPI ID'), findsOneWidget);
      expect(find.text('Order earnings'), findsWidgets);

      expect(find.text('Week ending 20 Dec 2026'), findsOneWidget);
      expect(find.text('Paid on 22 Dec 2026 · UTR998877'), findsOneWidget);
      expect(find.text('Unpaid'), findsOneWidget);

      expect(find.text('Order #GRD-12'), findsOneWidget);
      expect(find.text('+ ₹357.00'), findsOneWidget);
      expect(find.text('Paid to you · UTR998877'), findsOneWidget);
      expect(find.text('− ₹1,250.00'), findsOneWidget);
      expect(find.text('Adjustment · Refund for missing item'), findsOneWidget);
      expect(find.text('− ₹20.00'), findsOneWidget);
    },
  );

  testWidgets('a negative balance reads "You owe Garuda"', (tester) async {
    await tester.pumpWidget(
      walletApp(
        _FakeWallet(
          wallet: const WalletModel(
            balance: -150,
            appOwesYou: 0,
            youOweApp: 150,
          ),
        ),
        const WalletScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('You owe Garuda'), findsOneWidget);
    expect(find.text('₹150.00'), findsOneWidget);
    expect(find.text('Garuda owes you'), findsNothing);
    expect(find.textContaining('Your first statement'), findsOneWidget);
  });

  testWidgets('Statement detail shows paid status, reference and its entries', (
    tester,
  ) async {
    await tester.pumpWidget(
      walletApp(_FakeWallet(), const StatementDetailScreen(statementId: 's-2')),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Week ending 20 Dec 2026'), findsOneWidget);
    expect(find.text('₹337.00'), findsOneWidget);
    expect(find.text('Paid on 22 Dec 2026 · UTR998877'), findsOneWidget);
    expect(find.text('Order #GRD-12'), findsOneWidget);
    expect(find.text('Adjustment · Refund for missing item'), findsOneWidget);
  });

  testWidgets('UPI ID: checked locally, server field error, then saved', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final wallet = _FakeWallet();

    await tester.pumpWidget(walletApp(wallet, const BankAccountScreen()));
    await tester.pumpAndSettle();
    expect(find.text('UPI ID (optional)'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('upi-id')), 'not-a-upi');
    await tester.tap(find.text('Save UPI ID'));
    await tester.pumpAndSettle();
    expect(find.text('For example: name@okaxis'), findsOneWidget);
    expect(wallet.upiSaves, isEmpty);

    await tester.enterText(find.byKey(const Key('upi-id')), 'taken@bank');
    await tester.tap(find.text('Save UPI ID'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid UPI ID.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('upi-id')), 'murugan@okaxis');
    await tester.tap(find.text('Save UPI ID'));
    await tester.pumpAndSettle();
    expect(wallet.upiSaves.last, 'murugan@okaxis');
    expect(find.byKey(const Key('upi-saved')), findsOneWidget);
    expect(find.text('murugan@okaxis'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(wallet.upiSaves.last, isNull);
    expect(find.byKey(const Key('upi-id')), findsOneWidget);
  });

  testWidgets(
    'Bank form checks locally first, then shows the server field error',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 3600);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final wallet = _FakeWallet();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            myRestaurantProvider.overrideWith(_MyRestaurant.new),
            walletRemoteDataSourceProvider.overrideWithValue(wallet),
          ],
          child: const MaterialApp(home: BankAccountScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('bank-holder')), 'Murugan S');
      await tester.enterText(
        find.byKey(const Key('bank-account')),
        '123456789012',
      );
      await tester.enterText(
        find.byKey(const Key('bank-account-again')),
        '123456789000',
      );
      await tester.enterText(find.byKey(const Key('bank-ifsc')), 'SBIN0001234');
      await tester.tap(find.text('Save bank account'));
      await tester.pumpAndSettle();
      expect(find.text("The account numbers don't match"), findsOneWidget);
      expect(wallet.saves, 0);

      await tester.enterText(
        find.byKey(const Key('bank-account-again')),
        '123456789012',
      );
      await tester.tap(find.text('Save bank account'));
      await tester.pumpAndSettle();
      expect(wallet.saves, 1);
      expect(find.text('Unknown IFSC code.'), findsOneWidget);
    },
  );

  testWidgets(
    'a ledger row shows GST on commission only when the order has it',
    (tester) async {
      Future<void> show(PayoutEntryModel entry) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PayoutEntryTile(entry: entry)),
        ),
      );

      await show(
        const PayoutEntryModel(
          orderId: 'o-3',
          orderNumber: 'GAR10300',
          deliveredAt: null,
          sales: 300,
          commission: 34.22,
          commissionGst: 5.22,
          restaurantDiscount: 30,
          payout: 255.78,
        ),
      );
      expect(find.textContaining('GST on commission'), findsOneWidget);
      expect(find.textContaining('Offer'), findsOneWidget);

      await show(
        const PayoutEntryModel(
          orderId: 'o-1',
          orderNumber: 'GAR10001',
          deliveredAt: null,
          sales: 420,
          commission: 63,
          payout: 357,
        ),
      );
      expect(find.textContaining('GST on commission'), findsNothing);
      expect(find.textContaining('Offer'), findsNothing);
    },
  );
}
