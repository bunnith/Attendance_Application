import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_constants.dart';
import '../providers/maintenance_provider.dart';

/// Callback type for session invalidation
typedef SessionInvalidatedCallback = void Function();

final dioClientProvider = Provider<DioClient>((ref) => DioClient(ref));

class DioClient {
  late final Dio _dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Ref _ref;

  /// Callback to be called when session is invalidated (401)
  SessionInvalidatedCallback? onSessionInvalidated;

  DioClient(this._ref) {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConstants.baseUrl,
        connectTimeout: AppConstants.connectTimeout,
        receiveTimeout: AppConstants.receiveTimeout,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    _dio.interceptors.addAll([
      _AuthInterceptor(_storage, this),
      _MaintenanceInterceptor(_ref),
      LogInterceptor(
        requestBody: true,
        responseBody: true,
        error: true,
        logPrint: (o) => print('[DIO] $o'),
      ),
    ]);
  }

  Dio get dio => _dio;

  Future<void> setToken(String token) async {
    await _storage.write(key: AppConstants.tokenKey, value: token);
  }

  Future<String?> getToken() async {
    return await _storage.read(key: AppConstants.tokenKey);
  }

  Future<void> clearToken() async {
    await _storage.delete(key: AppConstants.tokenKey);
  }

  /// Clear all session-related data
  Future<void> clearSession() async {
    await _storage.delete(key: AppConstants.tokenKey);
    await _storage.delete(key: AppConstants.userKey);
  }
}

class _AuthInterceptor extends Interceptor {
  final FlutterSecureStorage _storage;
  final DioClient _client;

  _AuthInterceptor(this._storage, this._client);

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _storage.read(key: AppConstants.tokenKey);
    final deviceUuid = await _storage.read(key: AppConstants.deviceUuidKey);

    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    if (deviceUuid != null && deviceUuid.isNotEmpty) {
      options.headers['X-Device-UUID'] = deviceUuid;
    }

    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    // Handle 401 Unauthorized - session expired or invalid token
    if (err.response?.statusCode == 401) {
      // Clear token immediately
      await _client.clearSession();

      // Notify about session invalidation
      _client.onSessionInvalidated?.call();
    }

    handler.next(err);
  }
}

/// Interceptor to handle 503 maintenance mode responses
class _MaintenanceInterceptor extends Interceptor {
  final Ref _ref;
  _MaintenanceInterceptor(this._ref);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 503) {
      final data = err.response?.data;
      if (data is Map<String, dynamic> && data['status'] == 'maintenance') {
        // Update maintenance state
        final maintenanceNotifier = _ref.read(maintenanceProvider.notifier);
        maintenanceNotifier.setMaintenanceFromResponse(data);
      }
    }
    handler.next(err);
  }
}
