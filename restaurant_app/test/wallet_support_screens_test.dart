import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/constants/app_constants.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/earnings/data/models/earnings_model.dart';
import 'package:garuda_partner/features/earnings/presentation/providers/earnings_provider.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/restaurant_provider.dart';
import 'package:garuda_partner/features/support/presentation/screens/help_center_screen.dart';
import 'package:garuda_partner/features/support/presentation/screens/support_screen.dart';
import 'package:garuda_partner/features/wallet/data/datasources/wallet_remote_datasource.dart';
import 'package:garuda_partner/features/wallet/data/models/bank_account_model.dart';
import 'package:garuda_partner/features/wallet/presentation/providers/wallet_provider.dart';
import 'package:garuda_partner/features/wallet/presentation/screens/bank_account_screen.dart';
import 'package:garuda_partner/features/wallet/presentation/screens/wallet_screen.dart';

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

/// No account saved; every save is refused with a field error on the IFSC.
class _FakeWallet extends WalletRemoteDataSource {
  _FakeWallet() : super(Dio());

  int saves = 0;

  @override
  Future<BankAccountModel?> getBankAccount(String restaurantId) async => null;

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

  testWidgets(
    "Wallet shows this month's payout, never a balance, and Add bank account",
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            myRestaurantProvider.overrideWith(_MyRestaurant.new),
            earningsProvider.overrideWith((ref, period) async => _month),
            walletRemoteDataSourceProvider.overrideWithValue(_FakeWallet()),
          ],
          child: const MaterialApp(home: WalletScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("This month's payout"), findsOneWidget);
      expect(find.byKey(const Key('wallet-month-payout')), findsOneWidget);
      expect(find.textContaining('Balance'), findsNothing);
      expect(find.text('Bank Details'), findsOneWidget);
      expect(find.text('Add bank account'), findsOneWidget);
      expect(find.text('Transactions'), findsOneWidget);
    },
  );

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
}
