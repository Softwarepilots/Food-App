import '../../../../core/storage/secure_storage_service.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';
import '../datasources/firebase_phone_auth_datasource.dart';
import '../models/auth_result_model.dart';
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
  Future<String> sendLoginCode({
    required String phoneNumber,
    required Future<void> Function(AuthResultModel result) onAutoVerified,
    String? termsVersion,
  }) {
    return _firebaseDataSource.sendCode(
      phoneNumber: phoneNumber,
      onAutoVerified: (idToken) async {
        final result = await _exchangeIdToken(
          idToken,
          fullName: null,
          termsVersion: termsVersion,
        );
        await onAutoVerified(result);
      },
    );
  }

  @override
  Future<AuthResultModel> verifyLoginCode({
    required String verificationId,
    required String smsCode,
    String? fullName,
    String? termsVersion,
  }) async {
    final idToken = await _firebaseDataSource.confirmCode(
      verificationId: verificationId,
      smsCode: smsCode,
    );
    return _exchangeIdToken(
      idToken,
      fullName: fullName,
      termsVersion: termsVersion,
    );
  }

  Future<AuthResultModel> _exchangeIdToken(
    String idToken, {
    String? fullName,
    String? termsVersion,
  }) async {
    final result = await _remoteDataSource.firebaseLogin(
      idToken: idToken,
      fullName: fullName,
      termsVersion: termsVersion,
    );
    await _storageService.saveTokens(
      accessToken: result.accessToken,
      refreshToken: result.refreshToken,
    );
    return result;
  }

  @override
  Future<bool> requestOtp(String phoneNumber) =>
      _remoteDataSource.requestOtp(phoneNumber);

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
  UserModel? cachedCurrentUser() => _remoteDataSource.cachedCurrentUser();

  @override
  Future<UserModel> updateProfile({
    required String fullName,
    required String phoneNumber,
    String? otp,
  }) {
    return _remoteDataSource.updateProfile(
      fullName: fullName,
      phoneNumber: phoneNumber,
      otp: otp,
    );
  }
}
