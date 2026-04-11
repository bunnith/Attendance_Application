import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';

import '../api/app_constants.dart';
import '../models/models.dart';
import 'employee_service.dart';
import 'smart_geofence_service.dart';
import 'device_service.dart';
import 'battery_aware_service.dart';

/// Service that connects SmartGeofenceService events to the backend API.
/// This is the missing link that makes auto check-in/out actually work.
///
/// Battery-efficient design:
/// - Uses OS-level geofence (very low power)
/// - Only calls API when geofence events fire
/// - No constant polling
/// - Integrates with BatteryAwareService for power management
/// - Pauses when battery is critically low (<15%)
/// - Reduces accuracy in power save mode
class AutoAttendanceService {
  AutoAttendanceService._();
  static final AutoAttendanceService instance = AutoAttendanceService._();

  EmployeeService? _employeeService;
  DeviceService? _deviceService;

  StreamSubscription<AttendanceEvent>? _eventSubscription;
  StreamSubscription<VerifyResult>? _verifySubscription;
  StreamSubscription<PowerMode>? _powerModeSubscription;
  StreamSubscription<bool>? _motionSubscription;

  bool _isInitialized = false;
  bool _isEnabled = false;
  bool _isPausedForBattery = false;
  bool _userWantsEnabled = false; // User's preference (persisted)
  AppUser? _currentUser;

  // Notification plugin for showing check-in/out alerts
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  // Stream controllers for UI updates
  final _statusController = StreamController<AutoAttendanceStatus>.broadcast();
  final _resultController = StreamController<AutoGeofenceResult>.broadcast();

  Stream<AutoAttendanceStatus> get onStatusChange => _statusController.stream;
  Stream<AutoGeofenceResult> get onResult => _resultController.stream;

  bool get isEnabled => _isEnabled;
  bool get isInitialized => _isInitialized;
  bool get isPausedForBattery => _isPausedForBattery;
  bool get userWantsEnabled => _userWantsEnabled;

  /// Initialize the service with required dependencies
  Future<void> initialize({
    required EmployeeService employeeService,
    required DeviceService deviceService,
  }) async {
    if (_isInitialized) return;

    _employeeService = employeeService;
    _deviceService = deviceService;

    // Initialize notifications
    await _initializeNotifications();

    // Initialize battery-aware service
    await BatteryAwareService.instance.initialize();

    // Listen to power mode changes
    _powerModeSubscription = BatteryAwareService.instance.onPowerModeChange
        .listen(_onPowerModeChange);

    // Listen to motion changes (for logging/status)
    _motionSubscription =
        BatteryAwareService.instance.onMotionChange.listen(_onMotionChange);

    // Load user's preference
    _userWantsEnabled = await loadEnabledState();

    _isInitialized = true;
    debugPrint('[AutoAttendance] Service initialized');
  }

  /// Start auto attendance for a user who has auto_geofence permission
  Future<void> start(AppUser user) async {
    if (!_isInitialized) {
      debugPrint('[AutoAttendance] Cannot start - not initialized');
      return;
    }

    // Check if user has auto_geofence permission
    if (!user.canUseAutoGeofence) {
      debugPrint(
          '[AutoAttendance] User ${user.name} does not have auto_geofence permission');
      _statusController.add(AutoAttendanceStatus(
        isActive: false,
        message: 'Auto attendance is not enabled for your account',
      ));
      return;
    }

    _currentUser = user;
    _userWantsEnabled = true;
    await _saveEnabledState(true);

    // Check battery level before starting
    if (!BatteryAwareService.instance.shouldGeofenceBeActive()) {
      _isPausedForBattery = true;
      _statusController.add(AutoAttendanceStatus(
        isActive: false,
        message:
            'Auto attendance paused - battery too low (${BatteryAwareService.instance.batteryLevel}%)',
        isPausedForBattery: true,
      ));
      debugPrint('[AutoAttendance] Paused due to low battery');
      return;
    }

    // Request proper location permission (including background/always)
    final permissionGranted = await _requestAlwaysPermission();
    if (!permissionGranted) {
      _statusController.add(AutoAttendanceStatus(
        isActive: false,
        message: 'Background location permission required for auto attendance',
        requiresPermission: true,
      ));
      return;
    }

    // Fetch and cache office locations
    try {
      final locations = await _employeeService!.getLocations();
      await SmartGeofenceService.instance.updateLocations(locations);
    } catch (e) {
      debugPrint('[AutoAttendance] Failed to fetch locations: $e');
      // Continue with cached locations if available
    }

    // Subscribe to geofence events
    _eventSubscription?.cancel();
    _eventSubscription = SmartGeofenceService.instance.onAttendanceEvent
        .listen(_onGeofenceEvent);

    _verifySubscription?.cancel();
    _verifySubscription =
        SmartGeofenceService.instance.onVerifyResult.listen(_onVerifyResult);

    // Start motion detection for battery optimization
    BatteryAwareService.instance.startMotionDetection();

    // Start the geofence service
    await SmartGeofenceService.instance.start();

    _isEnabled = true;
    _isPausedForBattery = false;

    final settings = BatteryAwareService.instance.getRecommendedSettings();
    _statusController.add(AutoAttendanceStatus(
      isActive: true,
      message:
          'Auto attendance is active (${BatteryAwareService.instance.currentPowerMode.name} mode)',
      locationsCount: SmartGeofenceService.instance.officeLocations.length,
      powerMode: BatteryAwareService.instance.currentPowerMode,
      batteryLevel: BatteryAwareService.instance.batteryLevel,
    ));

    debugPrint(
        '[AutoAttendance] Started for user ${user.name} with settings: $settings');
  }

