import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodapp_customer/core/error/app_exception.dart';
import 'package:foodapp_customer/features/auth/data/datasources/auth_remote_datasource.dart';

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
  test('getCurrentUser reads /auth/me/ and parses the customer', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'id': 'u-1',
        'phone_number': '+919876543210',
        'full_name': 'Priya',
        'email': null,
        'role': 'customer',
        'is_active': true,
        'is_phone_verified': true,
        'created_at': '2026-11-29T10:00:00Z',
      },
    });

    final user = await _datasource(adapter).getCurrentUser();

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/auth/me/');
    expect(user.fullName, 'Priya');
    expect(user.phoneNumber, '+919876543210');
    expect(user.role, 'customer');
  });

  test(
    'an invalid or expired session comes back as UnauthorizedException',
    () async {
      final adapter = _FakeAdapter(401, {
        'success': false,
        'error': {
          'code': 'not_authenticated',
          'message': 'Invalid access token.',
          'details': {},
        },
      });

      await expectLater(
        _datasource(adapter).getCurrentUser(),
        throwsA(isA<UnauthorizedException>()),
      );
    },
  );

  test('requestOtp posts the trimmed number and returns is_new_user', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {'is_new_user': true},
    });

    final isNew = await _datasource(adapter).requestOtp(' +919876543210 ');

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/auth/otp/request/');
    expect(adapter.requests.single.data, {'phone_number': '+919876543210'});
    expect(isNew, isTrue);
  });

  test("a partner's number comes back as a phone_number field error", () async {
    final adapter = _FakeAdapter(400, {
      'success': false,
      'error': {
        'code': 'validation_error',
        'message':
            'This number belongs to a partner account. Log in with email.',
        'details': {
          'phone_number': ['Registered to a partner account.'],
        },
      },
    });

    await expectLater(
      _datasource(adapter).requestOtp('+919800000001'),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.fieldErrors.containsKey('phone_number'),
          'field',
          isTrue,
        ),
      ),
    );
  });

  test('too many OTP requests surface the throttle message', () async {
    final adapter = _FakeAdapter(429, {
      'success': false,
      'error': {
        'code': 'throttled',
        'message': 'Too many requests. Please try again later.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).requestOtp('+919876543210'),
      throwsA(
        isA<ServerException>().having((e) => e.code, 'code', 'throttled'),
      ),
    );
  });

  test(
    'msg91Login exchanges the access token and returns tokens with the name',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          'user': {
            'id': 'u-9',
            'phone_number': '+919000000001',
            'full_name': 'Meena',
            'role': 'customer',
            'is_phone_verified': true,
            'created_at': '2026-11-29T10:00:00Z',
          },
          'access': 'acc',
          'refresh': 'ref',
        },
      });

      final result = await _datasource(
        adapter,
      ).msg91Login(accessToken: 'msg91-access-token', fullName: ' Meena ');

      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, '/auth/msg91/');
      expect(adapter.requests.single.data, {
        'access_token': 'msg91-access-token',
        'full_name': 'Meena',
      });
      expect(result.user.fullName, 'Meena');
      expect(result.accessToken, 'acc');
      expect(result.refreshToken, 'ref');
    },
  );

  test('a returning user sends no full_name to msg91Login', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user': {
          'id': 'u-1',
          'phone_number': '+919876543210',
          'full_name': 'Priya',
          'role': 'customer',
          'created_at': '2026-11-29T10:00:00Z',
        },
        'access': 'a',
        'refresh': 'r',
      },
    });

    await _datasource(adapter).msg91Login(accessToken: 'msg91-access-token');

    expect(adapter.requests.single.data, {
      'access_token': 'msg91-access-token',
    });
  });

  test('an invalid MSG91 access token surfaces as unauthorized', () async {
    final adapter = _FakeAdapter(401, {
      'success': false,
      'error': {
        'code': 'not_authenticated',
        'message': 'Invalid or expired sign-in token.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).msg91Login(accessToken: 'bad-token'),
      throwsA(isA<UnauthorizedException>()),
    );
  });

  test(
    'firebaseLogin exchanges the ID token and returns tokens with the name',
    () async {
      final adapter = _FakeAdapter(200, {
        'success': true,
        'data': {
          'user': {
            'id': 'u-9',
            'phone_number': '+919000000001',
            'full_name': 'Meena',
            'role': 'customer',
            'is_phone_verified': true,
            'created_at': '2026-11-29T10:00:00Z',
          },
          'access': 'acc',
          'refresh': 'ref',
        },
      });

      final result = await _datasource(adapter).firebaseLogin(
        idToken: 'firebase-id-token',
        fullName: ' Meena ',
        termsVersion: '1.0',
      );

      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, '/auth/firebase/');
      expect(adapter.requests.single.data, {
        'id_token': 'firebase-id-token',
        'full_name': 'Meena',
        'terms_version': '1.0',
      });
      expect(result.user.fullName, 'Meena');
      expect(result.accessToken, 'acc');
      expect(result.refreshToken, 'ref');
    },
  );

  test('a returning user sends no full_name', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user': {
          'id': 'u-1',
          'phone_number': '+919876543210',
          'full_name': 'Priya',
          'role': 'customer',
          'created_at': '2026-11-29T10:00:00Z',
        },
        'access': 'a',
        'refresh': 'r',
      },
    });

    await _datasource(adapter).firebaseLogin(idToken: 'firebase-id-token');

    expect(adapter.requests.single.data, {'id_token': 'firebase-id-token'});
  });

  test('an invalid Firebase ID token surfaces as unauthorized', () async {
    final adapter = _FakeAdapter(401, {
      'success': false,
      'error': {
        'code': 'not_authenticated',
        'message': 'Invalid or expired sign-in token.',
        'details': {},
      },
    });

    await expectLater(
      _datasource(adapter).firebaseLogin(idToken: 'bad-token'),
      throwsA(isA<UnauthorizedException>()),
    );
  });

  test("logout posts this device's refresh token", () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': null});

    await _datasource(adapter).logout('ref');

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/auth/logout/');
    expect(adapter.requests.single.data, {'refresh': 'ref'});
  });

  test('updateProfile patches /auth/me/ with the trimmed fields', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'id': 'u-1',
        'phone_number': '+919876543210',
        'full_name': 'Priya Raman',
        'role': 'customer',
        'created_at': '2026-11-29T10:00:00Z',
      },
    });

    final user = await _datasource(
      adapter,
    ).updateProfile(fullName: ' Priya Raman ', phoneNumber: '+919876543210');

    expect(adapter.requests.single.method, 'PATCH');
    expect(adapter.requests.single.path, '/auth/me/');
    expect(adapter.requests.single.data, {
      'full_name': 'Priya Raman',
      'phone_number': '+919876543210',
    });
    expect(user.fullName, 'Priya Raman');
  });

  test('a phone change sends the OTP for the new number', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'id': 'u-1',
        'phone_number': '+919811111111',
        'full_name': 'Priya',
        'role': 'customer',
        'created_at': '2026-11-29T10:00:00Z',
      },
    });

    final user = await _datasource(adapter).updateProfile(
      fullName: 'Priya',
      phoneNumber: '+919811111111',
      otp: ' 482913 ',
    );

    expect(adapter.requests.single.data, {
      'full_name': 'Priya',
      'phone_number': '+919811111111',
      'otp': '482913',
    });
    expect(user.phoneNumber, '+919811111111');
  });

  test(
    'a number already in use comes back as a phone_number field error',
    () async {
      final adapter = _FakeAdapter(400, {
        'success': false,
        'error': {
          'code': 'validation_error',
          'message': 'This phone number is already in use.',
          'details': {
            'phone_number': ['Already in use.'],
          },
        },
      });

      await expectLater(
        _datasource(adapter).updateProfile(
          fullName: 'Priya',
          phoneNumber: '+919811111111',
          otp: '482913',
        ),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            'This phone number is already in use.',
          ),
        ),
      );
    },
  );
}
