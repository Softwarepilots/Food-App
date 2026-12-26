import '../../../../core/storage/secure_storage_service.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';
import '../datasources/firebase_phone_auth_datasource.dart';
import '../models/user_model.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remoteDataSource;
  final FirebasePhoneAuthDataSource _firebaseDataSource;
  final SecureStorageService _storageService;

  AuthRepositoryImpl({
    required AuthRemoteDataSource remoteDataSource,
    required FirebasePhoneAuthDataSource firebaseDataSource,
    required SecureStorageService storageService,
  }) : _remoteDataSource = remoteDataSource,
       _firebaseDataSource = firebaseDataSource,
       _storageService = storageService;

  @override
  Future<String> sendCode({
    required String phoneNumber,
    required void Function(String idToken) onAutoVerified,
  }) => _firebaseDataSource.sendCode(
    phoneNumber: phoneNumber,
    onAutoVerified: onAutoVerified,
  );

  @override
  Future<String> verifyCode({
    required String verificationId,
    required String smsCode,
  }) => _firebaseDataSource.confirmCode(
    verificationId: verificationId,
    smsCode: smsCode,
  );

  @override
  Future<AuthResultModel> signIn({
    required String idToken,
    String? fullName,
    String? gender,
    String? email,
    String? password,
    String? emailCode,
  }) async {
    final result = await _remoteDataSource.firebaseLogin(
      idToken: idToken,
      fullName: fullName,
      gender: gender,
      email: email,
      password: password,
      emailCode: emailCode,
    );
    await _storageService.saveTokens(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
    );
    return result;
  }

  @override
  Future<AuthResultModel> login({
    required String email,
    required String password,
    String? emailCode,
  }) async {
    final result = await _remoteDataSource.login(
      email: email,
      password: password,
      emailCode: emailCode,
    );
    await _storageService.saveTokens(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
    );
    return result;
  }

  @override
  Future<void> requestEmailCode(String email) =>
      _remoteDataSource.requestEmailCode(email);

  @override
  Future<void> verifyEmailCode({required String email, required String code}) =>
      _remoteDataSource.verifyEmailCode(email: email, code: code);

  @override
  Future<void> forgotPassword(String email) =>
      _remoteDataSource.forgotPassword(email);

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => _remoteDataSource.resetPassword(
    email: email,
    code: code,
    newPassword: newPassword,
  );

  @override
  Future<void> logout() async {
    final refreshToken = await _storageService.refreshToken;
    try {
      if (refreshToken != null) {
        await _remoteDataSource.logout(refreshToken);
      }
    } finally {
      await _storageService.clear();
    }
  }

  @override
  Future<UserModel> getCurrentUser() => _remoteDataSource.getCurrentUser();

  @override
  Future<UserModel> updateProfile({required String fullName, String? gender}) =>
      _remoteDataSource.updateProfile(fullName: fullName, gender: gender);
}
