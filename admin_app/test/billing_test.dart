import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/core/theme/app_theme.dart';
import 'package:garuda_admin/features/billing/data/datasources/billing_admin_remote_datasource.dart';
import 'package:garuda_admin/features/billing/data/models/billing_settings_model.dart';
import 'package:garuda_admin/features/billing/presentation/providers/billing_settings_provider.dart';
import 'package:garuda_admin/features/billing/presentation/screens/billing_settings_screen.dart';
import 'package:garuda_admin/features/orders/data/models/admin_order_model.dart';
import 'package:garuda_admin/features/restaurants/data/datasources/restaurant_admin_remote_datasource.dart';

/// Answers every request with one canned response and records what was sent.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_FakeAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
      ..httpClientAdapter = adapter;

const _settingsJson = {
  'minimum_order': '149.00',
  'food_gst_percent': '5.00',
  'service_gst_percent': '18.00',
  'rider_base_pay': '20.00',
  'rider_base_distance_km': '2.0',
  'rider_per_km': '6.00',
  'rider_cash_limit': '2000.00',
  'slabs': [
    {'max_distance_km': '2.0', 'fee': '25.00'},
    {'max_distance_km': '4.0', 'fee': '35.00'},
  ],
  'updated_at': '2026-12-24T10:00:00Z',
};

Map<String, List<String>> _validate({
  double? minimumOrder = 149,
  double? foodGst = 5,
  double? riderCashLimit = 2000,
  List<(double?, double?)> slabs = const [(2, 25), (4, 35)],
}) => BillingSettingsModel.validate(
  minimumOrder: minimumOrder,
  foodGstPercent: foodGst,
  serviceGstPercent: 18,
  riderBasePay: 20,
  riderBaseDistanceKm: 2,
  riderPerKm: 6,
  riderCashLimit: riderCashLimit,
  slabs: slabs,
);

class _FakeBillingApi extends BillingAdminRemoteDataSource {
  _FakeBillingApi() : super(Dio());

  final List<BillingSettingsModel> saved = [];

  @override
  Future<BillingSettingsModel> getSettings() async =>
      BillingSettingsModel.fromJson(_settingsJson);

  @override
  Future<BillingSettingsModel> saveSettings(
    BillingSettingsModel settings,
  ) async {
    saved.add(settings);
    return settings;
  }
}

