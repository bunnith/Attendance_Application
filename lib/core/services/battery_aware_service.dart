import 'dart:async';
import 'package:flutter/material.dart';
import 'package:battery_plus/battery_plus.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'dart:math';

/// Service that monitors battery state and device motion to optimize
/// geofencing behavior for maximum battery efficiency.
///
/// Battery Efficiency Strategy:
/// ┌─────────────────────────────────────────────────────────────────────────┐
/// │  Battery > 30%  → Normal mode: OS geofence + GPS verify on events      │
/// │  Battery 15-30% → Power save: Reduce GPS accuracy, increase intervals  │
/// │  Battery < 15%  → Ultra save: Pause geofencing until charged           │
/// │                                                                         │
/// │  Motion Detection:                                                      │
/// │  - If device stationary for 5+ min → reduce location polling           │
/// │  - If significant motion detected → resume normal polling              │
/// └─────────────────────────────────────────────────────────────────────────┘
class BatteryAwareService {
  BatteryAwareService._();
  static final BatteryAwareService instance = BatteryAwareService._();

  final Battery _battery = Battery();

  // State
  int _batteryLevel = 100;
  BatteryState _batteryState = BatteryState.unknown;
  PowerMode _currentPowerMode = PowerMode.normal;
  bool _isStationary = false;
  DateTime? _lastSignificantMotion;

  // Motion detection
  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  final List<double> _recentAccelerations = [];
  static const int _motionSampleSize = 20;
  static const double _motionThreshold = 0.5; // m/s² change to detect motion
  Timer? _stationaryTimer;

  // Streams for UI
  final _powerModeController = StreamController<PowerMode>.broadcast();
  final _batteryController = StreamController<BatteryInfo>.broadcast();
  final _motionController = StreamController<bool>.broadcast();

  Stream<PowerMode> get onPowerModeChange => _powerModeController.stream;
  Stream<BatteryInfo> get onBatteryChange => _batteryController.stream;
  Stream<bool> get onMotionChange => _motionController.stream;

  int get batteryLevel => _batteryLevel;
  BatteryState get batteryState => _batteryState;
  PowerMode get currentPowerMode => _currentPowerMode;
  bool get isStationary => _isStationary;
  bool get isCharging =>
      _batteryState == BatteryState.charging ||
      _batteryState == BatteryState.full;

  /// Initialize the service and start monitoring
  Future<void> initialize() async {
    // Get initial battery level
    _batteryLevel = await _battery.batteryLevel;
    _batteryState = await _battery.batteryState;
    _updatePowerMode();

    // Listen to battery state changes
    _battery.onBatteryStateChanged.listen((state) {
      _batteryState = state;
      _updatePowerMode();
      _notifyBatteryChange();
    });

    // Periodically check battery level (every 5 minutes)
    Timer.periodic(const Duration(minutes: 5), (_) async {
      _batteryLevel = await _battery.batteryLevel;
      _updatePowerMode();
      _notifyBatteryChange();
    });

    debugPrint(
        '[BatteryAware] Initialized: level=$_batteryLevel%, state=$_batteryState');
  }

  /// Start motion detection using accelerometer
  void startMotionDetection() {
    _accelerometerSubscription?.cancel();
    _recentAccelerations.clear();

    _accelerometerSubscription = accelerometerEventStream(
      samplingPeriod: const Duration(milliseconds: 500),
    ).listen((event) {
      final magnitude =
          sqrt(event.x * event.x + event.y * event.y + event.z * event.z);

      _recentAccelerations.add(magnitude);
      if (_recentAccelerations.length > _motionSampleSize) {
        _recentAccelerations.removeAt(0);
      }

      if (_recentAccelerations.length >= _motionSampleSize) {
        _analyzeMotion();
      }
    });

    debugPrint('[BatteryAware] Motion detection started');
  }

  /// Stop motion detection
  void stopMotionDetection() {
    _accelerometerSubscription?.cancel();
    _accelerometerSubscription = null;
    _stationaryTimer?.cancel();
    _stationaryTimer = null;
    _recentAccelerations.clear();
    debugPrint('[BatteryAware] Motion detection stopped');
  }

  /// Analyze accelerometer data to detect motion
  void _analyzeMotion() {
    if (_recentAccelerations.length < _motionSampleSize) return;

    // Calculate variance of accelerometer readings
    final mean = _recentAccelerations.reduce((a, b) => a + b) /
        _recentAccelerations.length;
    final variance = _recentAccelerations
            .map((x) => pow(x - mean, 2))
            .reduce((a, b) => a + b) /
        _recentAccelerations.length;

    final isMoving = variance > _motionThreshold;

    if (isMoving) {
      // Significant motion detected
      if (_isStationary) {
        _isStationary = false;
        _motionController.add(false);
        debugPrint('[BatteryAware] Motion detected - resuming normal mode');
      }
      _lastSignificantMotion = DateTime.now();
      _stationaryTimer?.cancel();

      // Start timer to detect when device becomes stationary
      _stationaryTimer = Timer(const Duration(minutes: 5), () {
        if (_lastSignificantMotion != null &&
            DateTime.now().difference(_lastSignificantMotion!).inMinutes >= 5) {
          _isStationary = true;
          _motionController.add(true);
          debugPrint('[BatteryAware] Device stationary for 5+ minutes');
        }
      });
    }
  }

