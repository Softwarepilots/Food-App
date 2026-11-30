import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/gigs/data/datasources/shift_remote_datasource.dart';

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

ShiftRemoteDataSource _datasource(_FakeAdapter adapter) =>
    ShiftRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

Map<String, dynamic> _shift({bool mine = false, int booked = 7}) => {
  'id': 's-1',
  'date': '2026-12-01',
  'start_time': '11:00:00',
  'end_time': '13:00:00',
  'rate_min_per_hour': '80.00',
  'rate_max_per_hour': '120.00',
  'is_peak': true,
  'capacity': 10,
  'booked_count': booked,
  'is_full': false,
  'is_booked_by_me': mine,
};

void main() {
  test('getUpcomingShifts reads P1 with the date and times combined', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_shift()],
      'meta': {'count': 1, 'next': null, 'previous': null},
    });

    final result = await _datasource(adapter).getUpcomingShifts();

    expect(adapter.requests.single.path, '/delivery/shifts/');
    final s = result.items.single;
    expect(s.startsAt, DateTime(2026, 12, 1, 11));
    expect(s.endsAt, DateTime(2026, 12, 1, 13));
    expect(s.rateMaxPerHour, 120.0);
    expect(s.spotsLeft, 3);
  });

  test('getMyShifts, bookShift and cancelShift hit P2-P4', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_shift(mine: true, booked: 8)],
    });
    final ds = _datasource(adapter);

    final mine = await ds.getMyShifts();
    expect(mine.items.single.isBookedByMe, isTrue);

    final bookAdapter = _FakeAdapter(200, {
      'success': true,
      'data': _shift(mine: true, booked: 8),
    });
    final booked = await _datasource(bookAdapter).bookShift('s-1');
    final cancelAdapter = _FakeAdapter(200, {
      'success': true,
      'data': _shift(),
    });
    final cancelled = await _datasource(cancelAdapter).cancelShift('s-1');

    expect(adapter.requests.single.path, '/delivery/shifts/mine/');
    expect(
      [bookAdapter.requests.single.method, bookAdapter.requests.single.path],
      ['POST', '/delivery/shifts/s-1/book/'],
    );
    expect(cancelAdapter.requests.single.path, '/delivery/shifts/s-1/cancel/');
    expect(booked.bookedCount, 8);
    expect(cancelled.isBookedByMe, isFalse);
  });

  test('a full gig (409) is a ServerException', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {'code': 'conflict', 'message': 'This gig is full.'},
    });

    expect(
      _datasource(adapter).bookShift('s-1'),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          'This gig is full.',
        ),
      ),
    );
  });
}
