import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/features/earnings/data/models/earnings_model.dart';
import 'package:garuda_partner/features/earnings/presentation/widgets/earnings_display.dart';

void main() {
  group('EarningsModel.fromJson (#98)', () {
    test('parses decimal strings, counts and the 7-day trend', () {
      final model = EarningsModel.fromJson({
        'period': 'week',
        'total': '2565.00',
        'sales': '2850.00',
        'commission': '285.00',
        'completed_orders': 15,
        'previous_total': '2290.18',
        'change_percent': 12,
        'daily': [
          {'date': '2026-12-17', 'amount': '0.00', 'orders': 0},
          {'date': '2026-12-23', 'amount': 410.5, 'orders': 3},
        ],
      });

      expect(model.period, 'week');
      expect(model.total, 2565.0);
      expect(model.sales, 2850.0);
      expect(model.commission, 285.0);
      expect(model.completedOrders, 15);
      expect(model.changePercent, 12.0);
      expect(model.daily, hasLength(2));
      expect(model.daily.last.date, DateTime(2026, 12, 23));
      expect(model.daily.last.amount, 410.5);
      expect(model.daily.last.orders, 3);
    });

    test(
      'a null change_percent (previous period earned nothing) stays null',
      () {
        final model = EarningsModel.fromJson({
          'total': '0',
          'sales': '0',
          'commission': '0',
          'completed_orders': 0,
          'previous_total': '0',
          'change_percent': null,
          'daily': <dynamic>[],
        });
        expect(model.changePercent, isNull);
        expect(EarningsDisplay.changeLabel(model.changePercent), isNull);
      },
    );
  });

  group('EarningsDisplay', () {
    test('change label and direction', () {
      expect(EarningsDisplay.changeLabel(12), '12%');
      expect(EarningsDisplay.changeLabel(-4.25), '4.3%');
      expect(EarningsDisplay.isDrop(-4.25), isTrue);
      expect(EarningsDisplay.isDrop(0), isFalse);
    });

    test('bar fractions never divide by zero', () {
      expect(EarningsDisplay.barFractions([0, 0, 0]), [0, 0, 0]);
      expect(EarningsDisplay.barFractions([50, 100]), [0.5, 1.0]);
    });
  });
}
