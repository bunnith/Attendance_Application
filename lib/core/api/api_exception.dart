import 'dart:io';
import 'package:dio/dio.dart';

/// Types of network errors for better handling
enum NetworkErrorType {
  timeout,
  noInternet,
  serverUnreachable,
  serverError,
  unauthorized,
  forbidden,
  notFound,
  maintenance,
  unknown,
}

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final NetworkErrorType errorType;

  ApiException(
    this.message, {
    this.statusCode,
    this.errorType = NetworkErrorType.unknown,
  });

  factory ApiException.fromDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          'Connection timed out. Server may be slow or unreachable.',
          errorType: NetworkErrorType.timeout,
        );

      case DioExceptionType.connectionError:
        // Check for specific connection errors
        final error = e.error;
        if (error is SocketException) {
          if (error.osError?.errorCode == 111 ||
              error.osError?.errorCode == 10061) {
            // Connection refused
            return ApiException(
              'Server is not running or unreachable. Check if Laravel is started.',
              errorType: NetworkErrorType.serverUnreachable,
            );
          }
          if (error.message.contains('Failed host lookup') ||
              error.message.contains('getaddrinfo')) {
            return ApiException(
              'Cannot find server. Check your network connection and server address.',
              errorType: NetworkErrorType.serverUnreachable,
            );
          }
        }
        return ApiException(
          'No internet connection. Check your WiFi or mobile data.',
          errorType: NetworkErrorType.noInternet,
        );

      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        final data = e.response?.data;
        String message = 'Something went wrong.';
        NetworkErrorType errorType = NetworkErrorType.serverError;

        if (data is Map<String, dynamic>) {
          message = data['message'] ?? message;
        }

        // Handle specific status codes
        switch (statusCode) {
          case 401:
            errorType = NetworkErrorType.unauthorized;
            message = data is Map
                ? (data['message'] ?? 'Session expired. Please log in again.')
                : message;
            break;
          case 403:
            errorType = NetworkErrorType.forbidden;
            break;
          case 404:
            errorType = NetworkErrorType.notFound;
            message = 'Resource not found.';
            break;
          case 503:
            errorType = NetworkErrorType.maintenance;
            message = data is Map
                ? (data['message'] ?? 'Server is under maintenance.')
                : 'Server is under maintenance.';
            break;
          case 500:
          case 502:
          case 504:
            errorType = NetworkErrorType.serverError;
            message = 'Server error. Please try again later.';
            break;
        }

        return ApiException(message,
            statusCode: statusCode, errorType: errorType);

      case DioExceptionType.cancel:
        return ApiException(
          'Request was cancelled.',
          errorType: NetworkErrorType.unknown,
        );

      case DioExceptionType.badCertificate:
        return ApiException(
          'SSL certificate error. Check your server configuration.',
          errorType: NetworkErrorType.serverUnreachable,
        );

      default:
        return ApiException(
          'Unexpected error: ${e.message ?? "Unknown"}',
          errorType: NetworkErrorType.unknown,
        );
    }
  }

  /// Check if this is a network connectivity issue
  bool get isNetworkError =>
      errorType == NetworkErrorType.timeout ||
      errorType == NetworkErrorType.noInternet ||
      errorType == NetworkErrorType.serverUnreachable;

  /// Check if the user should retry
  bool get shouldRetry =>
      errorType == NetworkErrorType.timeout ||
      errorType == NetworkErrorType.noInternet ||
      errorType == NetworkErrorType.serverUnreachable ||
      errorType == NetworkErrorType.serverError;

  @override
  String toString() => message;
}
