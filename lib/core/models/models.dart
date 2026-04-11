import 'dart:convert';

import '../api/app_constants.dart';

// ── Office Location (for geofencing) ──
class OfficeLocation {
  final int id;
  final String name;
  final String? address;
  final double latitude;
  final double longitude;
  final int radius; // in meters
  final bool isActive;
  final bool autoCheckinEnabled;
  final bool autoCheckoutEnabled;
  final List<String> allowedMethods; // ['gps', 'qr', 'wifi']

  OfficeLocation({
    required this.id,
    required this.name,
    this.address,
    required this.latitude,
    required this.longitude,
    required this.radius,
    this.isActive = true,
    this.autoCheckinEnabled = false,
    this.autoCheckoutEnabled = false,
    this.allowedMethods = const ['gps', 'qr'],
  });

  factory OfficeLocation.fromJson(Map<String, dynamic> json) => OfficeLocation(
        id: json['id'] ?? 0,
        name: json['name'] ?? '',
        address: json['address'],
        latitude: double.tryParse(json['latitude']?.toString() ?? '0') ?? 0,
        longitude: double.tryParse(json['longitude']?.toString() ?? '0') ?? 0,
        radius: json['radius'] ?? 100,
        isActive: json['is_active'] ?? true,
        autoCheckinEnabled: json['auto_checkin_enabled'] ?? false,
        autoCheckoutEnabled: json['auto_checkout_enabled'] ?? false,
        allowedMethods: (json['allowed_methods'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            ['gps', 'qr'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
        'radius': radius,
        'is_active': isActive,
        'auto_checkin_enabled': autoCheckinEnabled,
        'auto_checkout_enabled': autoCheckoutEnabled,
        'allowed_methods': allowedMethods,
      };

  String toJsonString() => jsonEncode(toJson());
  static OfficeLocation fromJsonString(String s) =>
      OfficeLocation.fromJson(jsonDecode(s));
}

// ── Push Notification ──
class PushNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic>? data;
  final bool isRead;
  final String? readAt;
  final String createdAt;

  PushNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.data,
    this.isRead = false,
    this.readAt,
    required this.createdAt,
  });

  factory PushNotification.fromJson(Map<String, dynamic> json) =>
      PushNotification(
        id: json['id'] ?? 0,
        type: json['type'] ?? '',
        title: json['title'] ?? '',
        body: json['body'] ?? '',
        data: json['data'] is Map
            ? Map<String, dynamic>.from(json['data'])
            : null,
        isRead: json['is_read'] ?? false,
        readAt: json['read_at'],
        createdAt: json['created_at'] ?? '',
      );
}

// ── User Model (matches backend formatUser response) ──
class AppUser {
  final int id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final int? companyId;
  final Map<String, dynamic>? company;
  final Map<String, dynamic>? department;
  final bool isActive;
  final String? profilePhoto;
  final bool? twoFactorEnabled;
  final List<String>
      checkinMode; // Allowed check-in methods: gps, qr, auto_geofence, etc.

  AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    required this.role,
    this.companyId,
    this.company,
    this.department,
    required this.isActive,
    this.profilePhoto,
    this.twoFactorEnabled,
    this.checkinMode = const ['gps'],
  });

  String get companyName => company?['name'] ?? '---';
  String get departmentName => department?['name'] ?? '---';
  String get initials => name
      .split(' ')
      .map((e) => e.isNotEmpty ? e[0] : '')
      .take(2)
      .join()
      .toUpperCase();

  /// Check if user is allowed to use a specific check-in method
  bool canUseMethod(String method) => checkinMode.contains(method);
  bool get canUseGps => canUseMethod('gps');
  bool get canUseQr => canUseMethod('qr');
  bool get canUseAutoGeofence => canUseMethod('auto_geofence');

  static String? _normalizeProfilePhoto(dynamic value) {
    if (value == null) return null;

    final raw = value.toString().trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;

    final apiBase = AppConstants.baseUrl.replaceAll(RegExp(r'/api$'), '');
    final path = raw.startsWith('/') ? raw.substring(1) : raw;

    if (path.startsWith('storage/')) return '$apiBase/$path';
    return '$apiBase/storage/$path';
  }

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'],
        name: json['name'] ?? '',
        email: json['email'] ?? '',
        phone: json['phone'],
        role: json['role'] ?? 'employee',
        companyId: json['company_id'],
        company: json['company'] is Map
            ? Map<String, dynamic>.from(json['company'])
            : null,
        department: json['department'] is Map
            ? Map<String, dynamic>.from(json['department'])
            : null,
        isActive: json['is_active'] ?? true,
        profilePhoto: _normalizeProfilePhoto(
          json['profile_photo'] ??
              json['profile_photo_url'] ??
              json['profile_photo_path'],
        ),
        twoFactorEnabled: json['two_factor_enabled'],
        checkinMode: json['checkin_mode'] is List
            ? List<String>.from(json['checkin_mode'])
            : const ['gps'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'role': role,
        'company_id': companyId,
        'company': company,
        'department': department,
        'is_active': isActive,
        'profile_photo': profilePhoto,
        'two_factor_enabled': twoFactorEnabled,
        'checkin_mode': checkinMode,
      };

  String toJsonString() => jsonEncode(toJson());
  static AppUser fromJsonString(String s) => AppUser.fromJson(jsonDecode(s));
}

