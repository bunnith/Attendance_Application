class AppConfig {
  static const String baseUrl = 'http://192.168.1.41:8000/api';
  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const String tokenKey = 'auth_token';
  static const String userKey = 'user_data';
  static const String deviceUuidKey = 'device_uuid';
}