  /// Stop auto attendance
  Future<void> stop({bool userRequested = true}) async {
    _eventSubscription?.cancel();
    _verifySubscription?.cancel();
    await SmartGeofenceService.instance.stop();
    BatteryAwareService.instance.stopMotionDetection();

    _isEnabled = false;

    if (userRequested) {
      _userWantsEnabled = false;
      await _saveEnabledState(false);
      _currentUser = null;
    }

    _statusController.add(AutoAttendanceStatus(
      isActive: false,
      message:
          userRequested ? 'Auto attendance stopped' : 'Auto attendance paused',
      isPausedForBattery: !userRequested && _isPausedForBattery,
    ));

    debugPrint('[AutoAttendance] Stopped (userRequested: $userRequested)');
  }

  /// Toggle auto attendance on/off (for user settings)
  Future<void> toggle(AppUser user) async {
    if (_isEnabled || _isPausedForBattery) {
      await stop(userRequested: true);
    } else {
      await start(user);
    }
  }

  /// Handle power mode changes from BatteryAwareService
  void _onPowerModeChange(PowerMode mode) {
    debugPrint('[AutoAttendance] Power mode changed to: $mode');

    if (mode == PowerMode.ultraSave && _isEnabled) {
      // Pause geofencing to save battery
      _isPausedForBattery = true;
      stop(userRequested: false);
      _showNotification(
        title: 'Auto Attendance Paused',
        body: 'Battery is low. Will resume when charged.',
        isCheckIn: false,
      );
    } else if (mode != PowerMode.ultraSave &&
        _isPausedForBattery &&
        _userWantsEnabled &&
        _currentUser != null) {
      // Resume geofencing when battery is sufficient
      _isPausedForBattery = false;
      start(_currentUser!);
      _showNotification(
        title: 'Auto Attendance Resumed',
        body: 'Battery level restored. Auto attendance is active.',
        isCheckIn: true,
      );
    }

    // Update status with new power mode
    if (_isEnabled) {
      _statusController.add(AutoAttendanceStatus(
        isActive: true,
        message: 'Power mode: ${mode.name}',
        locationsCount: SmartGeofenceService.instance.officeLocations.length,
        powerMode: mode,
        batteryLevel: BatteryAwareService.instance.batteryLevel,
      ));
    }
  }

  /// Handle motion state changes
  void _onMotionChange(bool isStationary) {
    debugPrint(
        '[AutoAttendance] Motion state: ${isStationary ? "stationary" : "moving"}');

    // We could adjust geofence settings here based on motion,
    // but for now we just log it. The BatteryAwareService uses this
    // internally to recommend settings.
  }

