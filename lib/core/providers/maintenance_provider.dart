import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/dio_client.dart';
import '../api/app_constants.dart';

/// Maintenance state model
class MaintenanceState {
  final bool isActive;
  final String message;
  final String? endAt;
  final bool isChecking;
  final bool isGraceful;
  final int retryCountdown;
  final bool isPolling;

  const MaintenanceState({
    this.isActive = false,
    this.message = '',
    this.endAt,
    this.isChecking = false,
    this.isGraceful = false,
    this.retryCountdown = 0,
    this.isPolling = false,
  });

  MaintenanceState copyWith({
    bool? isActive,
    String? message,
    String? endAt,
    bool? isChecking,
    bool? isGraceful,
    int? retryCountdown,
    bool? isPolling,
  }) {
    return MaintenanceState(
      isActive: isActive ?? this.isActive,
      message: message ?? this.message,
      endAt: endAt ?? this.endAt,
      isChecking: isChecking ?? this.isChecking,
      isGraceful: isGraceful ?? this.isGraceful,
      retryCountdown: retryCountdown ?? this.retryCountdown,
      isPolling: isPolling ?? this.isPolling,
    );
  }
}

/// Maintenance state notifier with polling and auto-retry countdown
class MaintenanceNotifier extends StateNotifier<MaintenanceState> {
  final DioClient _dioClient;

  /// Timer for periodic polling (every 60 seconds)
  Timer? _pollingTimer;

  /// Timer for countdown (every 1 second)
  Timer? _countdownTimer;

  /// Default countdown duration in seconds
  static const int defaultCountdown = 30;

  /// Polling interval in seconds
  static const int pollingInterval = 60;

  MaintenanceNotifier(this._dioClient) : super(const MaintenanceState());

  /// Start polling for maintenance status every 60 seconds
  void startPolling() {
    if (state.isPolling) return; // Already polling

    state = state.copyWith(isPolling: true);

    // Check immediately
    checkMaintenanceStatus();

    // Then check every 60 seconds
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(
      const Duration(seconds: pollingInterval),
      (_) => checkMaintenanceStatus(),
    );
  }

  /// Stop polling
  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    state = state.copyWith(isPolling: false, retryCountdown: 0);
  }

  /// Start the auto-retry countdown (30 seconds)
  void startCountdown() {
    _countdownTimer?.cancel();
    state = state.copyWith(retryCountdown: defaultCountdown);

    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        final newCountdown = state.retryCountdown - 1;

        if (newCountdown <= 0) {
          timer.cancel();
          state = state.copyWith(retryCountdown: 0);
          // Auto-retry when countdown reaches 0
          checkMaintenanceStatus().then((isActive) {
            if (isActive) {
              // Still in maintenance, restart countdown
              startCountdown();
            }
          });
        } else {
          state = state.copyWith(retryCountdown: newCountdown);
        }
      },
    );
  }

  /// Reset countdown (e.g., when user manually taps retry)
  void resetCountdown() {
    _countdownTimer?.cancel();
    state = state.copyWith(retryCountdown: 0);
  }

  /// Check maintenance status from the public endpoint
  Future<bool> checkMaintenanceStatus() async {
    state = state.copyWith(isChecking: true);

    try {
      final response = await _dioClient.dio.get('/maintenance/status');
      final data = response.data;

      if (data['maintenance_mode'] == true && data['is_affected'] != false) {
        // Check if this employee's company is affected
        // The backend handles this based on the employee's company_id
        final wasActive = state.isActive;

        state = MaintenanceState(
          isActive: true,
          message:
              data['maintenance_message'] ?? 'System is under maintenance.',
          endAt: data['maintenance_end'],
          isChecking: false,
          isGraceful: data['is_graceful'] == true,
          retryCountdown: state.retryCountdown,
          isPolling: state.isPolling,
        );

        // Start countdown if just became active
        if (!wasActive && state.retryCountdown == 0) {
          startCountdown();
        }

        return true;
      } else {
        // Maintenance ended
        final wasActive = state.isActive;

        state = MaintenanceState(
          isActive: false,
          isChecking: false,
          isPolling: state.isPolling,
        );

        // Stop countdown if maintenance ended
        if (wasActive) {
          resetCountdown();
        }

        return false;
      }
    } catch (e) {
      // If we can't check, keep current state but mark as not checking
      state = state.copyWith(isChecking: false);
      return state.isActive;
    }
  }

  /// Set maintenance state from 503 response
  void setMaintenanceFromResponse(Map<String, dynamic> data) {
    final wasActive = state.isActive;

    state = MaintenanceState(
      isActive: true,
      message: data['message'] ?? 'System is under maintenance.',
      endAt: data['maintenance_end'],
      isChecking: false,
      isGraceful: data['is_graceful'] == true,
      retryCountdown: state.retryCountdown,
      isPolling: state.isPolling,
    );

    // Start countdown if just became active
    if (!wasActive && state.retryCountdown == 0) {
      startCountdown();
    }
  }

  /// Clear maintenance state
  void clearMaintenance() {
    resetCountdown();
    state = MaintenanceState(
      isActive: false,
      isChecking: false,
      isPolling: state.isPolling,
    );
  }

  /// Format end time for display
  String? get formattedEndTime {
    if (state.endAt == null) return null;
    try {
      final date = DateTime.parse(state.endAt!);
      // Format: "Sat, Apr 4, 10:30 AM"
      final weekday = _weekdayName(date.weekday);
      final month = _monthName(date.month);
      final hour =
          date.hour > 12 ? date.hour - 12 : (date.hour == 0 ? 12 : date.hour);
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';
      return '$weekday, $month ${date.day}, $hour:$minute $period';
    } catch (_) {
      return state.endAt;
    }
  }

  /// Format countdown for display (e.g., "0:30")
  String get formattedCountdown {
    final seconds = state.retryCountdown;
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String _weekdayName(int weekday) {
    const names = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[weekday];
  }

  String _monthName(int month) {
    const names = [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return names[month];
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }
}

/// Maintenance provider
final maintenanceProvider =
    StateNotifierProvider<MaintenanceNotifier, MaintenanceState>((ref) {
  final dioClient = ref.read(dioClientProvider);
  return MaintenanceNotifier(dioClient);
});
