import 'package:dio/dio.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_response.dart';
import '../models/review_model.dart';

class ReviewRemoteDataSource {
  final Dio _dio;

  ReviewRemoteDataSource(this._dio);

  Future<PaginatedResult<ReviewModel>> getMyReviews({int page = 1}) async {
    try {
      final response = await _dio.get(ApiConstants.myReviews, queryParameters: {'page': page});
      return PaginatedResult.fromJson(response.data as Map<String, dynamic>, (json) => ReviewModel.fromJson(json));
    } on DioException catch (e) {
      throw mapDioExceptionToAppException(e);
    }
  }
}
