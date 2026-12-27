import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/analytics/data/models/analytics_model.dart';
import 'package:garuda_partner/features/analytics/presentation/providers/analytics_provider.dart';
import 'package:garuda_partner/features/dashboard/data/models/dashboard_model.dart';
import 'package:garuda_partner/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:garuda_partner/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:garuda_partner/features/earnings/data/models/earnings_model.dart';
import 'package:garuda_partner/features/earnings/presentation/providers/earnings_provider.dart';
import 'package:garuda_partner/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:garuda_partner/features/orders/data/models/order_model.dart';
import 'package:garuda_partner/features/orders/presentation/providers/order_list_provider.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/restaurant_provider.dart';
import 'package:garuda_partner/features/settings/data/datasources/partner_settings_local_datasource.dart';
import 'package:garuda_partner/features/settings/presentation/providers/partner_settings_provider.dart';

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

OrderModel _order(String id, OrderStatus status) => OrderModel(
  id: id,
  orderNumber: 'GD$id',
  items: const [
    OrderItemModel(foodName: 'Masala Dosa', quantity: 1, lineTotal: 120),
  ],
  customerName: 'Ramesh Kumar',
  customerPhone: '',
  deliveryAddressText: 'No.12 Gandhi Nagar, Karaikal',
  status: status,
  paymentStatus: 'pending',
  paymentMethod: 'cod',
  totalAmount: 320,
  notes: 'Less spicy please',
  createdAt: DateTime(2026, 12, 23, 9, 20),
);

class _MyRestaurant extends MyRestaurantNotifier {
  @override
  Future<RestaurantModel?> build() async => _restaurant;
}

class _Dashboard extends DashboardNotifier {
  @override
  Future<DashboardModel?> build() async => const DashboardModel(
    restaurantName: 'Hotel Sri Murugan',
    displayStatus: 'open',
    todayOrdersCount: 15,
    pendingOrdersCount: 2,
    completedOrdersCount: 12,
    cancellationRatePercent: 0,
    rating: 4.5,
  );
}

class _Unread extends UnreadCountNotifier {
  @override
  int build() => 2;
}

/// The order list without the API or its poll timer; [emit] stands in for a poll.
class _Orders extends OrderListNotifier {
  @override
  OrderListState build() => OrderListState(
    orders: [
      _order('1', OrderStatus.preparing),
      _order('2', OrderStatus.outForDelivery),
    ],
  );

  @override
  Future<void> refresh() async {}

  void emit(List<OrderModel> orders) => state = OrderListState(orders: orders);
}

/// Settings without the keychain; Auto Accept Orders off, so new orders pop as requests.
class _Settings extends PartnerSettingsLocalDataSource {
  @override
  Future<bool> get newOrderSound async => true;

  @override
  Future<bool> get autoAcceptOrders async => false;
}

void main() {
  testWidgets(
    'Home shows stats, trends and recent orders, then pops a new order as a request',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 3600);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          myRestaurantProvider.overrideWith(_MyRestaurant.new),
          dashboardProvider.overrideWith(_Dashboard.new),
          unreadNotificationsCountProvider.overrideWith(_Unread.new),
          orderListProvider.overrideWith(_Orders.new),
          partnerSettingsLocalDataSourceProvider.overrideWithValue(_Settings()),
          // Yesterday 10 delivered / ₹2,000, today 12 / ₹2,500: +20% and +25%.
          analyticsProvider.overrideWith(
            (ref, range) => Stream.value(AnalyticsModel(
              range: range.apiValue,
              totalOrders: 22,
              previousTotalOrders: 0,
              ordersChangePercent: null,
              earnings: 4500,
              previousEarnings: 0,
              earningsChangePercent: null,
              buckets: [
                AnalyticsBucketModel(
                  startDate: DateTime(2026, 12, 22),
                  orders: 10,
                  earnings: 2000,
                ),
                AnalyticsBucketModel(
                  startDate: DateTime(2026, 12, 23),
                  orders: 12,
                  earnings: 2500,
                ),
              ],
            )),
          ),
          earningsProvider.overrideWith(
            (ref, period) => Stream.value(const EarningsModel(
              period: 'today',
              total: 2850,
              sales: 3000,
              commission: 150,
              completedOrders: 12,
              previousTotal: 0,
              changePercent: null,
              daily: [],
            )),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hotel Sri Murugan'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('15'), findsOneWidget); // today's orders (#33)
      expect(
        find.text('20%'),
        findsOneWidget,
      ); // delivered orders vs yesterday (#102)
      expect(
        find.textContaining('2,850'),
        findsOneWidget,
      ); // earnings today (#98)
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('4.5'), findsOneWidget); // rating (#33)
      expect(find.text('Recent Orders'), findsOneWidget);
      expect(find.text('Order #GD1'), findsOneWidget);
      expect(find.text('Preparing'), findsOneWidget);
      expect(find.text('On the way'), findsOneWidget);
      expect(find.text('Explore Growth Tools'), findsOneWidget);
      expect(find.text('2'), findsOneWidget); // bell badge
      expect(find.text('New Order!'), findsNothing);

      // A poll brings a new placed order: it pops once as the New Order Request.
      (container.read(orderListProvider.notifier) as _Orders).emit([
        _order('3', OrderStatus.placed),
        _order('1', OrderStatus.preparing),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('New Order!'), findsOneWidget);
      // Full screen: Home's Recent Orders (where #GD3 also appears) is covered.
      expect(find.text('Order #GD3'), findsOneWidget);
      expect(find.text('Less spicy please'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);

      await tester.tap(find.text('Decide later'));
      await tester.pumpAndSettle();
      expect(find.text('New Order!'), findsNothing);

      // The same order on the next poll doesn't pop again.
      (container.read(orderListProvider.notifier) as _Orders).emit([
        _order('3', OrderStatus.placed),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('New Order!'), findsNothing);
    },
  );
}
