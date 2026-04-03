import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConstants {
  // ── Base URL (from environment) ──
  static String get baseUrl =>
      dotenv.env['API_BASE_URL'] ?? 'http://localhost:8000/api';

  // ── Auth ──
  static const String login = '/login';
  static const String logout = '/logout';
  static const String me = '/me';
  static const String qrLogin = '/qr-login';

  // ── Employee: Attendance ──
  static const String attendanceToday = '/attendance/today';
  static const String attendanceHistory = '/attendance/history';

  // ── Employee: Check-in ──
  static const String checkinGps = '/checkin/gps';
  static const String checkinQr = '/checkin/qr';
  static const String locationUpdate = '/location-update';

  // ── Employee: Leave ──
  static const String leaves = '/leaves';

  // ── Employee: Overtime ──
  static const String overtimeList = '/overtime/my-requests';
  static const String overtimeRequest = '/overtime/request';

  // ── Employee: Schedules ──
  static const String schedules = '/schedules';
  static const String mySchedule = '/my-schedule';

  // ── Employee: Office Locations (for geofencing) ──
  static const String locations = '/locations';

  // ── Employee: Push Notifications ──
  static const String deviceToken = '/device-token';
  static const String notifications = '/notifications';
  static const String notificationsUnreadCount = '/notifications/unread-count';
  static const String notificationsReadAll = '/notifications/read-all';

  // ── Storage Keys ──
  static const String tokenKey = 'auth_token';
  static const String userKey = 'user_data';
  static const String deviceUuidKey = 'device_uuid';
  static const String fcmTokenKey = 'fcm_token';

  // ── Hive Box Names ──
  static const String locationsBox = 'office_locations';
  static const String notificationsBox = 'notifications_cache';
  static const String attendanceBox = 'attendance_cache';

  // ── Timeouts ──
  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);

  // ── Environment Helpers ──
  static bool get isProduction => dotenv.env['APP_ENV'] == 'production';
  static bool get isDevelopment => dotenv.env['APP_ENV'] == 'development';
  static bool get enableLogging => dotenv.env['ENABLE_LOGGING'] == 'true';
}
