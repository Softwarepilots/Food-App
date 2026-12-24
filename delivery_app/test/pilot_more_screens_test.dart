import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/theme/app_colors.dart';
import 'package:garuda_delivery/features/earnings/data/models/earnings_model.dart';
import 'package:garuda_delivery/features/earnings/presentation/widgets/earnings_display.dart';
import 'package:garuda_delivery/features/earnings/presentation/widgets/earnings_summary_card.dart';
import 'package:garuda_delivery/features/notifications/presentation/widgets/notification_visual.dart';
import 'package:garuda_delivery/features/profile/presentation/widgets/profile_header.dart';
import 'package:garuda_delivery/features/settings/presentation/providers/pilot_settings_provider.dart';
import 'package:garuda_delivery/features/settings/presentation/screens/settings_screen.dart';
import 'package:garuda_delivery/features/support/presentation/screens/support_screen.dart';

/// Records toggles instead of writing secure storage.
class _RecordingSettings extends PilotSettingsNotifier {
  static final List<String> calls = [];

  @override
  Future<PilotSettings> build() async =>
      const PilotSettings(autoOnline: false, notificationSound: true);

  @override
  Future<void> setAutoOnline(bool value) async {
    calls.add('autoOnline=$value');
    state = AsyncData(state.value!.copyWith(autoOnline: value));
  }

  @override
  Future<void> setNotificationSound(bool value) async {
    calls.add('sound=$value');
    state = AsyncData(state.value!.copyWith(notificationSound: value));
  }
}

EarningsModel _earnings({double? change}) => EarningsModel(
  period: 'today',
  total: 850,
  deliveries: 18,
  deliveryFees: 850,
  incentives: 0,
  tips: 0,
  previousTotal: 760,
  changePercent: change,
  daily: const [],
);

void main() {
  group('EarningsDisplay', () {
    test('weekday labels come from the dates', () {
      // 21 Dec 2026 is a Monday.
      final week = [for (var i = 0; i < 7; i++) DateTime(2026, 12, 21 + i)];
      expect(week.map(EarningsDisplay.weekdayLabel).toList(), [
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
        'Sat',
        'Sun',
      ]);
    });

    test('change label hides null and shows the size of a drop', () {
      expect(EarningsDisplay.changeLabel(null), isNull);
      expect(EarningsDisplay.changeLabel(12), '12%');
      expect(EarningsDisplay.changeLabel(12.4), '12%');
      expect(EarningsDisplay.changeLabel(-5.5), '5.5%');
      expect(EarningsDisplay.isDrop(-5.5), isTrue);
      expect(EarningsDisplay.isDrop(0), isFalse);
      expect(EarningsDisplay.isDrop(null), isFalse);
    });

    test(
      'bar fractions are relative to the best day and safe for an empty week',
      () {
        expect(EarningsDisplay.barFractions([0, 50, 100]), [0, 0.5, 1]);
        expect(EarningsDisplay.barFractions([0, 0]), [0, 0]);
      },
    );
  });

  group('EarningsSummaryCard', () {
    Future<void> pump(WidgetTester tester, double? change) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EarningsSummaryCard(earnings: _earnings(change: change)),
        ),
      ),
    );

    testWidgets('shows an up arrow for growth', (tester) async {
      await pump(tester, 12);
      expect(find.text('12%'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    });

    testWidgets('shows a red down arrow for a drop', (tester) async {
      await pump(tester, -8);
      final icon = tester.widget<Icon>(
        find.byIcon(Icons.arrow_downward_rounded),
      );
      expect(icon.color, AppColors.error);
    });

    testWidgets('hides the change when there is nothing to compare with', (
      tester,
    ) async {
      await pump(tester, null);
      expect(find.byKey(const Key('earnings-change')), findsNothing);
      expect(find.text('18'), findsOneWidget);
    });

    testWidgets('shows #93 delivery_fees as Trip pay', (tester) async {
      await pump(tester, null);
      expect(find.text('Trip pay'), findsOneWidget);
      expect(find.text('Delivery fee'), findsNothing);
    });
  });

  test('notification types map to their icons, unknown types to a default', () {
    expect(
      NotificationVisual.forType('order_available').icon,
      Icons.notifications_active_rounded,
    );
    expect(
      NotificationVisual.forType('delivery_completed').icon,
      Icons.check_circle_rounded,
    );
    expect(
      NotificationVisual.forType('account_verified').icon,
      Icons.card_giftcard_rounded,
    );
    expect(NotificationVisual.forType('welcome').icon, Icons.favorite_rounded);
    expect(
      NotificationVisual.forType('something_new').icon,
      Icons.info_rounded,
    );
  });

  test('profile initials', () {
    expect(ProfileHeader.initials('Muthu H'), 'MH');
    expect(ProfileHeader.initials('  priya  '), 'P');
    expect(ProfileHeader.initials(''), '?');
  });

  test('support links use the support number', () {
    expect(
      SupportScreen.whatsAppUri().toString(),
      'https://wa.me/914412345678',
    );
    expect(SupportScreen.callUri().toString(), 'tel:+914412345678');
    expect(
      SupportScreen.ticketUri().toString(),
      'sms:+914412345678?body=Ticket%3A%20',
    );
  });

  testWidgets('settings switches call the notifier', (tester) async {
    _RecordingSettings.calls.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [pilotSettingsProvider.overrideWith(_RecordingSettings.new)],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings-auto-online')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-notification-sound')));
    await tester.pumpAndSettle();

    expect(_RecordingSettings.calls, ['autoOnline=true', 'sound=false']);
    expect(
      tester
          .widget<Switch>(find.byKey(const Key('settings-auto-online')))
          .value,
      isTrue,
    );
  });
}
