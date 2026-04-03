import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/app_constants.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/employee_service.dart';

// ══════════════════════════════════════════════════════════════════
// AUTH
// ══════════════════════════════════════════════════════════════════

enum AuthStatus { loading, authenticated, unauthenticated }

class AuthState {
  final AuthStatus status;
  final AppUser? user;
  final String? error;

  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.error,
  });

  AuthState copyWith({AuthStatus? status, AppUser? user, String? error}) =>
      AuthState(
        status: status ?? this.status,
        user: user ?? this.user,
        error: error,
      );
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthService _authService;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  AuthNotifier(this._authService) : super(const AuthState()) {
    _checkInitialAuth();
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
  return AuthNotifier(ref.read(authServiceProvider));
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
