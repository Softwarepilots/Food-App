import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garuda_partner/core/error/app_exception.dart';
import 'package:garuda_partner/core/utils/validators.dart';
import 'package:garuda_partner/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:garuda_partner/features/auth/domain/repositories/auth_repository.dart';
import 'package:garuda_partner/features/auth/presentation/providers/auth_provider.dart';
import 'package:garuda_partner/features/auth/presentation/providers/forgot_password_provider.dart';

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

/// Only the two reset calls are used; [failReset] answers #78 like a wrong code.
class _FakeRepo implements AuthRepository {
  final List<String> asked = [];
  final List<Map<String, String>> resets = [];
  bool failReset = false;

  @override
  Future<void> forgotPassword(String email) async => asked.add(email);

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (failReset) {
      throw const ValidationException(
        'Invalid code.',
        fieldErrors: {
          'code': ['Invalid code.'],
        },
      );
    }
    resets.add({'email': email, 'code': code, 'password': newPassword});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('Validators', () {
    test('email', () {
      expect(Validators.email(''), 'Email is required');
      expect(Validators.email('owner@'), isNotNull);
      expect(Validators.email('owner@shop'), isNotNull);
      expect(Validators.email(' owner@shop.in '), isNull);
    });

    test('new password matches the server rule (8-128)', () {
      expect(Validators.newPassword(''), 'Password is required');
      expect(Validators.newPassword('1234567'), isNotNull);
      expect(Validators.newPassword('        '), isNotNull);
      expect(Validators.newPassword('x' * 129), isNotNull);
      expect(Validators.newPassword('longpass'), isNull);
    });

    test('confirm, name and reset code', () {
      expect(Validators.confirmPassword('abc', 'abd'), "Passwords don't match");
      expect(Validators.confirmPassword('abc', 'abc'), isNull);
      expect(Validators.fullName('  '), 'Full name is required');
      expect(Validators.fullName('123'), 'Enter a valid name');
      expect(Validators.fullName('Ravi'), isNull);
      expect(Validators.resetCode('12345'), 'Enter the 6-digit code');
      expect(Validators.resetCode('12a456'), 'Enter the 6-digit code');
      expect(Validators.resetCode(' 123456 '), isNull);
    });
  });

  test('#77 and #78 send the email, code and this app\'s role', () async {
    final adapter = _FakeAdapter(200, {'success': true, 'data': null});
    final ds = AuthRemoteDataSource(
      Dio(BaseOptions(baseUrl: 'http://test/api/v1'))
        ..httpClientAdapter = adapter,
    );
    await ds.forgotPassword(' owner@shop.in ');
    await ds.resetPassword(
      email: 'owner@shop.in',
      code: ' 123456 ',
      newPassword: 'newpassword',
    );
    expect(adapter.requests[0].path, '/auth/password/forgot/');
    expect(adapter.requests[0].data, {
      'email': 'owner@shop.in',
      'role': 'restaurant_owner',
    });
    expect(adapter.requests[1].path, '/auth/password/reset/');
    expect(adapter.requests[1].data, {
      'email': 'owner@shop.in',
      'code': '123456',
      'new_password': 'newpassword',
      'role': 'restaurant_owner',
    });
  });

  test('email step → code step → reset; a wrong code keeps the step', () async {
    final repo = _FakeRepo();
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(forgotPasswordProvider, (_, _) {});
    addTearDown(sub.close);
    final notifier = container.read(forgotPasswordProvider.notifier);

    expect(await notifier.requestCode(' owner@shop.in '), isTrue);
    var state = container.read(forgotPasswordProvider);
    expect(
      (state.step, state.email),
      (ForgotPasswordStep.code, 'owner@shop.in'),
    );
    expect(repo.asked, ['owner@shop.in']);

    repo.failReset = true;
    expect(
      await notifier.resetPassword(code: '000000', newPassword: 'newpass1'),
      isFalse,
    );
    state = container.read(forgotPasswordProvider);
    expect(state.step, ForgotPasswordStep.code);
    expect(state.failure!.fieldErrors['code'], ['Invalid code.']);

    repo.failReset = false;
    expect(
      await notifier.resetPassword(code: '123456', newPassword: 'newpass1'),
      isTrue,
    );
    expect(repo.resets.single, {
      'email': 'owner@shop.in',
      'code': '123456',
      'password': 'newpass1',
    });
    expect(container.read(forgotPasswordProvider).failure, isNull);

    notifier.changeEmail();
    expect(
      container.read(forgotPasswordProvider).step,
      ForgotPasswordStep.email,
    );
  });
}
