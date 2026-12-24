import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/theme/app_theme.dart';
import 'package:garuda_partner/features/dashboard/presentation/widgets/home_hero.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';

RestaurantModel _restaurant({
  bool accepting = true,
  String approval = 'approved',
}) => RestaurantModel(
  id: 'r-1',
  name: 'Hotel Sri Murugan Family Restaurant',
  coverImageUrl: '',
  addressLine: 'No.12 Gandhi Nagar',
  city: 'Karaikal',
  averageRating: 4.5,
  totalReviews: 120,
  isActive: true,
  isAcceptingOrders: accepting,
  approvalStatus: approval,
  displayStatus: approval == 'approved' ? 'open' : 'Pending approval',
);

void main() {
  Future<void> pump(
    WidgetTester tester,
    RestaurantModel r, {
    double width = 390,
    int unread = 3,
    ValueChanged<bool>? onChanged,
    ValueChanged<HomeHeroMenu>? onMenu,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              HomeHero(
                restaurant: r,
                unreadCount: unread,
                isToggling: false,
                onAcceptingChanged: onChanged ?? (_) {},
                onNotifications: () {},
                onMenu: onMenu ?? (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final width in [320.0, 390.0, 430.0, 600.0]) {
    testWidgets('lays out without overflow at ${width.toInt()} px', (
      tester,
    ) async {
      await pump(tester, _restaurant(), width: width);
      expect(tester.takeException(), isNull);
      expect(find.text('Welcome Back!'), findsOneWidget);
      expect(find.text('Hotel Sri Murugan Family Restaurant'), findsOneWidget);
      expect(find.text('Karaikal'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });
  }

  testWidgets('tapping Active closes the restaurant, Offline opens it', (
    tester,
  ) async {
    final calls = <bool>[];
    await pump(tester, _restaurant(), onChanged: calls.add);
    await tester.tap(find.text('Active'));
    await pump(tester, _restaurant(accepting: false), onChanged: calls.add);
    await tester.tap(find.text('Offline'));
    expect(calls, [false, true]);
  });

  testWidgets('a restaurant awaiting approval cannot be switched', (
    tester,
  ) async {
    final calls = <bool>[];
    await pump(tester, _restaurant(approval: 'pending'), onChanged: calls.add);
    expect(find.text('Pending approval'), findsOneWidget);
    await tester.tap(find.text('Pending approval'));
    expect(calls, isEmpty);
  });

  testWidgets('the photo menu opens Restaurant details and Settings', (
    tester,
  ) async {
    final picked = <HomeHeroMenu>[];
    await pump(tester, _restaurant(), onMenu: picked.add, unread: 0);
    expect(find.text('0'), findsNothing);
    await tester.tap(find.byTooltip('Restaurant menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(picked, [HomeHeroMenu.settings]);
  });
}
