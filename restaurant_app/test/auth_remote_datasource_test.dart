import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/features/auth/data/datasources/auth_remote_datasource.dart';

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

AuthRemoteDataSource _datasource(_FakeAdapter adapter) => AuthRemoteDataSource(
  Dio(BaseOptions(baseUrl: 'http://test/api/v1'))..httpClientAdapter = adapter,
);

void main() {
  test('login (#66) sends the Firebase token and role, and no name', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user': {'id': 'u-1', 'role': 'restaurant_owner', 'phone_number': '+919840012345', 'full_name': 'Ravi'},
        'access': 'a',
        'refresh': 'r',
      },
    });

    final result = await _datasource(adapter).firebaseLogin(idToken: 'fb-token');

    expect(adapter.requests.single.path, '/auth/firebase/');
    expect(adapter.requests.single.data, {'id_token': 'fb-token', 'role': 'restaurant_owner'});
    expect(result.user.isRestaurantOwner, isTrue);
    expect(result.accessToken, 'a');
  });

  test('register (#66) also sends the trimmed owner name, the gender and the accepted terms', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user': {'id': 'u-1', 'role': 'restaurant_owner', 'gender': 'male'},
        'access': 'a',
        'refresh': 'r',
      },
    });

    final result = await _datasource(adapter).firebaseLogin(
      idToken: 'fb-token',
      fullName: ' Ravi K ',
      gender: 'male',
      termsVersion: '1.0',
    );

    expect(adapter.requests.single.data, {
      'id_token': 'fb-token',
      'role': 'restaurant_owner',
      'full_name': 'Ravi K',
      'gender': 'male',
      'terms_version': '1.0',
    });
    expect(result.user.gender, 'male');
  });

  test('a number with no Partner account (404) is a not_found error', () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {'code': 'not_found', 'message': 'No Garuda Partner account for this number.', 'details': {}},
    });

    expect(
      () => _datasource(adapter).firebaseLogin(idToken: 'fb-token'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'not_found')),
    );
  });

  test('getCurrentUser reads #7 /auth/me/ (session restore)', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {'id': 'u-1', 'role': 'restaurant_owner', 'phone_number': '+919840012345', 'full_name': 'Ravi'},
    });

    final user = await _datasource(adapter).getCurrentUser();

    expect(adapter.requests.single.path, '/auth/me/');
    expect(user.fullName, 'Ravi');
  });

  test('logout posts this device\'s refresh token', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': null});

    await _datasource(adapter).logout('refresh-1');

    final sent = adapter.requests.single;
    expect(sent.method, 'POST');
    expect(sent.path, '/auth/logout/');
    expect(sent.data, {'refresh': 'refresh-1'});
  });
}
