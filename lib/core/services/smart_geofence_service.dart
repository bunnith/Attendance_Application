import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geofence_service/geofence_service.dart'
    hide LocationPermission, LocationAccuracy;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/app_constants.dart';
import '../models/models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GEOFENCE CONFIGURATION
// ─────────────────────────────────────────────────────────────────────────────
const double kAccuracyFilter = 100.0; // ← ignore GPS if accuracy > 100m
const double kVerifyRadiusBuffer =
    20.0; // ← extra buffer for GPS verify (meters)
// ─────────────────────────────────────────────────────────────────────────────

// ── Attendance event types ────────────────────────────────────────────────────
enum AttendanceEvent { entered, exited }

// ── Result of a GPS verification ─────────────────────────────────────────────
class VerifyResult {
  final bool insideZone;
  final double distanceMeters;
  final double accuracyMeters;
  final DateTime timestamp;
  final OfficeLocation? matchedLocation;

  VerifyResult({
    required this.insideZone,
    required this.distanceMeters,
    required this.accuracyMeters,
    required this.timestamp,
    this.matchedLocation,
  });
}

// ── Smart Geofence Service ────────────────────────────────────────────────────
//
//  HOW IT WORKS (Hybrid Method with Dynamic Locations):
//  ┌─────────────────────────────────────────────────────────────────────────┐
//  │  Step 0: Fetch office locations from backend API                       │
//  │          → cache in Hive for offline use                               │
//  │                                                                         │
//  │  Step 1: OS Geofence watches in background (low power)                 │
//  │          → triggers ENTER or EXIT event for each office                │
//  │                                                                         │
//  │  Step 2: On trigger → wake up → get precise GPS                        │
//  │          → verify with high-accuracy geolocator                        │
//  │                                                                         │
//  │  Step 3: If GPS confirms → fire attendance event                       │
//  │          If GPS rejects  → ignore (false alarm)                        │
//  └─────────────────────────────────────────────────────────────────────────┘
//
class SmartGeofenceService {
  SmartGeofenceService._();
  static final SmartGeofenceService instance = SmartGeofenceService._();

  // ── Internal state ────────────────────────────────────────────────────────
  late final GeofenceService _geofenceService;
  bool _isRunning = false;
  final Map<String, GeofenceStatus> _lastStatusMap = {};
  final Map<String, DateTime> _lastEventTimeMap = {};

  // ── Office locations (fetched from API) ───────────────────────────────────
  List<OfficeLocation> _officeLocations = [];
  List<OfficeLocation> get officeLocations => _officeLocations;

  // ── Stream controllers — UI listens to these ──────────────────────────────
  final _eventController = StreamController<AttendanceEvent>.broadcast();
  final _verifyController = StreamController<VerifyResult>.broadcast();
  final _statusController = StreamController<String>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _locationsLoadedController =
      StreamController<List<OfficeLocation>>.broadcast();

  Stream<AttendanceEvent> get onAttendanceEvent => _eventController.stream;
  Stream<VerifyResult> get onVerifyResult => _verifyController.stream;
  Stream<String> get onStatusMessage => _statusController.stream;
  Stream<String> get onError => _errorController.stream;
  Stream<List<OfficeLocation>> get onLocationsLoaded =>
      _locationsLoadedController.stream;

  bool get isRunning => _isRunning;
  bool get hasLocations => _officeLocations.isNotEmpty;

  // ── Load locations from cache (Hive) ──────────────────────────────────────
  Future<List<OfficeLocation>> loadCachedLocations() async {
    try {
      final box = await Hive.openBox(AppConstants.locationsBox);
      final cached = box.get('locations');
      if (cached != null && cached is List) {
        _officeLocations = (cached as List)
            .map((e) => OfficeLocation.fromJson(Map<String, dynamic>.from(e)))
            .where((loc) => loc.isActive)
            .toList();
        _locationsLoadedController.add(_officeLocations);
        debugPrint(
            '[Geofence] Loaded ${_officeLocations.length} cached locations');
      }
      return _officeLocations;
    } catch (e) {
      debugPrint('[Geofence] Error loading cached locations: $e');
      return [];
    }
  }

