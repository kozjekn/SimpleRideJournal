import 'package:dio/dio.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  /// True when the request never reached the server.
  ///
  /// Carried as a flag rather than inferred from [message] at the call site: the
  /// UI decides between "you're offline, here's what we had saved" and a real
  /// error, and string-matching the message would break the moment it is
  /// reworded.
  final bool isOffline;

  ApiException(this.message, {this.statusCode, this.isOffline = false});

  factory ApiException.fromDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException('Connection timed out', isOffline: true);
      case DioExceptionType.connectionError:
        return ApiException('No internet connection', isOffline: true);
      case DioExceptionType.badResponse:
        final data = error.response?.data;
        final message =
            data is Map ? data['message'] ?? 'Server error' : 'Server error';
        return ApiException(message, statusCode: error.response?.statusCode);
      default:
        return ApiException('An unexpected error occurred');
    }
  }

  @override
  String toString() => message;
}