void main() {
  group('billing datasource', () {
    test('#108 reads the rates and slabs', () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': _settingsJson,
      });
      final settings = await BillingAdminRemoteDataSource(
        _dio(adapter),
      ).getSettings();

      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.path, '/billing/admin/settings/');
      expect(settings.minimumOrder, 149);
      expect(settings.riderBaseDistanceKm, 2);
      expect(settings.riderCashLimit, 2000);
      expect(settings.slabs, const [
        DeliverySlabModel(maxDistanceKm: 2, fee: 25),
        DeliverySlabModel(maxDistanceKm: 4, fee: 35),
      ]);
      expect(settings.updatedAt, DateTime.utc(2026, 12, 24, 10));
    });

    test('#109 PUTs the whole form without updated_at', () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': _settingsJson,
      });
      await BillingAdminRemoteDataSource(
        _dio(adapter),
      ).saveSettings(BillingSettingsModel.fromJson(_settingsJson));

      final sent = adapter.requests.single;
      expect(sent.method, 'PUT');
      expect(sent.path, '/billing/admin/settings/');
      final body = sent.data as Map<String, dynamic>;
      expect(body.containsKey('updated_at'), isFalse);
      expect(body['minimum_order'], 149);
      expect(body['rider_cash_limit'], 2000);
      expect(body['slabs'], [
        {'max_distance_km': 2.0, 'fee': 25.0, 'rider_pay': null},
        {'max_distance_km': 4.0, 'fee': 35.0, 'rider_pay': null},
      ]);
      expect(
        [
          body['platform_fee'],
          body['small_order_fee'],
          body['small_order_below'],
        ],
        [0.0, 0.0, 0.0],
      );
    });

    test('#109 400 keeps details.slabs as field errors', () async {
      final adapter = _FakeAdapter(400, {
        'success': false,
        'error': {
          'code': 'validation_error',
          'message': 'Slab distances must increase.',
          'details': {
            'slabs': ['Slab distances must increase.'],
          },
        },
      });

      await expectLater(
        BillingAdminRemoteDataSource(
          _dio(adapter),
        ).saveSettings(BillingSettingsModel.fromJson(_settingsJson)),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.fieldErrors['slabs'],
            'slabs',
            ['Slab distances must increase.'],
          ),
        ),
      );
    });
  });

  group('client-side validation', () {
    test('valid form has no errors', () => expect(_validate(), isEmpty));

    test('ranges', () {
      final errors = _validate(minimumOrder: 6000, foodGst: null);
      expect(errors.keys, containsAll(['minimum_order', 'food_gst_percent']));
    });

    test('rider cash limit 0-50,000', () {
      expect(_validate(riderCashLimit: 0), isEmpty);
      expect(_validate(riderCashLimit: 50001)['rider_cash_limit'], isNotNull);
      expect(_validate(riderCashLimit: -1)['rider_cash_limit'], isNotNull);
      expect(_validate(riderCashLimit: null)['rider_cash_limit'], isNotNull);
    });

    test('slab count 1-20', () {
      expect(_validate(slabs: const [])['slabs'], isNotNull);
      List<(double, double)> rows(int n) => [
        for (var i = 1; i <= n; i++) (i.toDouble(), i.toDouble()),
      ];
      expect(_validate(slabs: rows(11)), isEmpty); // the 0018 rate sheet has 11
      expect(_validate(slabs: rows(21))['slabs'], isNotNull);
    });

    test('rate card: fees in range, Pilot pay blank or >= 0', () {
      Map<String, List<String>> check({
        double? platform = 5,
        double? small = 10,
        double? below = 149,
        List<double?> pays = const [22, null],
      }) => BillingSettingsModel.validate(
        minimumOrder: 0,
        foodGstPercent: 5,
        serviceGstPercent: 18,
        riderBasePay: 20,
        riderBaseDistanceKm: 2,
        riderPerKm: 6,
        riderCashLimit: 2000,
        slabs: const [(2, 20), (3, 25)],
        platformFee: platform,
        smallOrderFee: small,
        smallOrderBelow: below,
        riderPays: pays,
      );
      expect(check(), isEmpty);
      expect(check(platform: 501)['platform_fee'], isNotNull);
      expect(check(small: null)['small_order_fee'], isNotNull);
      expect(check(below: 5001)['small_order_below'], isNotNull);
      expect(check(pays: const [22, -1])['slabs'], [
        'Row 2: Pilot pay must be ₹0 or more, or left blank.',
      ]);
    });

    test('distances strictly increase, fees never drop, 0.5-50 km', () {
      expect(_validate(slabs: const [(4, 25), (4, 35)])['slabs'], [
        'Row 2: distance must be more than the row above.',
      ]);
      expect(_validate(slabs: const [(2, 35), (4, 25)])['slabs'], [
        'Row 2: fee can\'t be less than the row above.',
      ]);
      expect(_validate(slabs: const [(0.4, 25)])['slabs'], isNotNull);
      expect(_validate(slabs: const [(51, 25)])['slabs'], isNotNull);
      expect(_validate(slabs: const [(2, -1)])['slabs'], isNotNull);
      expect(_validate(slabs: const [(2, 25), (4, 25)]), isEmpty);
    });
  });

  testWidgets('screen loads, adds a slab, blocks a bad one, saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _FakeBillingApi();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billingAdminRemoteDataSourceProvider.overrideWithValue(api),
        ],
        // The real theme: its buttons' infinite minimum width once broke this page's layout.
        child: MaterialApp(
          theme: AppTheme.light,
          home: const BillingSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Billing & Rates'), findsOneWidget);
    expect(
      find.text(
        'Customer fees include 18% GST. Pilot pay is what the Pilot earns for a trip in that slab '
        '(blank = the rider pay formula above). Customers beyond the last slab can\'t order.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('slab-km-1')), findsOneWidget);

    // A third slab nearer than the second is refused before any request.
    await tester.tap(find.text('Add slab'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('slab-km-2')), '3');
    await tester.enterText(find.byKey(const ValueKey('slab-fee-2')), '49');
    await tester.enterText(find.byKey(const ValueKey('slab-pay-2')), '40');
    await tester.tap(find.text('Save rates'));
    await tester.pump();
    expect(
      find.text('Row 3: distance must be more than the row above.'),
      findsOneWidget,
    );
    expect(api.saved, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('slab-km-2')), '6');
    await tester.tap(find.text('Save rates'));
    await tester.pumpAndSettle();
    expect(
      api.saved.single.slabs.last,
      const DeliverySlabModel(maxDistanceKm: 6, fee: 49, riderPay: 40),
    );
    expect(
      api.saved.single.slabs.first.riderPay,
      isNull,
    ); // blank = the formula
    expect(find.text('Rates saved.'), findsOneWidget);
    expect(api.saved.single.riderCashLimit, 2000);
  });

  test('#63 sends packing_charge only when given and reads it back', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'id': 'r-1',
        'name': 'Hotel Saravana',
        'approval_status': 'approved',
        'commission_rate_percent': '12.00',
        'packing_charge': '10.00',
      },
    });
    final api = RestaurantAdminRemoteDataSource(_dio(adapter));

    final row = await api.setCommission('r-1', 12, packingCharge: 10);
    expect(adapter.requests.last.path, '/restaurants/r-1/commission/');
    expect(adapter.requests.last.data, {
      'commission_rate_percent': 12.0,
      'packing_charge': 10.0,
    });
    expect(row.packingCharge, 10);

    await api.setCommission('r-1', 12);
    expect(adapter.requests.last.data, {'commission_rate_percent': 12.0});
  });

  test('admin order reads the bill and settlement figures', () {
    final order = AdminOrderModel.fromJson({
      'id': 'o-1',
      'order_number': 'GRD-1',
      'status': 'delivered',
      'subtotal': '300.00',
      'packing_charge': '20.00',
      'round_off': '0.50',
      'total_amount': '330.00',
      'restaurant_payout': '255.78',
      'commission_amount': '28.70',
      'commission_gst': '5.17',
      'rider_pay': '20.00',
      'bill': {
        'distance_km': '2.0',
        'item_total': '300.00',
        'packing_charge': '20.00',
        'restaurant_discount': '30.00',
        'food_taxable': '290.00',
        'food_gst': '14.50',
        'food_cgst': '7.25',
        'food_sgst': '7.25',
        'food_gst_percent': '5.00',
        'delivery_fee_total': '25.00',
        'delivery_fee': '21.19',
        'delivery_gst': '3.81',
        'delivery_cgst': '1.90',
        'delivery_sgst': '1.91',
        'service_gst_percent': '18.00',
        'platform_discount': '0.00',
        'coupon_code': null,
        'total': '329.50',
        'round_off': '0.50',
        'payable': '330.00',
      },
      'created_at': '2026-12-24T10:00:00Z',
    });

    expect(order.bill!.payable, 330);
    expect(order.bill!.deliveryFeeTotal, 25);
    expect(order.packingCharge, 20);
    expect(order.roundOff, 0.5);
    expect(order.restaurantPayout, 255.78);
    expect(order.riderPay, 20);
    expect(order.hasSettlement, isTrue);

    final old = AdminOrderModel.fromJson({
      'id': 'o-2',
      'created_at': '2026-11-01T10:00:00Z',
    });
    expect(old.bill, isNull);
    expect(old.hasSettlement, isFalse);
    expect(old.packingCharge, 0);
  });
}