  // ── Save locations to cache (Hive) ────────────────────────────────────────
  Future<void> cacheLocations(List<OfficeLocation> locations) async {
    try {
      final box = await Hive.openBox(AppConstants.locationsBox);
      await box.put('locations', locations.map((e) => e.toJson()).toList());
      debugPrint('[Geofence] Cached ${locations.length} locations');
    } catch (e) {
      debugPrint('[Geofence] Error caching locations: $e');
    }
  }

  // ── Update locations from API response ────────────────────────────────────
  Future<void> updateLocations(List<OfficeLocation> locations) async {
    final wasRunning = _isRunning;

    // Stop current geofences if running
    if (wasRunning) {
      await stop();
    }

    // Update locations list (only active ones)
    _officeLocations = locations.where((loc) => loc.isActive).toList();

    // Cache for offline use
    await cacheLocations(locations);

    // Notify listeners
    _locationsLoadedController.add(_officeLocations);

    // Restart if was running
    if (wasRunning && _officeLocations.isNotEmpty) {
      await start();
    }

    _statusController
        .add('Updated ${_officeLocations.length} office location(s)');
  }

  // ── Start the service ─────────────────────────────────────────────────────
  Future<void> start() async {
    if (_isRunning) return;

    // Load cached locations if not already loaded
    if (_officeLocations.isEmpty) {
      await loadCachedLocations();
    }

    if (_officeLocations.isEmpty) {
      _errorController
          .add('No office locations configured. Please sync with server.');
      return;
    }

    _statusController.add('Requesting location permission...');

    // 1. Check permission
    final ok = await _requestPermission();
    if (!ok) return;

    // 2. Build geofence service config
    _geofenceService = GeofenceService.instance.setup(
      interval: 5000, // check every 5 seconds
      accuracy: 100, // accuracy threshold in meters
      loiteringDelayMs: 10000, // 10s inside before DWELL fires
      statusChangeDelayMs: 2000, // wait 2s before status change fires
      useActivityRecognition: false,
      allowMockLocations: false,
      printDevLog: true,
    );

    // 3. Build geofences from office locations
    final geofences = _officeLocations
        .map((loc) => Geofence(
              id: 'office_${loc.id}',
              latitude: loc.latitude,
              longitude: loc.longitude,
              radius: [
                GeofenceRadius(
                    id: 'radius_${loc.id}', length: loc.radius.toDouble()),
              ],
            ))
        .toList();

    // 4. Attach listeners
    _geofenceService.addGeofenceStatusChangeListener(_onGeofenceStatusChanged);
    _geofenceService.addLocationChangeListener(_onLocationChanged);
    _geofenceService.addStreamErrorListener(_onStreamError);

    // 5. Start
    try {
      await _geofenceService.start(geofences);
      _isRunning = true;
      _statusController.add(
        'Smart geofence active. Watching ${_officeLocations.length} office(s):\n'
        '${_officeLocations.map((l) => "• ${l.name}").join("\n")}',
      );
      _saveLog('Service started with ${_officeLocations.length} locations');
    } catch (e) {
      _errorController.add('Failed to start: $e');
    }
  }

  // ── Stop the service ──────────────────────────────────────────────────────
  Future<void> stop() async {
    if (!_isRunning) return;
    await _geofenceService.stop();
    _geofenceService
        .removeGeofenceStatusChangeListener(_onGeofenceStatusChanged);
    _geofenceService.removeLocationChangeListener(_onLocationChanged);
    _geofenceService.removeStreamErrorListener(_onStreamError);
    _isRunning = false;
    _statusController.add('Geofence service stopped.');
    _saveLog('Service stopped');
  }

