import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/features/earnings/data/datasources/earnings_remote_datasource.dart';
import 'package:garuda_delivery/features/earnings/data/incentive_rate_card.dart';
import 'package:garuda_delivery/features/earnings/data/models/earnings_model.dart';
import 'package:garuda_delivery/features/earnings/presentation/providers/earnings_provider.dart';
import 'package:garuda_delivery/features/earnings/presentation/screens/incentives_screen.dart';
import 'package:garuda_delivery/features/earnings/presentation/screens/offer_conditions_screen.dart';
import 'package:garuda_delivery/features/orders/data/models/order_model.dart';
import 'package:garuda_delivery/features/orders/presentation/providers/my_deliveries_provider.dart';

OrderModel _order(String id, String status) => OrderModel.fromJson({
  'id': id,
  'order_number': 'GRD-$id',
  'restaurant_name': 'Spice Garden',
  'items': const [],
  'delivery_address_text': '12 Beach Rd',
  'status': status,
  'total_amount': '100.00',
  'created_at': '2026-12-31T10:00:00Z',
});

EarningsModel _today({double total = 250, int deliveries = 3}) => EarningsModel(
  period: 'today',
  total: total,
  deliveries: deliveries,
  deliveryFees: total,
  incentives: 0,
  tips: 0,
  previousTotal: 0,
  changePercent: null,
  daily: const [],
);

Future<void> _pumpAt(WidgetTester tester, Size size, Widget screen) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        earningsProvider(
          EarningsPeriod.today,
        ).overrideWith((ref) => Stream.value(_today())),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('released orders (0017)', () {
    test(
      'an order waiting at the restaurant that the server dropped was released',
      () {
        final before = [
          _order('a', 'ready_for_pickup'),
          _order('b', 'out_for_delivery'),
        ];
        expect(
          releasedOrderIds(
            before: before,
            after: [_order('b', 'out_for_delivery')],
          ),
          {'a'},
        );
      },
    );

    test('picked-up, finished or still-listed orders are not', () {
      final before = [
        _order('a', 'ready_for_pickup'),
        _order('c', 'delivered'),
      ];
      expect(
        releasedOrderIds(
          before: before,
          after: [_order('a', 'ready_for_pickup')],
        ),
        isEmpty,
      );
      expect(releasedOrderIds(before: const [], after: const []), isEmpty);
    });
  });

  test('the incentive tier reached follows completed orders', () {
    expect(IncentiveRateCard.reached(0), isNull);
    expect(IncentiveRateCard.reached(3)!.incentive, 180);
    expect(IncentiveRateCard.reached(25)!.orders, 10);
  });

  for (final size in const [Size(412, 915), Size(360, 640)]) {
    testWidgets('Rate Card & Incentives lays out at $size', (tester) async {
      await _pumpAt(tester, size, const IncentivesScreen());
      expect(tester.takeException(), isNull);
      expect(find.text('Daily Minimum Guarantee'), findsWidgets);
      final tier = find.textContaining('Orders completed today: 3');
      await tester.scrollUntilVisible(tier, 300);
      expect(tier, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Offer Conditions lays out at $size', (tester) async {
      await _pumpAt(tester, size, const OfferConditionsScreen());
      expect(tester.takeException(), isNull);
      expect(find.text('Offer Conditions'), findsOneWidget);
    });
  }
}
