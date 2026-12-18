import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_admin/core/error/app_exception.dart';
import 'package:garuda_admin/features/auth/data/datasources/auth_remote_datasource.dart';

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

const _admin = {
  'id': 'u1',
  'email': 'admin@garuda.app',
  'phone_number': '+919800000009',
  'full_name': 'Admin',
  'role': 'admin',
};

void main() {
  test('login posts email + password and unwraps the envelope', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {'user': _admin, 'access': 'acc', 'refresh': 'ref'},
    });

    final result = await _datasource(
      adapter,
    ).login(email: ' admin@garuda.app ', password: 'secret123');

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/auth/login/');
    expect(adapter.requests.single.data, {
      'email': 'admin@garuda.app',
      'password': 'secret123',
      'role': 'admin',
    });
    expect(result.user.isAdmin, isTrue);
    expect(result.accessToken, 'acc');
    expect(result.refreshToken, 'ref');
  });

  test('a non-admin account gets the 403 message and no tokens', () async {
    final adapter = _FakeAdapter(403, {
      'success': false,
      'error': {
        'code': 'permission_denied',
        'message': 'This account does not have access to this app.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).login(email: 'o@x.in', password: 'p'),
      throwsA(
        isA<ServerException>()
            .having((e) => e.statusCode, 'statusCode', 403)
            .having(
              (e) => e.message,
              'message',
              'This account does not have access to this app.',
            ),
      ),
    );
  });

  test(
    'wrong password surfaces the server message as UnauthorizedException',
    () async {
      final adapter = _FakeAdapter(401, {
        'success': false,
        'error': {
          'code': 'not_authenticated',
          'message': 'Invalid email or password.',
          'details': {},
        },
      });

      await expectLater(
        _datasource(adapter).login(email: 'admin@garuda.app', password: 'nope'),
        throwsA(
          isA<UnauthorizedException>().having(
            (e) => e.message,
            'message',
            'Invalid email or password.',
          ),
        ),
      );
    },
  );

  test('getCurrentUser reads /auth/me/', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': _admin});

    final user = await _datasource(adapter).getCurrentUser();

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/auth/me/');
    expect(user.isAdmin, isTrue);
  });

  test("logout posts this device's refresh token", () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': null});

    await _datasource(adapter).logout('ref');

    expect(adapter.requests.single.path, '/auth/logout/');
    expect(adapter.requests.single.data, {'refresh': 'ref'});
  });
}
