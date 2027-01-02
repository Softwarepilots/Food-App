import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/features/earnings/presentation/widgets/incentive_home_widgets.dart';
import 'package:garuda_delivery/features/earnings/presentation/widgets/incentive_widgets.dart';
import 'package:garuda_delivery/features/home/presentation/widgets/home_dashboard_widgets.dart';
import 'package:garuda_delivery/features/home/presentation/widgets/home_header.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';

Future<void> _pump(WidgetTester tester, Size size, Widget child) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pump();
}

HomeHeader _header(PartnerStatus status, ValueChanged<bool> onChanged) =>
    HomeHeader(
      name: 'Ravi Kumar',
      status: status,
      isUpdating: false,
      onStatusChanged: onChanged,
      unreadCount: 3,
      onNotifications: () {},
      onSupport: () {},
      onProfile: () {},
    );

void main() {
  for (final size in const [Size(412, 915), Size(360, 640)]) {
    testWidgets('Home header and rate card lay out at $size', (tester) async {
      await _pump(
        tester,
        size,
        ListView(
          children: [
            _header(PartnerStatus.online, (_) {}),
            const DailyGuaranteeCard(),
            TodayEarningsCard(earned: 150, failure: null, onViewDetails: () {}),
            HomeRateCardSection(
              earnedToday: 150,
              completedToday: 3,
              onOpenRateCard: () {},
              onOpenConditions: () {},
            ),
            const ImportantConditionsList(),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('RK'), findsOneWidget);
      expect(find.text('Your Order Earnings'), findsOneWidget);
    });
  }

  testWidgets('the pill flips the status, and is locked on a delivery', (
    tester,
  ) async {
    bool? asked;
    await _pump(
      tester,
      const Size(412, 915),
      _header(PartnerStatus.offline, (v) => asked = v),
    );
    await tester.tap(find.text('Offline'));
    expect(asked, isTrue);

    asked = null;
    await _pump(
      tester,
      const Size(412, 915),
      _header(PartnerStatus.onDelivery, (v) => asked = v),
    );
    await tester.tap(find.byType(StatusPill));
    expect(asked, isNull);
  });

  testWidgets('tiers reached today show a tick, the rest a lock', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(2000, 400),
      const DailyIncentiveStrip(completedToday: 3),
    );
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.lock_rounded), findsNWidgets(7));
  });
}
