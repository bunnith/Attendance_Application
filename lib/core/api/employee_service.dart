// import 'package:dio/dio.dart';
// import 'package:flutter_riverpod/flutter_riverpod.dart';
// import '../models/models.dart';
// import 'app_constants.dart';
// import 'api_exception.dart';
// import 'dio_client.dart';

// final employeeServiceProvider = Provider<EmployeeService>((ref) {
//   return EmployeeService(ref.read(dioClientProvider).dio);
// });

// class EmployeeService {
//   final Dio _dio;

//   EmployeeService(this._dio);

//   // ── Profile ────────────────────────────────────────────────────────────────

//   Future<EmployeeUser> getProfile() async {
//     try {
//       final res = await _dio.get(AppConstants.profile);
//       return EmployeeUser.fromJson(res.data['data'] ?? res.data);
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   Future<EmployeeUser> updateProfile({
//     required String name,
//     required String email,
//     required String phone,
//   }) async {
//     try {
//       final res = await _dio.post(
//         AppConstants.updateProfile,
//         data: {'name': name, 'email': email, 'phone': phone},
//       );
//       return EmployeeUser.fromJson(res.data['data'] ?? res.data);
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   // ── Dashboard ──────────────────────────────────────────────────────────────

//   Future<DashboardStats> getDashboardStats() async {
//     try {
//       final res = await _dio.get(AppConstants.dashboardStats);
//       return DashboardStats.fromJson(res.data['data'] ?? res.data);
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   Future<AttendanceStatus> getTodayAttendance() async {
//     try {
//       final res = await _dio.get(AppConstants.attendanceStatus);
//       return AttendanceStatus.fromJson(res.data['data'] ?? res.data);
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   // ── Geofence ───────────────────────────────────────────────────────────────

//   Future<GeofenceConfig> getGeofenceConfig() async {
//     try {
//       final res = await _dio.get(AppConstants.geofenceConfig);
//       return GeofenceConfig.fromJson(res.data['data'] ?? res.data);
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   /// [imageBase64] — camera photo encoded in base64
//   /// [location]    — full address string from geocoding
//   /// [lat] / [lon] — current GPS coordinates
//   /// [remarks]     — optional remarks text
//   Future<void> markAttendance({
//     required String cardNo,
//     required String imageBase64,
//     required String location,
//     required String lat,
//     required String lon,
//     required String remarks,
//   }) async {
//     try {
//       await _dio.post(
//         AppConstants.markAttendance,
//         data: {
//           'card_no': cardNo,
//           'image_data': imageBase64,
//           'location': location,
//           'lat': lat,
//           'lon': lon,
//           'remark': remarks,
//           'punch_datetime': DateTime.now().toIso8601String(),
//         },
//       );
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   // ── Leave ──────────────────────────────────────────────────────────────────

//   Future<List<LeaveType>> getLeaveTypes() async {
//     try {
//       final res = await _dio.get(AppConstants.leaveTypes);
//       final list = res.data['data'] as List? ?? res.data as List? ?? [];
//       return list.map((e) => LeaveType.fromJson(e)).toList();
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   Future<void> submitLeaveRequest({
//     required int employeeId,
//     required String fromDate,
//     required String toDate,
//     required String reason,
//     required int leaveTypeId,
//     required String duration,
//   }) async {
//     try {
//       await _dio.post(
//         AppConstants.submitLeave,
//         data: {
//           'employee_id': employeeId,
//           'from_date': fromDate,
//           'to_date': toDate,
//           'reason': reason,
//           'leave_type_id': leaveTypeId,
//           'duration': duration,
//           'status': 'UnApproved',
//           'application_date': DateTime.now().toIso8601String().split('T')[0],
//         },
//       );
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   Future<List<LeaveHistoryItem>> getLeaveHistory() async {
//     try {
//       final res = await _dio.get(AppConstants.leaveHistory);
//       final list = res.data['data'] as List? ?? res.data as List? ?? [];
//       return list.map((e) => LeaveHistoryItem.fromJson(e)).toList();
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   // ── Reports ────────────────────────────────────────────────────────────────

//   Future<List<DailyReport>> getDailyReports({required String date}) async {
//     try {
//       final res = await _dio.get(
//         AppConstants.dailyReport,
//         queryParameters: {'date': date},
//       );
//       final list = res.data['data'] as List? ?? res.data as List? ?? [];
//       return list.map((e) => DailyReport.fromJson(e)).toList();
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }

//   Future<List<MonthlyReport>> getMonthlyReports({
//     required int month,
//     required int year,
//   }) async {
//     try {
//       final res = await _dio.get(
//         AppConstants.monthlyReport,
//         queryParameters: {'month': month, 'year': year},
//       );
//       final list = res.data['data'] as List? ?? res.data as List? ?? [];
//       return list.map((e) => MonthlyReport.fromJson(e)).toList();
//     } on DioException catch (e) {
//       throw ApiException.fromDioError(e);
//     }
//   }
// }
