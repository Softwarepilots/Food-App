import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/features/users/data/datasources/admin_users_remote_datasource.dart';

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

AdminUsersRemoteDataSource _datasource(_FakeAdapter adapter) =>
    AdminUsersRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );

const _user = {
  'id': 'u1',
  'full_name': 'Ravi',
  'email': 'owner@x.in',
  'phone_number': '+919800000001',
  'role': 'restaurant_owner',
  'is_active': true,
  'created_at': '2026-11-29T10:00:00Z',
};

void main() {
  test('getUsers sends only the filters that are set and reads meta', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': [_user],
      'meta': {
        'count': 41,
        'next': 'http://test/api/v1/auth/admin/users/?page=2',
        'previous': null,
      },
    });

    final page = await _datasource(
      adapter,
    ).getUsers(role: 'restaurant_owner', search: '  ');

    final sent = adapter.requests.single;
    expect(sent.method, 'GET');
    expect(sent.path, '/auth/admin/users/');
    expect(sent.queryParameters, {'role': 'restaurant_owner'});
    expect(page.items.single.fullName, 'Ravi');
    expect(page.meta.count, 41);
    expect(page.meta.hasMore, isTrue);
  });

  test('setActive patches is_active and parses the user', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {..._user, 'is_active': false},
    });

    final user = await _datasource(adapter).setActive('u1', false);

    final sent = adapter.requests.single;
    expect(sent.method, 'PATCH');
    expect(sent.path, '/auth/admin/users/u1/status/');
    expect(sent.data, {'is_active': false});
    expect(user.isActive, isFalse);
  });

  test('deactivating the last admin surfaces the 409', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'conflict',
        'message': 'Cannot deactivate the last active admin',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).setActive('u1', false),
      throwsA(isA<ServerException>().having((e) => e.code, 'code', 'conflict')),
    );
  });
}