  /// Handle geofence enter/exit events
  Future<void> _onGeofenceEvent(AttendanceEvent event) async {
    if (_employeeService == null || _currentUser == null) return;

    debugPrint('[AutoAttendance] Geofence event: $event');

    try {
      // Get current position for API call
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );

      // Get device ID
      final deviceId = await _deviceService?.getDeviceUuid();

      AutoGeofenceResult result;

      if (event == AttendanceEvent.entered) {
        // Call auto check-in API
        result = await _employeeService!.autoGeofenceCheckin(
          lat: position.latitude,
          lng: position.longitude,
          accuracy: position.accuracy,
          deviceId: deviceId,
        );

        if (result.isCheckedIn) {
          await _showNotification(
            title: 'Checked In',
            body:
                'You have been automatically checked in at ${result.locationName ?? "office"}',
            isCheckIn: true,
          );
        } else if (result.isWaitingMinimumStay) {
          await _showNotification(
            title: 'Arriving at Office',
            body: result.message ?? 'Waiting for minimum stay requirement',
            isCheckIn: true,
          );
        }
      } else {
        // Call auto check-out API (actually location-update with exit detection)
        result = await _employeeService!.autoGeofenceCheckout(
          lat: position.latitude,
          lng: position.longitude,
          accuracy: position.accuracy,
          deviceId: deviceId,
        );

        if (result.isExited) {
          await _showNotification(
            title: 'Left Office',
            body: result.message ??
                'Auto checkout in ${result.gracePeriodMinutes} minutes if you don\'t return',
            isCheckIn: false,
          );
        }
      }

      _resultController.add(result);
      debugPrint('[AutoAttendance] API result: $result');
    } catch (e) {
      debugPrint('[AutoAttendance] Error processing event: $e');
      _statusController.add(AutoAttendanceStatus(
        isActive: _isEnabled,
        message: 'Error: ${e.toString()}',
        hasError: true,
      ));
    }
  }

  /// Handle GPS verification results (for logging/debugging)
  void _onVerifyResult(VerifyResult result) {
    debugPrint('[AutoAttendance] GPS verify: inside=${result.insideZone}, '
        'distance=${result.distanceMeters.toStringAsFixed(0)}m, '
        'accuracy=${result.accuracyMeters.toStringAsFixed(0)}m');
  }

  /// Request "Always Allow" location permission for background geofencing
  Future<bool> _requestAlwaysPermission() async {
    // Check if location services are enabled
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('[AutoAttendance] Location services disabled');
      return false;
    }

    var permission = await Geolocator.checkPermission();

    // First, request basic permission if not granted
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        debugPrint('[AutoAttendance] Location permission denied');
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      debugPrint('[AutoAttendance] Location permission permanently denied');
      return false;
    }

    // For auto geofence, we need "always" permission on Android
    // On iOS, "whenInUse" with background mode enabled in Info.plist is sufficient
    if (permission == LocationPermission.whileInUse) {
      // Try to upgrade to always (this will show a system dialog on Android)
      // Note: On Android 10+, the user might need to manually grant "Allow all the time"
      permission = await Geolocator.requestPermission();

      // Even if we only get whileInUse, the geofence_service package can still work
      // on some devices with the foreground service notification
      debugPrint('[AutoAttendance] Permission level: $permission');
    }

    // Accept either "always" or "whileInUse" (geofence package handles the rest)
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  /// Initialize local notifications
  Future<void> _initializeNotifications() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _notifications.initialize(
      const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
    );
  }

  /// Show a local notification for check-in/out events
  Future<void> _showNotification({
    required String title,
    required String body,
    required bool isCheckIn,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'auto_attendance',
      'Auto Attendance',
      channelDescription: 'Notifications for automatic attendance check-in/out',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    await _notifications.show(
      isCheckIn ? 1 : 2,
      title,
      body,
      const NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
    );
  }

  /// Manually trigger a location update (for testing or manual refresh)
  Future<AutoGeofenceResult?> triggerLocationUpdate() async {
    if (_employeeService == null) return null;

    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );

      final deviceId = await _deviceService?.getDeviceUuid();

      final result = await _employeeService!.autoGeofenceCheckin(
        lat: position.latitude,
        lng: position.longitude,
        accuracy: position.accuracy,
        deviceId: deviceId,
      );

      _resultController.add(result);
      return result;
    } catch (e) {
      debugPrint('[AutoAttendance] Manual trigger failed: $e');
      return null;
    }
  }

  /// Save enabled state to persistent storage
  Future<void> _saveEnabledState(bool enabled) async {
    const storage = FlutterSecureStorage();
    await storage.write(
        key: 'auto_attendance_enabled', value: enabled.toString());
  }

  /// Load enabled state from persistent storage
  Future<bool> loadEnabledState() async {
    const storage = FlutterSecureStorage();
    final value = await storage.read(key: 'auto_attendance_enabled');
    return value == 'true';
  }

  void dispose() {
    _eventSubscription?.cancel();
    _verifySubscription?.cancel();
    _powerModeSubscription?.cancel();
    _motionSubscription?.cancel();
    _statusController.close();
    _resultController.close();
    BatteryAwareService.instance.dispose();
  }
}

/// Status of the auto attendance service
class AutoAttendanceStatus {
  final bool isActive;
  final String message;
  final int locationsCount;
  final bool hasError;
  final bool requiresPermission;
  final bool isPausedForBattery;
  final PowerMode? powerMode;
  final int? batteryLevel;

  AutoAttendanceStatus({
    required this.isActive,
    required this.message,
    this.locationsCount = 0,
    this.hasError = false,
    this.requiresPermission = false,
    this.isPausedForBattery = false,
    this.powerMode,
    this.batteryLevel,
  });

  @override
  String toString() =>
      'AutoAttendanceStatus(active: $isActive, message: $message, locations: $locationsCount, '
      'powerMode: $powerMode, battery: $batteryLevel%)';
}
