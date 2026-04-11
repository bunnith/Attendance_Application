import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_exception.dart';
import '../api/app_constants.dart';
import '../api/dio_client.dart';
import '../models/models.dart';

final employeeServiceProvider = Provider<EmployeeService>((ref) {
  return EmployeeService(ref.read(dioClientProvider).dio);
});

class EmployeeService {
  final Dio _dio;
  EmployeeService(this._dio);

  // ── Attendance ──

  Future<TodayAttendance> getTodayAttendance() async {
    try {
      final res = await _dio.get(AppConstants.attendanceToday);
      return TodayAttendance.fromJson(res.data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<PaginatedResponse<AttendanceRecord>> getAttendanceHistory(
      {int page = 1}) async {
    try {
      final res = await _dio
          .get(AppConstants.attendanceHistory, queryParameters: {'page': page});
      final data = res.data;
      final list = (data['data'] as List? ?? [])
          .map((e) => AttendanceRecord.fromJson(e))
          .toList();
      return PaginatedResponse(
        data: list,
        currentPage: data['current_page'] ?? 1,
        lastPage: data['last_page'] ?? 1,
        total: data['total'] ?? 0,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── Check-in ──

  Future<Map<String, dynamic>> gpsCheckIn({
    required double lat,
    required double lng,
    double? accuracy,
    String? deviceId,
    String? wifiSsid,
  }) async {
    try {
      final res = await _dio.post(AppConstants.checkinGps, data: {
        'latitude': lat,
        'longitude': lng,
        'accuracy': accuracy,
        'device_id': deviceId,
        'device_uuid': deviceId,
        'wifi_ssid': wifiSsid,
      });
      return Map<String, dynamic>.from(res.data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<Map<String, dynamic>> qrCheckIn({
    required String qrToken,
    double? lat,
    double? lng,
    double? accuracy,
    String? deviceId,
  }) async {
    try {
      final res = await _dio.post(AppConstants.checkinQr, data: {
        'qr_token': qrToken,
        'latitude': lat,
        'longitude': lng,
        'accuracy': accuracy,
        'device_id': deviceId,
        'device_uuid': deviceId,
      });
      return Map<String, dynamic>.from(res.data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// Update location for auto geofence check-in/check-out
  /// This is called by the background geofence service when entering/exiting office zones.
  /// The backend handles the logic for auto check-in on ENTER and grace-period checkout on EXIT.
  ///
  /// Returns a map containing:
  /// - `inside_geofence`: bool - whether user is inside any office zone
  /// - `location`: map with id, name, radius if inside
  /// - `event`: 'enter' | 'exit' | 'enter_waiting' | null
  /// - `attendance`: attendance record if check-in/out occurred
  /// - `message`: human-readable status message
  /// - `grace_period_minutes`: minutes before auto-checkout (on exit)
  Future<Map<String, dynamic>> updateLocation({
    required double lat,
    required double lng,
    double? accuracy,
    bool? isMock,
    double? speed,
    String? deviceId,
    String? wifiSsid,
  }) async {
    try {
      final res = await _dio.post(AppConstants.locationUpdate, data: {
        'latitude': lat,
        'longitude': lng,
        'accuracy': accuracy,
        'is_mock': isMock,
        'speed': speed,
        'device_id': deviceId,
        'device_uuid': deviceId,
        'wifi_ssid': wifiSsid,
      });
      return Map<String, dynamic>.from(res.data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// Auto check-in via geofence - wrapper around updateLocation with better semantics.
  /// Call this when SmartGeofenceService detects entering an office zone.
  Future<AutoGeofenceResult> autoGeofenceCheckin({
    required double lat,
    required double lng,
    double? accuracy,
    String? deviceId,
    String? wifiSsid,
  }) async {
    final result = await updateLocation(
      lat: lat,
      lng: lng,
      accuracy: accuracy,
      isMock: false,
      deviceId: deviceId,
      wifiSsid: wifiSsid,
    );
    return AutoGeofenceResult.fromJson(result);
  }

  /// Auto check-out via geofence - wrapper around updateLocation with better semantics.
  /// Call this when SmartGeofenceService detects exiting an office zone.
  Future<AutoGeofenceResult> autoGeofenceCheckout({
    required double lat,
    required double lng,
    double? accuracy,
    String? deviceId,
  }) async {
    final result = await updateLocation(
      lat: lat,
      lng: lng,
      accuracy: accuracy,
      isMock: false,
      deviceId: deviceId,
    );
    return AutoGeofenceResult.fromJson(result);
  }

  // ── Leave ──

  Future<PaginatedResponse<LeaveRequest>> getLeaves({int page = 1}) async {
    try {
      final res =
          await _dio.get(AppConstants.leaves, queryParameters: {'page': page});
      final data = res.data;
      final list = (data['data'] as List? ?? [])
          .map((e) => LeaveRequest.fromJson(e))
          .toList();
      return PaginatedResponse(
        data: list,
        currentPage: data['current_page'] ?? 1,
        lastPage: data['last_page'] ?? 1,
        total: data['total'] ?? 0,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<LeaveRequest> submitLeave({
    required String type,
    required String startDate,
    required String endDate,
    String? reason,
  }) async {
    try {
      final res = await _dio.post(AppConstants.leaves, data: {
        'type': type,
        'start_date': startDate,
        'end_date': endDate,
        'reason': reason,
      });
      return LeaveRequest.fromJson(res.data['leave']);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> cancelLeave(int id) async {
    try {
      await _dio.delete('${AppConstants.leaves}/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── Overtime ──

  Future<PaginatedResponse<OvertimeRequest>> getOvertimeRequests({
    int page = 1,
    String? status,
  }) async {
    try {
      final params = <String, dynamic>{'page': page};
      if (status != null) params['status'] = status;
      final res =
          await _dio.get(AppConstants.overtimeList, queryParameters: params);
      final data = res.data;
      final list = (data['data'] as List? ?? [])
          .map((e) => OvertimeRequest.fromJson(e))
          .toList();
      return PaginatedResponse(
        data: list,
        currentPage: data['current_page'] ?? 1,
        lastPage: data['last_page'] ?? 1,
        total: data['total'] ?? 0,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<OvertimeRequest> submitOvertime({
    required String date,
    required String startTime,
    required String endTime,
    required String reason,
  }) async {
    try {
      final res = await _dio.post(AppConstants.overtimeRequest, data: {
        'date': date,
        'start_time': startTime,
        'end_time': endTime,
        'reason': reason,
      });
      return OvertimeRequest.fromJson(res.data['overtime']);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> cancelOvertime(int id) async {
    try {
      await _dio.delete('/overtime/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── Schedules ──

  Future<List<WorkSchedule>> getSchedules() async {
    try {
      final res = await _dio.get(AppConstants.schedules);
      final list = res.data is List ? res.data as List : [];
      return list.map((e) => WorkSchedule.fromJson(e)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<MyScheduleResponse> getMySchedule({String? weekStart}) async {
    try {
      final params = <String, dynamic>{};
      if (weekStart != null) params['week_start'] = weekStart;
      final res =
          await _dio.get(AppConstants.mySchedule, queryParameters: params);
      return MyScheduleResponse.fromJson(res.data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── Office Locations (for geofencing) ──

  Future<List<OfficeLocation>> getLocations() async {
    try {
      final res = await _dio.get(AppConstants.locations);
      final data = res.data;
      final list = data['locations'] as List? ?? data as List? ?? [];
      return list.map((e) => OfficeLocation.fromJson(e)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── Notifications ──

  Future<PaginatedResponse<PushNotification>> getNotifications(
      {int page = 1}) async {
    try {
      final res = await _dio.get(
        AppConstants.notifications,
        queryParameters: {'page': page},
      );
      final data = res.data;
      final list = (data['data'] as List? ?? [])
          .map((e) => PushNotification.fromJson(e))
          .toList();
      return PaginatedResponse(
        data: list,
        currentPage: data['current_page'] ?? 1,
        lastPage: data['last_page'] ?? 1,
        total: data['total'] ?? 0,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<int> getUnreadNotificationCount() async {
    try {
      final res = await _dio.get(AppConstants.notificationsUnreadCount);
      return res.data['unread_count'] as int? ?? 0;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> markNotificationAsRead(int id) async {
    try {
      await _dio.post('${AppConstants.notifications}/$id/read');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> markAllNotificationsAsRead() async {
    try {
      await _dio.post(AppConstants.notificationsReadAll);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