// ── Attendance Record ──
class AttendanceRecord {
  final int id;
  final int userId;
  final String date;
  final String? checkInTime;
  final String? checkOutTime;
  final String? checkInTimeFormatted;
  final String? checkOutTimeFormatted;
  final String? status;
  final String? statusLabel;
  final String? checkInTiming; // early, on_time, late, or null
  final String? checkOutTiming; // early, over, or null
  final String? method;
  final String? hoursWorked;
  final double? totalHours;
  final String? locationName;

  AttendanceRecord({
    required this.id,
    required this.userId,
    required this.date,
    this.checkInTime,
    this.checkOutTime,
    this.checkInTimeFormatted,
    this.checkOutTimeFormatted,
    this.status,
    this.statusLabel,
    this.checkInTiming,
    this.checkOutTiming,
    this.method,
    this.hoursWorked,
    this.totalHours,
    this.locationName,
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) =>
      AttendanceRecord(
        id: json['id'] ?? 0,
        userId: json['user_id'] ?? 0,
        date: json['date'] ?? '',
        checkInTime: json['check_in_time'],
        checkOutTime: json['check_out_time'],
        checkInTimeFormatted: json['check_in_time_formatted'],
        checkOutTimeFormatted: json['check_out_time_formatted'],
        status: json['status'],
        statusLabel: json['status_label'],
        checkInTiming: json['check_in_timing'],
        checkOutTiming: json['check_out_timing'],
        method: json['check_in_method'] ?? json['method'],
        hoursWorked: json['hours_worked'],
        totalHours: json['total_hours'] != null
            ? double.tryParse(json['total_hours'].toString())
            : null,
        locationName: json['location_name'],
      );
}

// ── Today Attendance Response ──
class TodayAttendance {
  final AttendanceRecord? attendance;
  final Map<String, dynamic>? pendingExit;

  TodayAttendance({this.attendance, this.pendingExit});

  /// Formats ISO timestamp to readable time (e.g., "10:01 AM")
  String _formatTime(String? isoTime) {
    if (isoTime == null || isoTime.isEmpty) return '---';
    try {
      final dt = DateTime.parse(isoTime).toLocal();
      final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final period = dt.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $period';
    } catch (_) {
      return isoTime; // Return raw if parsing fails
    }
  }

  /// Returns formatted check-in time (prefers server-formatted, falls back to local)
  String get inTime {
    // First try to use pre-formatted time from API
    if (attendance?.checkInTimeFormatted != null) {
      return attendance!.checkInTimeFormatted!;
    }
    // Fallback to formatting locally
    return _formatTime(attendance?.checkInTime);
  }

  /// Returns formatted check-out time (prefers server-formatted, falls back to local)
  String get outTime {
    // First try to use pre-formatted time from API
    if (attendance?.checkOutTimeFormatted != null) {
      return attendance!.checkOutTimeFormatted!;
    }
    // Fallback to formatting locally
    return _formatTime(attendance?.checkOutTime);
  }

