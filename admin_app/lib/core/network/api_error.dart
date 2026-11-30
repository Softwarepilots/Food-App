import 'package:dio/dio.dart';

import '../error/app_exception.dart';

/// Runs a Dio call and converts any failure into the app's [AppException] types,
/// so datasources only ever throw [AppException]s (providers turn them into `Failure`s).
Future<T> apiCall<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (e) {
    throw mapDioError(e);
  }
}

/// Maps a [DioException] (including the backend's `{success:false, error:{code,message,details}}`
/// envelope) to an [AppException].
AppException mapDioError(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return const TimeoutAppException();
    case DioExceptionType.connectionError:
      return const NetworkException();
    case DioExceptionType.badResponse:
      return _fromResponse(e.response);
    default:
      return const UnknownException();
  }
}

AppException _fromResponse(Response<dynamic>? response) {
  final status = response?.statusCode;
  final body = response?.data;
  final error = body is Map<String, dynamic> ? body['error'] : null;
  final code = error is Map<String, dynamic> ? error['code'] as String? : null;
  final message = error is Map<String, dynamic>
      ? error['message'] as String?
      : null;
  final details = error is Map<String, dynamic> ? error['details'] : null;

  if (code == 'validation_error') {
    return ValidationException(
      message ?? 'Please check the highlighted fields.',
      fieldErrors: details is Map<String, dynamic> ? details : const {},
    );
  }
  if (status == 401) {
    return message != null
        ? UnauthorizedException(message)
        : const UnauthorizedException();
  }
  return ServerException(
    message ?? 'Something went wrong. Please try again.',
    statusCode: status,
    code: code ?? 'server_error',
  );
}