  // ── Find office location by geofence ID ───────────────────────────────────
  OfficeLocation? _findLocationByGeofenceId(String geofenceId) {
    // geofenceId format: "office_{id}"
    final idStr = geofenceId.replaceFirst('office_', '');
    final id = int.tryParse(idStr);
    if (id == null) return null;

    try {
      return _officeLocations.firstWhere((loc) => loc.id == id);
    } catch (_) {
      return null;
    }
  }

  // ── STEP 1: OS Geofence triggered ────────────────────────────────────────
  Future<void> _onGeofenceStatusChanged(
    Geofence geofence,
    GeofenceRadius radius,
    GeofenceStatus status,
    Location location,
  ) async {
    final geofenceId = geofence.id;

    // Ignore duplicate events within 30 seconds for the same geofence
    if (_lastStatusMap[geofenceId] == status &&
        _lastEventTimeMap[geofenceId] != null &&
        DateTime.now().difference(_lastEventTimeMap[geofenceId]!).inSeconds <
            30) {
      return;
    }

    _lastStatusMap[geofenceId] = status;
    _lastEventTimeMap[geofenceId] = DateTime.now();

    final officeLocation = _findLocationByGeofenceId(geofenceId);
    final locationName = officeLocation?.name ?? 'Unknown';

    if (status == GeofenceStatus.ENTER) {
      _statusController.add(
        'Geofence triggered: ENTERED "$locationName"\n'
        'Verifying with GPS...',
      );
      _saveLog('Geofence ENTER triggered for $locationName');
      await _verifyAndFire(AttendanceEvent.entered, officeLocation);
    } else if (status == GeofenceStatus.EXIT) {
      _statusController.add(
        'Geofence triggered: EXITED "$locationName"\n'
        'Verifying with GPS...',
      );
      _saveLog('Geofence EXIT triggered for $locationName');
      await _verifyAndFire(AttendanceEvent.exited, officeLocation);
    }
  }

  // ── STEP 2: GPS verification after geofence trigger ───────────────────────
  Future<void> _verifyAndFire(
      AttendanceEvent event, OfficeLocation? targetLocation) async {
    try {
      // Get high-accuracy GPS position
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      // Apply accuracy filter — ignore bad GPS readings
      if (position.accuracy > kAccuracyFilter) {
        _statusController.add(
          'GPS accuracy too low (${position.accuracy.toStringAsFixed(0)}m)\n'
          'Ignoring this reading. Waiting for better signal...',
        );
        _saveLog(
            'GPS rejected: accuracy ${position.accuracy.toStringAsFixed(0)}m');
        return;
      }

      // Find the closest office location and check if inside any
      OfficeLocation? matchedLocation;
      double minDistance = double.infinity;
      bool insideAnyZone = false;

      for (final loc in _officeLocations) {
        final distance = _calculateDistance(
          position.latitude,
          position.longitude,
          loc.latitude,
          loc.longitude,
        );

        if (distance < minDistance) {
          minDistance = distance;
          matchedLocation = loc;
        }

        // Check if inside this location's zone (with buffer)
        if (distance <= loc.radius + kVerifyRadiusBuffer) {
          insideAnyZone = true;
          if (targetLocation == null || targetLocation.id == loc.id) {
            matchedLocation = loc;
            minDistance = distance;
          }
        }
      }

      final result = VerifyResult(
        insideZone: insideAnyZone,
        distanceMeters: minDistance,
        accuracyMeters: position.accuracy,
        timestamp: DateTime.now(),
        matchedLocation: matchedLocation,
      );

      _verifyController.add(result);

      final locationName = matchedLocation?.name ?? 'office';

      // STEP 3: Confirm the event only if GPS agrees
      if (event == AttendanceEvent.entered && insideAnyZone) {
        _statusController.add(
          'GPS CONFIRMED: You entered "$locationName"!\n'
          'Distance: ${minDistance.toStringAsFixed(0)}m | '
          'Accuracy: ${position.accuracy.toStringAsFixed(0)}m',
        );
        _eventController.add(AttendanceEvent.entered);
        _saveLog(
            'CONFIRMED ENTER "$locationName" — dist: ${minDistance.toStringAsFixed(0)}m');
      } else if (event == AttendanceEvent.exited && !insideAnyZone) {
        _statusController.add(
          'GPS CONFIRMED: You exited "$locationName"!\n'
          'Distance: ${minDistance.toStringAsFixed(0)}m | '
          'Accuracy: ${position.accuracy.toStringAsFixed(0)}m',
        );
        _eventController.add(AttendanceEvent.exited);
        _saveLog(
            'CONFIRMED EXIT "$locationName" — dist: ${minDistance.toStringAsFixed(0)}m');
      } else {
        // GPS contradicts geofence trigger — false alarm
        _statusController.add(
          'False alarm ignored.\n'
          'Geofence said ${event == AttendanceEvent.entered ? "ENTER" : "EXIT"} '
          'but GPS shows distance: ${minDistance.toStringAsFixed(0)}m',
        );
        _saveLog(
            'FALSE ALARM ignored — dist: ${minDistance.toStringAsFixed(0)}m');
      }
    } catch (e) {
      _errorController.add('GPS verification failed: $e');
    }
  }