  /// Returns user-friendly status label (Present or Absent only)
  String get status {
    if (attendance == null) return 'Not Checked In';
    // Use API label or derive from status
    if (attendance!.statusLabel != null) {
      return attendance!.statusLabel!;
    }
    // Fallback to local mapping (Present or Absent only)
    final rawStatus = (attendance!.status ?? 'present').toLowerCase();
    switch (rawStatus) {
      case 'present':
        return 'Present';
      case 'absent':
        return 'Absent';
      default:
        return rawStatus.replaceAll('_', ' ').toUpperCase();
    }
  }

  /// Check-in timing: 'early', 'on_time', 'late', or null if no schedule
  String? get inTiming => attendance?.checkInTiming;

  /// Check-out timing: 'early', 'over', or null if no schedule/not checked out
  String? get outTiming => attendance?.checkOutTiming;

  /// Human-readable check-in timing label
  String? get inTimingLabel {
    switch (inTiming) {
      case 'early':
        return 'Early';
      case 'on_time':
        return 'On Time';
      case 'late':
        return 'Late';
      default:
        return null;
    }
  }

  /// Human-readable check-out timing label
  String? get outTimingLabel {
    switch (outTiming) {
      case 'early':
        return 'Early';
      case 'over':
        return 'Over';
      default:
        return null;
    }
  }

  bool get isCheckedIn => attendance?.checkInTime != null;
  bool get isCheckedOut => attendance?.checkOutTime != null;

  factory TodayAttendance.fromJson(Map<String, dynamic> json) =>
      TodayAttendance(
        attendance: json['attendance'] != null
            ? AttendanceRecord.fromJson(json['attendance'])
            : null,
        pendingExit: json['pending_exit'] is Map
            ? Map<String, dynamic>.from(json['pending_exit'])
            : null,
      );
}

// ── Leave Request ──
class LeaveRequest {
  final int id;
  final String type;
  final String startDate;
  final String endDate;
  final String? reason;
  final String status;
  final String createdAt;

  LeaveRequest({
    required this.id,
    required this.type,
    required this.startDate,
    required this.endDate,
    this.reason,
    required this.status,
    required this.createdAt,
  });

  factory LeaveRequest.fromJson(Map<String, dynamic> json) => LeaveRequest(
        id: json['id'] ?? 0,
        type: json['type'] ?? '',
        startDate: json['start_date'] ?? '',
        endDate: json['end_date'] ?? '',
        reason: json['reason'],
        status: json['status'] ?? 'pending',
        createdAt: json['created_at'] ?? '',
      );
}

// ── Overtime Request ──
class OvertimeRequest {
  final int id;
  final String date;
  final String startTime;
  final String endTime;
  final double hours;
  final String reason;
  final String status;

  OvertimeRequest({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.hours,
    required this.reason,
    required this.status,
  });

  factory OvertimeRequest.fromJson(Map<String, dynamic> json) =>
      OvertimeRequest(
        id: json['id'] ?? 0,
        date: json['date'] ?? '',
        startTime: json['start_time'] ?? '',
        endTime: json['end_time'] ?? '',
        hours: double.tryParse(json['hours']?.toString() ?? '0') ?? 0,
        reason: json['reason'] ?? '',
        status: json['status'] ?? 'pending',
      );
}

// ── Work Schedule ──
class WorkSchedule {
  final int id;
  final String name;
  final String? type;
  final Map<String, dynamic>? config;

  WorkSchedule({
    required this.id,
    required this.name,
    this.type,
    this.config,
  });

  factory WorkSchedule.fromJson(Map<String, dynamic> json) => WorkSchedule(
        id: json['id'] ?? 0,
        name: json['name'] ?? '',
        type: json['type'],
        config: json,
      );
}

// ── Schedule Day (for employee's weekly schedule) ──
class ScheduleDay {
  final String date;
  final String dayName; // Mon, Tue, Wed...
  final String dayLabel; // Monday, Tuesday...
  final String dayType; // workday, off, holiday
  final String? startTime;
  final String? endTime;
  final String? holidayName;
  final String? holidayType;

  ScheduleDay({
    required this.date,
    required this.dayName,
    required this.dayLabel,
    required this.dayType,
    this.startTime,
    this.endTime,
    this.holidayName,
    this.holidayType,
  });

  bool get isWorkday => dayType == 'workday';
  bool get isOff => dayType == 'off';
  bool get isHoliday => dayType == 'holiday';

