import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/utils/formatters.dart';
import 'package:garuda_partner/features/dashboard/presentation/widgets/home_hero.dart';
import 'package:garuda_partner/features/restaurant/data/datasources/restaurant_remote_datasource.dart';
import 'package:garuda_partner/features/restaurant/data/models/restaurant_model.dart';
import 'package:garuda_partner/features/restaurant/data/models/schedule_model.dart';
import 'package:garuda_partner/features/restaurant/presentation/providers/restaurant_provider.dart';
import 'package:garuda_partner/features/restaurant/presentation/screens/additional_options_screen.dart';
import 'package:garuda_partner/features/restaurant/presentation/screens/business_hours_screen.dart';

const _restaurantJson = {
  'id': 'r-1',
  'name': 'Spice Garden',
  'cover_image_url': null,
  'address_line': '4 Market St',
  'city': 'Karaikal',
  'average_rating': '0.00',
  'total_reviews': 0,
  'is_active': true,
  'is_accepting_orders': true,
  'approval_status': 'approved',
  'display_status': 'open',
};

Map<String, dynamic> _slot(int i, String name, String o, String c, bool on) => {
  'slot': i,
  'name': name,
  'opening_time': '$o:00',
  'closing_time': '$c:00',
  'is_enabled': on,
};

final _scheduleJson = {
  'uses_slots': false,
  'open_days': [0, 1, 2, 3, 4, 5, 6],
  'slots': [
    _slot(0, 'Breakfast', '07:00', '11:00', true),
    _slot(1, 'Lunch', '11:30', '15:30', true),
    _slot(2, 'Evening', '15:30', '19:00', true),
    _slot(3, 'Dinner', '19:00', '23:00', true),
  ],
};

/// Answers by method + path and records every request.
class _RoutingAdapter implements HttpClientAdapter {
  final Map<String, Map<String, dynamic>> replies;
  final List<RequestOptions> requests = [];