  /// Update power mode based on battery level and state
  void _updatePowerMode() {
    PowerMode newMode;

    if (isCharging) {
      // When charging, always use normal mode
      newMode = PowerMode.normal;
    } else if (_batteryLevel < 15) {
      // Critical battery - ultra power save
      newMode = PowerMode.ultraSave;
    } else if (_batteryLevel < 30) {
      // Low battery - power save mode
      newMode = PowerMode.powerSave;
    } else {
      // Normal battery level
      newMode = PowerMode.normal;
    }

    if (newMode != _currentPowerMode) {
      _currentPowerMode = newMode;
      _powerModeController.add(newMode);
      debugPrint(
          '[BatteryAware] Power mode changed to: $newMode (battery: $_batteryLevel%)');
    }
  }

  void _notifyBatteryChange() {
    _batteryController.add(BatteryInfo(
      level: _batteryLevel,
      state: _batteryState,
      powerMode: _currentPowerMode,
    ));
  }

  /// Check if geofencing should be active based on battery state
  bool shouldGeofenceBeActive() {
    // Ultra save mode: pause geofencing
    if (_currentPowerMode == PowerMode.ultraSave && !isCharging) {
      return false;
    }
    return true;
  }

  /// Get recommended GPS accuracy based on power mode and motion state
  GeofenceSettings getRecommendedSettings() {
    switch (_currentPowerMode) {
      case PowerMode.normal:
        return GeofenceSettings(
          accuracy: GpsAccuracy.high,
          intervalMs: 5000,
          distanceFilter: 10,
          verifyOnEvents: true,
        );
      case PowerMode.powerSave:
        return GeofenceSettings(
          accuracy: _isStationary ? GpsAccuracy.low : GpsAccuracy.medium,
          intervalMs: _isStationary ? 30000 : 15000,
          distanceFilter: _isStationary ? 50 : 25,
          verifyOnEvents: true, // Still verify, but less frequently
        );
      case PowerMode.ultraSave:
        return GeofenceSettings(
          accuracy: GpsAccuracy.low,
          intervalMs: 60000,
          distanceFilter: 100,
          verifyOnEvents: false, // Skip GPS verification to save battery
        );
    }
  }

  void dispose() {
    _accelerometerSubscription?.cancel();
    _stationaryTimer?.cancel();
    _powerModeController.close();
    _batteryController.close();
    _motionController.close();
  }
}

/// Power mode based on battery level
enum PowerMode {
  normal, // Battery > 30%: Full functionality
  powerSave, // Battery 15-30%: Reduced accuracy/frequency
  ultraSave, // Battery < 15%: Minimal/paused
}

/// GPS accuracy level
enum GpsAccuracy {
  high, // Best accuracy (more battery)
  medium, // Balanced
  low, // Coarse location (saves battery)
}

/// Recommended geofence settings based on power mode
class GeofenceSettings {
  final GpsAccuracy accuracy;
  final int intervalMs;
  final int distanceFilter;
  final bool verifyOnEvents;

  GeofenceSettings({
    required this.accuracy,
    required this.intervalMs,
    required this.distanceFilter,
    required this.verifyOnEvents,
  });

  @override
  String toString() =>
      'GeofenceSettings(accuracy: $accuracy, interval: ${intervalMs}ms, '
      'distanceFilter: ${distanceFilter}m, verify: $verifyOnEvents)';
}

/// Battery information for UI display
class BatteryInfo {
  final int level;
  final BatteryState state;
  final PowerMode powerMode;

  BatteryInfo({
    required this.level,
    required this.state,
    required this.powerMode,
  });

  String get stateText {
    switch (state) {
      case BatteryState.charging:
        return 'Charging';
      case BatteryState.discharging:
        return 'Discharging';
      case BatteryState.full:
        return 'Full';
      case BatteryState.connectedNotCharging:
        return 'Connected';
      case BatteryState.unknown:
        return 'Unknown';
    }
  }

  String get powerModeText {
    switch (powerMode) {
      case PowerMode.normal:
        return 'Normal';
      case PowerMode.powerSave:
        return 'Power Save';
      case PowerMode.ultraSave:
        return 'Ultra Save';
    }
  }
}
