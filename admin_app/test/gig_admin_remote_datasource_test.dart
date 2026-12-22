import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/features/gigs/data/datasources/gig_admin_remote_datasource.dart';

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

GigAdminRemoteDataSource _datasource(_FakeAdapter adapter) =>
    GigAdminRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _gig = {
  'id': 's1',
  'date': '2026-12-22',
  'start_time': '11:00:00',
  'end_time': '13:00:00',
  'rate_min_per_hour': '80.00',
  'rate_max_per_hour': '120.00',
  'is_peak': true,
  'capacity': 5,
  'booked_count': 2,
};

void main() {
  test('getGigs reads #73 with wall-clock times', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_gig],
    });

    final gig = (await _datasource(adapter).getGigs()).single;

    expect(adapter.requests.single.path, '/delivery/admin/shifts/');
    expect(gig.startsAt, DateTime(2026, 12, 22, 11));
    expect(gig.endsAt, DateTime(2026, 12, 22, 13));
    expect(gig.rateMax, 120);
    expect(gig.bookedCount, 2);
  });

  test(
    'a duplicate gig (409) is a ServerException with the server message',
    () async {
      final adapter = _FakeAdapter(409, {
        'success': false,
        'error': {
          'code': 'conflict',
          'message': 'A gig already starts at that time on that day.',
          'details': {},
        },
      });

      await expectLater(
        _datasource(adapter).create({'capacity': 1}),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('already starts'),
          ),
        ),
      );
      expect(adapter.requests.single.method, 'POST');
    },
  );
}