  // ── Check if currently inside any office zone ─────────────────────────────
  Future<VerifyResult?> checkCurrentPosition() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      if (_officeLocations.isEmpty) {
        return null;
      }

      OfficeLocation? matchedLocation;
      double minDistance = double.infinity;
      bool insideAnyZone = false;

      for (final loc in _officeLocations) {
        final distance = _calculateDistance(
          position.latitude,
          position.longitude,
          loc.latitude,
          loc.longitude,
        );

        if (distance < minDistance) {
          minDistance = distance;
          matchedLocation = loc;
        }

        if (distance <= loc.radius + kVerifyRadiusBuffer) {
          insideAnyZone = true;
          matchedLocation = loc;
          minDistance = distance;
          break;
        }
      }

      return VerifyResult(
        insideZone: insideAnyZone,
        distanceMeters: minDistance,
        accuracyMeters: position.accuracy,
        timestamp: DateTime.now(),
        matchedLocation: matchedLocation,
      );
    } catch (e) {
      debugPrint('[Geofence] Error checking position: $e');
      return null;
    }
  }

  // ── Location change listener (just for logging) ───────────────────────────
  void _onLocationChanged(Location location) {
    // Uncomment below to see every location update in status:
    // _statusController.add('Location update: ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}');
  }

  void _onStreamError(dynamic error) {
    _errorController.add('Stream error: $error');
  }

  // ── Permission helper ─────────────────────────────────────────────────────
  Future<bool> _requestPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _errorController.add('Location service is OFF. Please enable GPS.');
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        _errorController.add('Location permission denied.');
        return false;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      _errorController.add(
          'Location permission permanently denied.\nGo to Settings → App → Permissions.');
      return false;
    }
    return true;
  }

  // ── Haversine distance formula ────────────────────────────────────────────
  double _calculateDistance(
      double lat1, double lon1, double lat2, double lon2) {
    const R = 6371000.0;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRad(lat1)) * cos(_toRad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    return R * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  double _toRad(double deg) => deg * pi / 180;

  // ── Save log to SharedPreferences ────────────────────────────────────────
  Future<void> _saveLog(String message) async {
    final prefs = await SharedPreferences.getInstance();
    final logs = prefs.getStringList('geo_logs') ?? [];
    final entry = '${DateTime.now().toString().substring(0, 19)} | $message';
    logs.insert(0, entry);
    if (logs.length > 50) logs.removeLast();
    await prefs.setStringList('geo_logs', logs);
  }

  Future<List<String>> getLogs() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('geo_logs') ?? [];
  }

  Future<void> clearLogs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('geo_logs');
  }

  void dispose() {
    _eventController.close();
    _verifyController.close();
    _statusController.close();
    _errorController.close();
    _locationsLoadedController.close();
  }
}
