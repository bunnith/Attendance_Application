import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/app_constants.dart';
import '../api/dio_client.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/employee_service.dart';
import '../services/device_service.dart';
import '../services/auto_attendance_service.dart';

// ══════════════════════════════════════════════════════════════════
// AUTH
// ══════════════════════════════════════════════════════════════════

enum AuthStatus { loading, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final AppUser? user;
  final String? error;
  final bool sessionExpired;

  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.error,
    this.sessionExpired = false,
  });

  AuthState copyWith({
    AuthStatus? status,
    AppUser? user,
    String? error,
    bool? sessionExpired,
  }) =>
      AuthState(
        status: status ?? this.status,
        user: user ?? this.user,
        error: error,
        sessionExpired: sessionExpired ?? this.sessionExpired,
      );
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthService _authService;
  final DioClient _dioClient;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  AuthNotifier(this._authService, this._dioClient) : super(const AuthState()) {
    // Register session invalidation callback
    _dioClient.onSessionInvalidated = _onSessionInvalidated;
    _checkInitialAuth();
  }

  /// Called when session is invalidated (401 response)
  void _onSessionInvalidated() {
    forceLogout(reason: 'Session expired. Please log in again.');
  }

  Future<void> _checkInitialAuth() async {
    try {
      final hasToken = await _authService.hasToken();
      if (!hasToken) {
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }

      // Validate token by calling /me
      final user = await _authService.getMe();
      await _storage.write(
          key: AppConstants.userKey, value: user.toJsonString());
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (_) {
      // Token invalid, clear and go to login
      await _authService.logout();
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> qrLogin(String qrToken) async {
    state = const AuthState(status: AuthStatus.loading);
    try {
      final result = await _authService.qrLogin(qrToken);
      final user = result['user'] as AppUser;
      await _storage.write(
          key: AppConstants.userKey, value: user.toJsonString());
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: e.toString(),
      );
    }
  }

  Future<void> logout() async {
    await _authService.logout();
    await _storage.delete(key: AppConstants.userKey);
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Force logout without calling the API (for session expiration/invalidation)
  void forceLogout({String? reason}) {
    // Don't call API logout since session is already invalid
    _storage.delete(key: AppConstants.userKey);
    _storage.delete(key: AppConstants.tokenKey);

    state = AuthState(
      status: AuthStatus.unauthenticated,
      error: reason,
      sessionExpired: true,
    );
  }

  /// Clear the session expired flag (call after showing message to user)
  void clearSessionExpiredFlag() {
    if (state.sessionExpired) {
      state = state.copyWith(sessionExpired: false, error: null);
    }
  }

  Future<void> refreshUser() async {
    try {
      final user = await _authService.getMe();
      await _storage.write(
          key: AppConstants.userKey, value: user.toJsonString());
      state = state.copyWith(user: user);
    } catch (_) {}
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final authService = ref.read(authServiceProvider);
  final dioClient = ref.read(dioClientProvider);
  return AuthNotifier(authService, dioClient);
});

// ══════════════════════════════════════════════════════════════════
// TODAY ATTENDANCE
// ══════════════════════════════════════════════════════════════════

final todayAttendanceProvider =
    FutureProvider.autoDispose<TodayAttendance>((ref) async {
  final service = ref.read(employeeServiceProvider);
  return await service.getTodayAttendance();
});

// ══════════════════════════════════════════════════════════════════
// ATTENDANCE HISTORY
// ══════════════════════════════════════════════════════════════════

final attendanceHistoryProvider =
    FutureProvider.autoDispose<PaginatedResponse<AttendanceRecord>>(
        (ref) async {
  final service = ref.read(employeeServiceProvider);
  return await service.getAttendanceHistory();
});

// ══════════════════════════════════════════════════════════════════
// LEAVES
// ══════════════════════════════════════════════════════════════════

final leavesProvider =
    FutureProvider.autoDispose<PaginatedResponse<LeaveRequest>>((ref) async {
  final service = ref.read(employeeServiceProvider);
  return await service.getLeaves();
});

// ══════════════════════════════════════════════════════════════════
// OVERTIME
// ══════════════════════════════════════════════════════════════════

final overtimeProvider =
    FutureProvider.autoDispose<PaginatedResponse<OvertimeRequest>>((ref) async {
  final service = ref.read(employeeServiceProvider);
  return await service.getOvertimeRequests();
});

// ══════════════════════════════════════════════════════════════════
// SCHEDULES
// ══════════════════════════════════════════════════════════════════

final schedulesProvider =
    FutureProvider.autoDispose<List<WorkSchedule>>((ref) async {
  final service = ref.read(employeeServiceProvider);
  return await service.getSchedules();
});

// Provider for employee's personal weekly schedule
// Pass weekStart as family parameter to fetch different weeks
final myScheduleProvider = FutureProvider.autoDispose
    .family<MyScheduleResponse, String?>((ref, weekStart) async {
  final service = ref.read(employeeServiceProvider);
  return await service.getMySchedule(weekStart: weekStart);
});

// ══════════════════════════════════════════════════════════════════
// AUTO ATTENDANCE (GEOFENCE)
// ══════════════════════════════════════════════════════════════════

/// Provider for the auto attendance service singleton
final autoAttendanceServiceProvider = Provider<AutoAttendanceService>((ref) {
  return AutoAttendanceService.instance;
});

/// Provider to manage auto attendance state
class AutoAttendanceNotifier extends StateNotifier<AutoAttendanceState> {
  final AutoAttendanceService _service;
  final EmployeeService _employeeService;
  final DeviceService _deviceService;

  AutoAttendanceNotifier(
    this._service,
    this._employeeService,
    this._deviceService,
  ) : super(const AutoAttendanceState());

  /// Initialize and start auto attendance for a user
  Future<void> startForUser(AppUser user) async {
    if (!user.canUseAutoGeofence) {
      state = const AutoAttendanceState(
        status: AutoAttendanceServiceStatus.disabled,
        message: 'Auto attendance not enabled for your account',
      );
      return;
    }

    state = const AutoAttendanceState(
      status: AutoAttendanceServiceStatus.starting,
      message: 'Starting auto attendance...',
    );

    try {
      // Initialize service if not already done
      await _service.initialize(
        employeeService: _employeeService,
        deviceService: _deviceService,
      );

      // Start for this user
      await _service.start(user);

      state = AutoAttendanceState(
        status: AutoAttendanceServiceStatus.active,
        message: 'Auto attendance is active',
        isEnabled: true,
      );
    } catch (e) {
      state = AutoAttendanceState(
        status: AutoAttendanceServiceStatus.error,
        message: 'Failed to start: ${e.toString()}',
      );
    }
  }

  /// Stop auto attendance
  Future<void> stop() async {
    await _service.stop();
    state = const AutoAttendanceState(
      status: AutoAttendanceServiceStatus.stopped,
      message: 'Auto attendance stopped',
      isEnabled: false,
    );
  }

  /// Toggle auto attendance on/off
  Future<void> toggle(AppUser user) async {
    if (state.isEnabled) {
      await stop();
    } else {
      await startForUser(user);
    }
  }
}

enum AutoAttendanceServiceStatus {
  disabled,
  starting,
  active,
  stopped,
  error,
}

class AutoAttendanceState {
  final AutoAttendanceServiceStatus status;
  final String message;
  final bool isEnabled;

  const AutoAttendanceState({
    this.status = AutoAttendanceServiceStatus.disabled,
    this.message = '',
    this.isEnabled = false,
  });
}

final autoAttendanceProvider =
    StateNotifierProvider<AutoAttendanceNotifier, AutoAttendanceState>((ref) {
  final service = ref.read(autoAttendanceServiceProvider);
  final employeeService = ref.read(employeeServiceProvider);
  final deviceService = ref.read(deviceServiceProvider);
  return AutoAttendanceNotifier(service, employeeService, deviceService);
});
