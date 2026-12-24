import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_delivery/core/error/app_exception.dart';
import 'package:garuda_delivery/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:garuda_delivery/features/profile/data/datasources/partner_remote_datasource.dart';
import 'package:garuda_delivery/features/profile/data/models/partner_profile_model.dart';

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

void main() {
  test('getCurrentUser reads /auth/me/', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'id': 'u-9',
        'email': 'karthik@x.in',
        'phone_number': '+919840012345',
        'full_name': 'Karthik Raja',
        'role': 'delivery_partner',
      },
    });

    final user = await AuthRemoteDataSource(_dio(adapter)).getCurrentUser();

    expect(adapter.requests.single.path, '/auth/me/');
    expect(user.fullName, 'Karthik Raja');
    expect(user.isDeliveryPartner, isTrue);
  });

  test('login (#66) sends the Firebase token and role, and no name', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user': {'id': 'u-9', 'role': 'delivery_partner'},
        'access': 'a',
        'refresh': 'r',
      },
    });

    await AuthRemoteDataSource(_dio(adapter)).firebaseLogin(idToken: 'fb-token');

    expect(adapter.requests.single.path, '/auth/firebase/');
    expect(adapter.requests.single.data, {'id_token': 'fb-token', 'role': 'delivery_partner'});
  });

  test('register (#66) also sends the trimmed name and the gender', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user': {'id': 'u-9', 'role': 'delivery_partner', 'gender': 'female'},
        'access': 'a',
        'refresh': 'r',
      },
    });

    final result = await AuthRemoteDataSource(
      _dio(adapter),
    ).firebaseLogin(idToken: 'fb-token', fullName: ' Priya S ', gender: 'female');

    expect(adapter.requests.single.data, {
      'id_token': 'fb-token',
      'role': 'delivery_partner',
      'full_name': 'Priya S',
      'gender': 'female',
    });
    expect(result.user.gender, 'female');
  });

  test('a number with no Pilot account (404) is a not_found error', () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {'code': 'not_found', 'message': 'No Garuda Pilot account for this number.', 'details': {}},
    });

    expect(
      () => AuthRemoteDataSource(_dio(adapter)).firebaseLogin(idToken: 'fb-token'),
      throwsA(isA<AppException>().having((e) => e.code, 'code', 'not_found')),
    );
  });

  test('getProfile reads #37 and maps user_id', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user_id': 'u-9',
        'vehicle_type': 'scooter',
        'vehicle_number': 'PY02 AB 1234',
        'license_number': 'PY0220190012345',
        'status': 'offline',
        'is_verified': true,
        'rating_avg': '4.70',
        'total_deliveries': 312,
      },
    });

    final profile = await PartnerRemoteDataSource(_dio(adapter)).getProfile();

    expect(adapter.requests.single.path, '/delivery/partners/me/');
    expect(profile!.id, 'u-9');
    expect(profile.vehicleType, VehicleType.scooter);
    expect(profile.ratingAvg, 4.7);
    expect(profile.totalDeliveries, 312);
  });

  test('no profile yet (404) is null, so the router shows Setup', () async {
    final adapter = _FakeAdapter(404, {
      'success': false,
      'error': {
        'code': 'not_found',
        'message': "You haven't set up your rider profile yet.",
      },
    });

    expect(await PartnerRemoteDataSource(_dio(adapter)).getProfile(), isNull);
  });

  test(
    'a server error is thrown, not mistaken for "no profile" (N3)',
    () async {
      final adapter = _FakeAdapter(500, {
        'success': false,
        'error': {'code': 'server_error', 'message': 'Something went wrong.'},
      });

      expect(
        PartnerRemoteDataSource(_dio(adapter)).getProfile(),
        throwsA(isA<ServerException>()),
      );
    },
  );

  test(
    'createProfile posts #38 and parses the new offline, unverified profile',
    () async {
      final adapter = _FakeAdapter(201, {
        'success': true,
        'data': {
          'user_id': 'u-9',
          'vehicle_type': 'scooter',
          'vehicle_number': 'PY02 AB 1234',
          'license_number': 'PY0220190012345',
          'status': 'offline',
          'is_verified': false,
          'rating_avg': '0.00',
          'total_deliveries': 0,
        },
      });

      final profile = await PartnerRemoteDataSource(_dio(adapter))
          .createProfile(
            vehicleType: 'scooter',
            vehicleNumber: ' py02 ab 1234 ',
            licenseNumber: 'PY0220190012345',
          );

      final req = adapter.requests.single;
      expect([req.method, req.path], ['POST', '/delivery/partners/me/']);
      expect(req.data, {
        'vehicle_type': 'scooter',
        'vehicle_number': 'py02 ab 1234',
        'license_number': 'PY0220190012345',
      });
      expect(profile.isVerified, isFalse);
      expect(profile.status, PartnerStatus.offline);
    },
  );

  test('a second submit (409) is a ServerException', () async {
    final adapter = _FakeAdapter(409, {
      'success': false,
      'error': {
        'code': 'conflict',
        'message': 'You already have a rider profile.',
      },
    });

    expect(
      PartnerRemoteDataSource(_dio(adapter)).createProfile(
        vehicleType: 'car',
        vehicleNumber: 'V1',
        licenseNumber: 'L1',
      ),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          contains('already'),
        ),
      ),
    );
  });

  test('updateStatus patches #39 and parses the profile', () async {
    final adapter = _FakeAdapter(200, {
      'success': true,
      'data': {
        'user_id': 'u-9',
        'vehicle_type': 'motorcycle',
        'vehicle_number': 'PY02 AB 1234',
        'license_number': 'L1',
        'status': 'online',
        'is_verified': true,
        'rating_avg': '4.70',
        'total_deliveries': 3,
      },
    });

    final profile = await PartnerRemoteDataSource(
      _dio(adapter),
    ).updateStatus('online');

    final req = adapter.requests.single;
    expect([req.method, req.path], ['PATCH', '/delivery/partners/me/status/']);
    expect(req.data, {'status': 'online'});
    expect(profile.isOnline, isTrue);
  });

  test(
    'going online unverified (403) is a ServerException with the reason',
    () async {
      final adapter = _FakeAdapter(403, {
        'success': false,
        'error': {
          'code': 'permission_denied',
          'message':
              'An admin must verify your profile before you can go online.',
        },
      });

      expect(
        PartnerRemoteDataSource(_dio(adapter)).updateStatus('online'),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('verify'),
          ),
        ),
      );
    },
  );
}
