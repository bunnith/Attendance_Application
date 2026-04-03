import 'package:dio/dio.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  factory ApiException.fromDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException('Connection timed out. Please try again.');
      case DioExceptionType.connectionError:
        return ApiException('No internet connection.');
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        final data = e.response?.data;
        String message = 'Something went wrong.';
        if (data is Map<String, dynamic>) {
          message = data['message'] ?? message;
        }
        return ApiException(message, statusCode: statusCode);
      case DioExceptionType.cancel:
        return ApiException('Request was cancelled.');
      default:
        return ApiException('Unexpected error occurred.');
    }
  }

  @override
  String toString() => message;
}