  _RoutingAdapter(this.replies);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body =
        replies['${options.method} ${options.path}'] ??
        {
          'success': false,
          'error': {'code': 'not_found', 'message': 'Not found.'},
        };
    return ResponseBody.fromString(
      jsonEncode(body),
      body['success'] == true ? 200 : 404,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

RestaurantRemoteDataSource _ds(_RoutingAdapter a) => RestaurantRemoteDataSource(
  Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = a,
);

Map<String, dynamic> _ok(Object data) => {'success': true, 'data': data};

class _Restaurant extends MyRestaurantNotifier {
  final RestaurantModel value;

  _Restaurant(this.value);

  @override
  FutureOr<RestaurantModel?> build() => value;
}

void main() {
  test(
    'schedule: parsed without seconds, saved with open days sorted',
    () async {
      final adapter = _RoutingAdapter({
        'GET /restaurants/r-1/schedule/': _ok(_scheduleJson),
        'PUT /restaurants/r-1/schedule/': _ok({
          ..._scheduleJson,
          'uses_slots': true,
        }),
      });
      final ds = _ds(adapter);

      final s = await ds.getSchedule('r-1');
      expect(s.usesSlots, isFalse);
      expect(s.slots.first.openingTime, '07:00');
      expect(s.slots.last.name, 'Dinner');

      final edited = s.copyWith(
        openDays: {6, 0, 3},
        slots: [
          ...s.slots.take(3),
          s.slots[3].copyWith(closingTime: '00:00'),
        ],
      );
      final saved = await ds.saveSchedule('r-1', edited);
      expect(saved.usesSlots, isTrue);
      final sent = adapter.requests.last.data as Map<String, dynamic>;
      expect(sent['open_days'], [0, 3, 6]);
      expect((sent['slots'] as List).last, {
        'slot': 3,
        'opening_time': '19:00:00',
        'closing_time': '00:00:00',
        'is_enabled': true,
      });
      expect(edited.slots[3].isValidSpan, isTrue); // 00:00 = midnight
      expect(s.slots[0].copyWith(closingTime: '06:00').isValidSpan, isFalse);
    },
  );

  test('special days and pause send only what they change', () async {
    final adapter = _RoutingAdapter({
      'PUT /restaurants/r-1/special-days/2027-01-14/': _ok({
        'day': '2027-01-14',
        'is_closed': true,
        'opening_time': null,
        'closing_time': null,
        'note': 'Pongal',
      }),
      'DELETE /restaurants/r-1/special-days/2027-01-14/': _ok({
        'deleted': true,
      }),
      'PATCH /restaurants/r-1/pause/': _ok({
        ..._restaurantJson,
        'display_status': 'closed',
        'busy_until': '2027-01-02T10:30:00Z',
      }),
    });
    final ds = _ds(adapter);

    final day = await ds.saveSpecialDay(
      'r-1',
      SpecialDayModel(
        day: DateTime(2027, 1, 14),
        isClosed: true,
        note: ' Pongal ',
      ),
    );
    expect(day.note, 'Pongal');
    expect(adapter.requests.last.data, {'is_closed': true, 'note': 'Pongal'});
    await ds.deleteSpecialDay('r-1', DateTime(2027, 1, 14));
    expect(adapter.requests.last.method, 'DELETE');

    final r = await ds.setPause(
      'r-1',
      fields: {'busy_minutes'},
      busyMinutes: 30,
    );
    expect(adapter.requests.last.data, {'busy_minutes': 30});
    expect(r.busyUntil, DateTime.utc(2027, 1, 2, 10, 30).toLocal());
    await ds.setPause('r-1', fields: {'closed_until'});
    expect(adapter.requests.last.data, {'closed_until': null});
  });

  test('12-hour clock', () {
    expect(Formatters.clock12('07:00'), '07:00 AM');
    expect(Formatters.clock12('19:30'), '07:30 PM');
    expect(Formatters.clock12('00:00'), '12:00 AM');
    expect(Formatters.clock12('12:00'), '12:00 PM');
  });

  Future<_RoutingAdapter> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    RestaurantModel? r,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final adapter = _RoutingAdapter({
      'GET /restaurants/r-1/schedule/': _ok(_scheduleJson),
      'PUT /restaurants/r-1/schedule/': _ok({
        ..._scheduleJson,
        'uses_slots': true,
      }),
      'GET /restaurants/mine/': _ok([_restaurantJson]),
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          restaurantRemoteDataSourceProvider.overrideWithValue(_ds(adapter)),
          myRestaurantProvider.overrideWith(
            () => _Restaurant(r ?? RestaurantModel.fromJson(_restaurantJson)),
          ),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
    return adapter;
  }

  testWidgets('Business Hours: switch a slot off, a day off, and save', (
    tester,
  ) async {
    final adapter = await pumpScreen(
      tester,
      const BusinessHoursScreen(restaurantId: 'r-1'),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('07:00 AM'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('slot-0')),
        matching: find.byType(Switch),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('open-day-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-day-6')));
    await tester.pump();
    expect(
      tester.widget<FilterChip>(find.byKey(const Key('open-day-6'))).selected,
      isFalse,
    );
    await tester.ensureVisible(find.text('Save Business Hours'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Business Hours'));
    await tester.pumpAndSettle();

    final put = adapter.requests.firstWhere((r) => r.method == 'PUT');
    final sent = put.data as Map<String, dynamic>;
    expect(sent['open_days'], [0, 1, 2, 3, 4, 5]);
    expect(((sent['slots'] as List).first as Map)['is_enabled'], isFalse);
    expect(find.text('Business hours saved'), findsOneWidget);
  });

  testWidgets('Additional Options lays out, with Busy Mode shown as on', (
    tester,
  ) async {
    final busy = RestaurantModel.fromJson({
      ..._restaurantJson,
      'display_status': 'closed',
      'busy_until': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 20))
          .toIso8601String(),
    });
    await pumpScreen(
      tester,
      const AdditionalOptionsScreen(restaurantId: 'r-1'),
      r: busy,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Holiday Schedule'), findsOneWidget);
    expect(find.textContaining('No new orders until'), findsOneWidget);
    final sw = tester.widget<Switch>(find.byKey(const Key('option-busy')));
    expect(sw.value, isTrue);
    expect(
      tester.widget<Switch>(find.byKey(const Key('option-closure'))).value,
      isFalse,
    );
  });

  testWidgets('Home pill says Busy during Busy Mode', (tester) async {
    final busy = RestaurantModel.fromJson({
      ..._restaurantJson,
      'display_status': 'closed',
      'busy_until': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 20))
          .toIso8601String(),
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatusPill(
            restaurant: busy,
            isToggling: false,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Busy'), findsOneWidget);
    expect(find.text('Outside hours'), findsNothing);
  });
}
