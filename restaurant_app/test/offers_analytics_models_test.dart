import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/failure.dart';
import 'package:garuda_partner/features/analytics/data/datasources/analytics_remote_datasource.dart';
import 'package:garuda_partner/features/analytics/data/models/analytics_model.dart';
import 'package:garuda_partner/features/analytics/presentation/widgets/analytics_display.dart';
import 'package:garuda_partner/features/offers/data/models/coupon_model.dart';
import 'package:garuda_partner/features/offers/presentation/providers/create_offer_provider.dart';
import 'package:garuda_partner/features/offers/presentation/widgets/coupon_card.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/settings/presentation/widgets/delivery_radius_sheet.dart';

Map<String, dynamic> couponJson({
  String type = 'percentage',
  Object value = '20.00',
  Object? max = '100.00',
  Object min = '299.00',
}) => {
  'id': 'c-1',
  'code': 'FLAT20',
  'description': null,
  'discount_type': type,
  'discount_value': value,
  'max_discount_amount': max,
  'min_order_value': min,
  'usage_limit': null,
  'times_used': 4,
  'valid_from': null,
  'valid_until': '2026-12-31T18:29:59Z',
  'is_active': true,
  'created_at': '2026-12-20T10:00:00Z',
  'restaurant_id': 'r-1',
};

void main() {
  group('CouponModel', () {
    test('parses #99 with decimal strings', () {
      final c = CouponModel.fromJson(couponJson());
      expect(c.discountType, DiscountType.percentage);
      expect(c.discountValue, 20);
      expect(c.maxDiscountAmount, 100);
      expect(c.minOrderValue, 299);
      expect(c.timesUsed, 4);
      expect(c.restaurantId, 'r-1');
      expect(c.validUntil, DateTime.utc(2026, 12, 31, 18, 29, 59));
      expect(c.isExpired(DateTime.utc(2027)), isTrue);
      expect(c.isExpired(DateTime.utc(2026, 12, 24)), isFalse);
    });

    test('headline and terms match the mock', () {
      final pct = CouponModel.fromJson(couponJson());
      expect(CouponDisplay.headline(pct), '20% OFF');
      expect(CouponDisplay.terms(pct), 'Min Order ₹299 · Up to ₹100');

      final flat = CouponModel.fromJson(
        couponJson(type: 'flat', value: '100.00', max: null, min: '0.00'),
      );
      expect(CouponDisplay.headline(flat), '₹100 OFF');
      expect(CouponDisplay.terms(flat), 'No minimum order');
    });
  });

  group('CouponDraft.toJson (#100)', () {
    test('sends 2-decimal strings and the end of the day in IST', () {
      final json = CouponDraft(
        code: 'FLAT30',
        discountType: DiscountType.percentage,
        discountValue: 30,
        maxDiscountAmount: 150,
        minOrderValue: 199,
        validUntilDate: DateTime(2026, 12, 31),
      ).toJson();
      expect(json, {
        'code': 'FLAT30',
        'discount_type': 'percentage',
        'discount_value': '30.00',
        'max_discount_amount': '150.00',
        'min_order_value': '199.00',
        'valid_until': '2026-12-31T23:59:59+05:30',
      });
    });

    test('a flat offer never sends a cap; no date means no end', () {
      final json = const CouponDraft(
        code: 'SAVE100',
        discountType: DiscountType.flat,
        discountValue: 100,
        maxDiscountAmount: 50,
      ).toJson();
      expect(json.containsKey('max_discount_amount'), isFalse);
      expect(json.containsKey('valid_until'), isFalse);
      expect(json['min_order_value'], '0.00');
    });
  });

  group('OfferFormRules', () {
    test('mirror the server checks', () {
      expect(OfferFormRules.code('FLAT30'), isNull);
      expect(OfferFormRules.code('ab'), isNotNull);
      expect(OfferFormRules.code('HAS SPACE'), isNotNull);
      expect(
        OfferFormRules.discountValue('120', DiscountType.percentage),
        isNotNull,
      );
      expect(OfferFormRules.discountValue('120', DiscountType.flat), isNull);
      expect(OfferFormRules.discountValue('0', DiscountType.flat), isNotNull);
      expect(OfferFormRules.optionalAmount(''), isNull);
      expect(OfferFormRules.optionalAmount('0'), isNotNull);
      expect(OfferFormRules.optionalAmount('0', allowZero: true), isNull);
    });

    test('reads the first server field error', () {
      const failure = Failure(
        'Please check the highlighted fields.',
        code: 'validation_error',
        fieldErrors: {
          'code': ['This code is already taken.'],
        },
      );
      expect(
        OfferFormRules.serverError(failure, 'code'),
        'This code is already taken.',
      );
      expect(OfferFormRules.serverError(failure, 'discount_value'), isNull);
      expect(OfferFormRules.serverError(null, 'code'), isNull);
    });
  });

  group('AnalyticsModel (#102)', () {
    test('parses totals, nullable changes and buckets', () {
      final a = AnalyticsModel.fromJson({
        'range': '7d',
        'total_orders': 248,
        'previous_total_orders': 194,
        'orders_change_percent': 27.84,
        'earnings': '62480.00',
        'previous_earnings': '47300.00',
        'earnings_change_percent': null,
        'buckets': [
          {'start_date': '2026-12-18', 'orders': 31, 'earnings': '7820.00'},
        ],
      });
      expect(a.totalOrders, 248);
      expect(a.ordersChangePercent, closeTo(27.84, 0.001));
      expect(a.earnings, 62480);
      expect(a.earningsChangePercent, isNull);
      expect(a.buckets.single.startDate, DateTime(2026, 12, 18));
      expect(a.buckets.single.earnings, 7820);
    });

    test(
      'axis labels: every day for 7 days, sparse otherwise, newest always',
      () {
        final mon = DateTime(2026, 12, 21);
        expect(
          AnalyticsDisplay.axisLabel(AnalyticsRange.week, mon, 0, 7),
          'Mon',
        );
        expect(
          AnalyticsDisplay.axisLabel(AnalyticsRange.month, mon, 29, 30),
          '21/12',
        );
        expect(
          AnalyticsDisplay.axisLabel(AnalyticsRange.month, mon, 28, 30),
          '',
        );
        expect(
          AnalyticsDisplay.axisLabel(AnalyticsRange.quarter, mon, 12, 13),
          '21 Dec',
        );
        expect(
          AnalyticsDisplay.axisLabel(AnalyticsRange.quarter, mon, 11, 13),
          '',
        );
      },
    );
  });

  group('Delivery radius', () {
    test(
      'RestaurantModel reads delivery_radius_km (number, string or null)',
      () {
        Map<String, dynamic> json(Object? km) => {
          'id': 'r-1',
          'name': 'Hotel',
          'delivery_radius_km': km,
          'avg_prep_time_minutes': 25,
        };
        expect(RestaurantModel.fromJson(json(7.5)).deliveryRadiusKm, 7.5);
        expect(RestaurantModel.fromJson(json('12.0')).deliveryRadiusKm, 12);
        expect(RestaurantModel.fromJson(json(null)).deliveryRadiusKm, isNull);
        expect(RestaurantModel.fromJson(json(null)).avgPrepTimeMinutes, 25);
      },
    );

    test('labels', () {
      expect(deliveryRadiusLabel(null), 'No limit');
      expect(deliveryRadiusLabel(5), '5 km');
      expect(deliveryRadiusLabel(7.5), '7.5 km');
    });
  });
}