  String get timeRange {
    if (startTime != null && endTime != null) {
      return '$startTime - $endTime';
    }
    return '';
  }

  factory ScheduleDay.fromJson(Map<String, dynamic> json) => ScheduleDay(
        date: json['date'] ?? '',
        dayName: json['day_name'] ?? '',
        dayLabel: json['day_label'] ?? '',
        dayType: json['day_type'] ?? 'off',
        startTime: json['start_time'],
        endTime: json['end_time'],
        holidayName: json['holiday_name'],
        holidayType: json['holiday_type'],
      );
}

// ── My Schedule Response ──
class MyScheduleResponse {
  final String weekStart;
  final String weekEnd;
  final String? scheduleName;
  final int? scheduleId;
  final List<ScheduleDay> days;

  MyScheduleResponse({
    required this.weekStart,
    required this.weekEnd,
    this.scheduleName,
    this.scheduleId,
    required this.days,
  });

  factory MyScheduleResponse.fromJson(Map<String, dynamic> json) =>
      MyScheduleResponse(
        weekStart: json['week_start'] ?? '',
        weekEnd: json['week_end'] ?? '',
        scheduleName: json['schedule_name'],
        scheduleId: json['schedule_id'],
        days: (json['days'] as List<dynamic>?)
                ?.map((e) => ScheduleDay.fromJson(e))
                .toList() ??
            [],
      );
}

// ── Paginated Response Helper ──
class PaginatedResponse<T> {
  final List<T> data;
  final int currentPage;
  final int lastPage;
  final int total;

  PaginatedResponse({
    required this.data,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  bool get hasMore => currentPage < lastPage;
}

// ── Auto Geofence Result (from /location-update API) ──
/// Result from the auto geofence location update API.
/// This is returned when the Flutter background service sends location updates.
class AutoGeofenceResult {
  /// Whether user is currently inside any office geofence zone
  final bool insideGeofence;

  /// The matched location details (id, name, radius) if inside
  final Map<String, dynamic>? location;

  /// Event type: 'enter', 'exit', 'enter_waiting', 'enter_pending_wifi', or null
  final String? event;

  /// Human-readable status/result message
  final String? message;

  /// Attendance record if check-in/out occurred
  final AttendanceRecord? attendance;

  /// Method used for attendance: 'gps', 'auto_geofence', 'gps_wifi', etc.
  final String? method;

  /// Grace period in minutes before auto-checkout (only on exit event)
  final int? gracePeriodMinutes;

  /// Exit time string (only on exit event)
  final String? exitTime;

  /// Minimum stay minutes required (only on enter event)
  final int? minimumStayMinutes;

  AutoGeofenceResult({
    required this.insideGeofence,
    this.location,
    this.event,
    this.message,
    this.attendance,
    this.method,
    this.gracePeriodMinutes,
    this.exitTime,
    this.minimumStayMinutes,
  });

  /// Check if this result indicates a successful check-in
  bool get isCheckedIn => event == 'enter' && attendance != null;

  /// Check if this result indicates an exit (checkout pending)
  bool get isExited => event == 'exit';

  /// Check if waiting for minimum stay requirement
  bool get isWaitingMinimumStay => event == 'enter_waiting';

  /// Check if waiting for WiFi validation
  bool get isWaitingWifi => event == 'enter_pending_wifi';

  /// Get the location name if available
  String? get locationName => location?['name'];

  /// Get the location ID if available
  int? get locationId => location?['id'];

  factory AutoGeofenceResult.fromJson(Map<String, dynamic> json) =>
      AutoGeofenceResult(
        insideGeofence: json['inside_geofence'] ?? false,
        location: json['location'] is Map
            ? Map<String, dynamic>.from(json['location'])
            : null,
        event: json['event'],
        message: json['message'],
        attendance: json['attendance'] != null
            ? AttendanceRecord.fromJson(json['attendance'])
            : null,
        method: json['method'],
        gracePeriodMinutes: json['grace_period_minutes'],
        exitTime: json['exit_time'],
        minimumStayMinutes: json['minimum_stay_minutes'],
      );

  @override
  String toString() =>
      'AutoGeofenceResult(inside: $insideGeofence, event: $event, location: $locationName, message: $message)';
}
