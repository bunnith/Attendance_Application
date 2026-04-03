import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_exception.dart';
import '../api/app_constants.dart';
import '../api/dio_client.dart';
import '../models/models.dart';
import 'device_service.dart';

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(
    ref.read(dioClientProvider),
    ref.read(deviceServiceProvider),
  );
});

class AuthService {
  final DioClient _client;
  final DeviceService _device;

  AuthService(this._client, this._device);

  /// QR Login — employee scans QR code from admin
  Future<Map<String, dynamic>> qrLogin(String qrToken) async {
    try {
      final deviceUuid = await _device.getDeviceUuid();
      final deviceName = await _device.getDeviceName();
      final os = _device.getOs();

      final res = await _client.dio.post(AppConstants.qrLogin, data: {
        'token': qrToken,
        'device_uuid': deviceUuid,
        'device_name': deviceName,
        'os': os,
      });

      final token = res.data['token'] as String;
      await _client.setToken(token);

      return {
        'token': token,
        'user': AppUser.fromJson(res.data['user']),
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// Get current user profile
  Future<AppUser> getMe() async {
    try {
      final res = await _client.dio.get(AppConstants.me);
      return AppUser.fromJson(res.data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// Logout
  Future<void> logout() async {
    try {
      await _client.dio.post(AppConstants.logout);
    } catch (_) {
      // Even if logout API fails, clear local token
    }
    await _client.clearToken();
  }

  /// Check if token exists locally
  Future<bool> hasToken() async {
    final token = await _client.getToken();
    return token != null && token.isNotEmpty;
  }
}
