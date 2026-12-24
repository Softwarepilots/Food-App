import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/theme/app_theme.dart';
import 'package:garuda_partner/features/analytics/data/models/analytics_model.dart';
import 'package:garuda_partner/features/dashboard/presentation/providers/home_trends_provider.dart';
import 'package:garuda_partner/features/dashboard/presentation/widgets/grow_business_banner.dart';
import 'package:garuda_partner/features/dashboard/presentation/widgets/home_sections.dart';
import 'package:garuda_partner/features/orders/data/models/order_model.dart';

OrderModel _order(String id, OrderStatus status) => OrderModel(
  id: id,
  orderNumber: 'GAR1025$id',
  items: const [
    OrderItemModel(foodName: 'Chicken Biryani', quantity: 2, lineTotal: 360),
  ],
  customerName: 'Ramesh Kumar',
  customerPhone: '',
  deliveryAddressText: 'Karaikal',
  status: status,
  paymentStatus: 'pending',
  paymentMethod: 'cod',
  totalAmount: 400,
  createdAt: DateTime.now().subtract(const Duration(minutes: 8)),
);

AnalyticsBucketModel _day(int d, int orders, double earnings) =>
    AnalyticsBucketModel(
      startDate: DateTime(2026, 12, d),
      orders: orders,
      earnings: earnings,
    );

void main() {
  group('HomeTrends', () {
    test('today against yesterday, up and down', () {
      final t = HomeTrends.fromBuckets([
        _day(22, 9, 100),
        _day(23, 10, 1000),
        _day(24, 5, 1500),
      ]);
      expect(t.ordersChangePercent, -50);
      expect(t.earningsChangePercent, 50);
    });

    test('no arrow when yesterday was zero or there is no yesterday', () {
      expect(
        HomeTrends.fromBuckets([_day(23, 0, 0), _day(24, 3, 300)]),
        const HomeTrends(),
      );
      expect(HomeTrends.fromBuckets([_day(24, 3, 300)]), const HomeTrends());
    });
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'Home sections fit at ${width.toInt()} px with the real theme',
      (tester) async {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        var grow = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  HomeStatsRow(
                    ordersToday: 48,
                    earningsToday: '₹12,480.00',
                    rating: 4.6,
                    ordersChange: 12,
                    earningsChange: -15,
                    onOrders: () {},
                    onEarnings: () {},
                  ),
                  RecentOrdersCard(
                    orders: [
                      _order('3', OrderStatus.preparing),
                      _order('2', OrderStatus.outForDelivery),
                      _order('1', OrderStatus.delivered),
                    ],
                    onViewAll: () {},
                    onOpen: (_) {},
                  ),
                  GrowBusinessBanner(onTap: () => grow++),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('12%'), findsOneWidget);
        expect(find.text('15%'), findsOneWidget);
        expect(find.text('2 items • 8m ago'), findsNWidgets(3));
        expect(find.text('Delivered'), findsOneWidget);
        await tester.tap(find.text('Explore Growth Tools'));
        expect(grow, 1);
      },
    );
  }

  testWidgets('Recent Orders says so when there are none', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: RecentOrdersCard(
            orders: const [],
            onViewAll: () {},
            onOpen: (_) {},
          ),
        ),
      ),
    );
    expect(find.textContaining('No orders yet'), findsOneWidget);
  });
}
