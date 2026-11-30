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
  test('login posts email + password and unwraps the envelope', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user': {
          'id': 'u1',
          'email': 'owner@x.in',
          'phone_number': '+919800000001',
          'full_name': 'Ravi',
          'role': 'restaurant_owner',
        },
        'access': 'acc',
        'refresh': 'ref',
      },
    });

    final result = await _datasource(
      adapter,
    ).login(email: ' owner@x.in ', password: 'secret123');

    expect(adapter.requests.single.path, '/auth/login/');
    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.data, {
      'email': 'owner@x.in',
      'password': 'secret123',
      'role': 'restaurant_owner',
    });
    expect(result.user.isRestaurantOwner, isTrue);
    expect(result.accessToken, 'acc');
    expect(result.refreshToken, 'ref');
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
        _datasource(adapter).login(email: 'owner@x.in', password: 'nope'),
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

  test('register posts the owner fields with role restaurant_owner', () async {
    final adapter = _FakeAdapter(201, {
      'success': true,
      'data': {
        'user': {
          'id': 'u2',
          'email': 'new@x.in',
          'phone_number': '+919800000002',
          'full_name': 'Meena',
          'role': 'restaurant_owner',
        },
        'access': 'acc2',
        'refresh': 'ref2',
      },
    });

    final result = await _datasource(adapter).register(
      email: ' new@x.in ',
      phoneNumber: ' +919800000002 ',
      fullName: ' Meena ',
      password: 'longpassword',
    );

    expect(adapter.requests.single.path, '/auth/register/');
    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.data, {
      'email': 'new@x.in',
      'phone_number': '+919800000002',
      'full_name': 'Meena',
      'password': 'longpassword',
      'role': 'restaurant_owner',
    });
    expect(result.user.isRestaurantOwner, isTrue);
    expect(result.refreshToken, 'ref2');
  });

  test('register duplicate email/phone maps to field errors', () async {
    final adapter = _FakeAdapter(400, {
      'success': false,
      'error': {
        'code': 'validation_error',
        'message': 'Email or phone number already in use.',
        'details': {
          'email': ['Already in use.'],
          'phone_number': ['Already in use.'],
        },
      },
    });

    await expectLater(
      _datasource(adapter).register(
        email: 'a@x.in',
        phoneNumber: '+919800000001',
        fullName: 'A',
        password: 'longpassword',
      ),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.fieldErrors.keys,
          'fields',
          containsAll(['email', 'phone_number']),
        ),
      ),
    );
  });

  test('validation errors keep field details for the form', () async {
    final adapter = _FakeAdapter(400, {
      'success': false,
      'error': {
        'code': 'validation_error',
        'message': 'value is not a valid email address',
        'details': {
          'email': ['value is not a valid email address'],
        },
      },
    });

    await expectLater(
      _datasource(adapter).login(email: 'bad', password: 'x'),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.fieldErrors.keys,
          'fields',
          contains('email'),
        ),
      ),
    );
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
