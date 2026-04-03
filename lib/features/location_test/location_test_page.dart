import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/api/app_colors.dart';
import '../../core/services/smart_geofence_service.dart';

class LocationTestPage extends StatefulWidget {
  const LocationTestPage({Key? key}) : super(key: key);

  @override
  State<LocationTestPage> createState() => _LocationTestPageState();
}

class _LocationTestPageState extends State<LocationTestPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  // ── Manual GPS tab state ──────────────────────────────────────────────────
  bool _isGettingGps = false;
  bool _isContinuous = false;
  Position? _position;
  double? _distanceToOffice;
  bool? _isInsideZone;
  String? _gpsError;
  final List<_GpsLog> _gpsLogs = [];

  // ── Smart Geofence tab state ──────────────────────────────────────────────
  final _service = SmartGeofenceService.instance;
  String _statusMessage = 'Service not started yet.';
  String? _geoError;
  VerifyResult? _lastVerify;
  AttendanceEvent? _lastEvent;
  List<String> _savedLogs = [];
  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _loadSavedLogs();
    _listenToService();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _isContinuous = false;
    for (final s in _subs) s.cancel();
    super.dispose();
  }

  void _listenToService() {
    _subs.add(_service.onStatusMessage.listen((msg) {
      if (mounted) setState(() => _statusMessage = msg);
    }));
    _subs.add(_service.onError.listen((err) {
      if (mounted) setState(() => _geoError = err);
    }));
    _subs.add(_service.onVerifyResult.listen((result) {
      if (mounted) setState(() => _lastVerify = result);
    }));
    _subs.add(_service.onAttendanceEvent.listen((event) {
      if (mounted) {
        setState(() => _lastEvent = event);
        _showAttendanceDialog(event);
      }
    }));
  }

  Future<void> _loadSavedLogs() async {
    final logs = await _service.getLogs();
    if (mounted) setState(() => _savedLogs = logs);
  }

  // ── Manual GPS ────────────────────────────────────────────────────────────
  Future<void> _getOnce() async {
    setState(() {
      _isGettingGps = true;
      _gpsError = null;
    });
    try {
      final p = await _fetchPosition();
      _updateGpsState(p);
    } catch (e) {
      setState(() => _gpsError = e.toString());
    } finally {
      setState(() => _isGettingGps = false);
    }
  }

  Future<void> _startContinuous() async {
    setState(() {
      _isContinuous = true;
      _gpsError = null;
    });
    try {
      await _fetchPosition(); // permission check
      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 2,
        ),
      ).listen(
        (p) {
          if (_isContinuous && mounted) _updateGpsState(p);
        },
        onError: (e) {
          if (mounted)
            setState(() {
              _gpsError = e.toString();
              _isContinuous = false;
            });
        },
      );
    } catch (e) {
      setState(() {
        _gpsError = e.toString();
        _isContinuous = false;
      });
    }
  }

  void _stopContinuous() => setState(() => _isContinuous = false);

  Future<Position> _fetchPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('GPS is OFF. Please enable location services.');
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied)
        throw Exception('Location permission denied.');
    }
    if (perm == LocationPermission.deniedForever) {
      throw Exception(
          'Permission permanently denied. Go to Settings → App → Permissions.');
    }
    return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);
  }

  void _updateGpsState(Position p) {
    final dist = _calcDist(p.latitude, p.longitude, kOfficeLat, kOfficeLon);
    final inside = dist <= kGeofenceRadius;
    final log = _GpsLog(
      time: TimeOfDay.now().format(context),
      lat: p.latitude,
      lon: p.longitude,
      accuracy: p.accuracy,
      distance: dist,
      inside: inside,
    );
    setState(() {
      _position = p;
      _distanceToOffice = dist;
      _isInsideZone = inside;
      _gpsLogs.insert(0, log);
      if (_gpsLogs.length > 20) _gpsLogs.removeLast();
    });
  }

  double _calcDist(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371000.0;
    final dLat = (lat2 - lat1) * pi / 180;
    final dLon = (lon2 - lon1) * pi / 180;
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180) *
            cos(lat2 * pi / 180) *
            sin(dLon / 2) *
            sin(dLon / 2);
    return R * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  // ── Attendance event dialog ───────────────────────────────────────────────
  void _showAttendanceDialog(AttendanceEvent event) {
    final isEnter = event == AttendanceEvent.entered;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isEnter ? Icons.login : Icons.logout,
                color: isEnter ? AppColors.success : AppColors.error, size: 64),
            const SizedBox(height: 12),
            Text(
              isEnter ? 'Arrived at Office! 🎉' : 'Left Office 👋',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              isEnter
                  ? 'You have entered the office zone.\nAttendance IN will be marked.'
                  : 'You have exited the office zone.\nAttendance OUT will be marked.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600], fontSize: 13),
            ),
            if (_lastVerify != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    _miniRow('Distance',
                        '${_lastVerify!.distanceMeters.toStringAsFixed(0)}m'),
                    _miniRow('GPS Accuracy',
                        '${_lastVerify!.accuracyMeters.toStringAsFixed(0)}m'),
                    _miniRow('Time',
                        _lastVerify!.timestamp.toString().substring(11, 19)),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isEnter ? AppColors.success : AppColors.error,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('OK', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _miniRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),
            Text(value,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.darkGrey)),
          ],
        ),
      );

  // ─────────────────────────────────────────────────────────────────────────
  // UI
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: const Text('Location Tester', style: AppTextStyles.appBar),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(icon: Icon(Icons.gps_fixed), text: 'Manual GPS'),
            Tab(icon: Icon(Icons.radar), text: 'Smart Geofence'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildManualGpsTab(),
          _buildSmartGeofenceTab(),
        ],
      ),
    );
  }

  // ── TAB 1: Manual GPS ─────────────────────────────────────────────────────
  Widget _buildManualGpsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildOfficeConfigCard(),
          const SizedBox(height: 16),
          // Buttons
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed:
                        (_isGettingGps || _isContinuous) ? null : _getOnce,
                    icon: _isGettingGps
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.my_location, color: Colors.white),
                    label: Text(_isGettingGps ? 'Getting...' : 'Get Once',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _isContinuous ? AppColors.error : Colors.teal,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isGettingGps
                        ? null
                        : (_isContinuous ? _stopContinuous : _startContinuous),
                    icon: Icon(_isContinuous ? Icons.stop : Icons.radar,
                        color: Colors.white),
                    label: Text(_isContinuous ? 'Stop' : 'Live Track',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ],
          ),
          if (_gpsError != null) ...[
            const SizedBox(height: 12),
            _buildErrorCard(_gpsError!),
          ],
          if (_position != null) ...[
            const SizedBox(height: 16),
            _buildGpsDataCard(),
            const SizedBox(height: 16),
            _buildGeofenceResultCard(),
          ],
          if (_gpsLogs.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildGpsLogCard(),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  // ── TAB 2: Smart Geofence ─────────────────────────────────────────────────
  Widget _buildSmartGeofenceTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // How it works banner
          _buildHowItWorksCard(),
          const SizedBox(height: 16),

          // Start / Stop button
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    _service.isRunning ? AppColors.error : AppColors.success,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                elevation: 4,
              ),
              onPressed: () async {
                if (_service.isRunning) {
                  await _service.stop();
                } else {
                  await _service.start();
                }
                setState(() {});
              },
              icon: Icon(
                  _service.isRunning ? Icons.stop_circle : Icons.play_circle,
                  color: Colors.white,
                  size: 24),
              label: Text(
                _service.isRunning
                    ? 'Stop Smart Geofence'
                    : 'Start Smart Geofence',
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Status card
          _buildStatusCard(),
          const SizedBox(height: 16),

          // Last event card
          if (_lastEvent != null) ...[
            _buildLastEventCard(),
            const SizedBox(height: 16),
          ],

          // Last verify result
          if (_lastVerify != null) ...[
            _buildLastVerifyCard(),
            const SizedBox(height: 16),
          ],

          // Error
          if (_geoError != null) _buildErrorCard(_geoError!),

          // Logs
          _buildSavedLogsCard(),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  // ── Shared: Office config card ────────────────────────────────────────────
  Widget _buildOfficeConfigCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.business, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Text('Office Config',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: AppColors.darkGrey)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8)),
                child: Text('Zone: ${kGeofenceRadius.toInt()}m',
                    style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _cfgRow('Lat', kOfficeLat.toString()),
          const SizedBox(height: 4),
          _cfgRow('Lon', kOfficeLon.toString()),
          const SizedBox(height: 4),
          _cfgRow('Accuracy filter', '< ${kAccuracyFilter.toInt()}m'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.withOpacity(0.4))),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Colors.amber, size: 15),
                SizedBox(width: 6),
                Expanded(
                    child: Text(
                        'Edit kOfficeLat, kOfficeLon at the top of smart_geofence_service.dart',
                        style: TextStyle(fontSize: 11, color: Colors.amber))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cfgRow(String l, String v) => Row(children: [
        SizedBox(
            width: 100,
            child: Text(l,
                style: TextStyle(color: Colors.grey[600], fontSize: 13))),
        Text(v,
            style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: AppColors.darkGrey)),
      ]);

  // ── How it works card ─────────────────────────────────────────────────────
  Widget _buildHowItWorksCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          AppColors.primary.withOpacity(0.08),
          Colors.teal.withOpacity(0.08)
        ]),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bolt, color: AppColors.primary, size: 18),
              SizedBox(width: 6),
              Text('Hybrid Smart Method',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 12),
          _stepRow('1', 'OS Geofence watches in background', '🔋 Low battery',
              Colors.green),
          const SizedBox(height: 8),
          _stepRow('2', 'Enter/Exit triggers GPS verification',
              '📍 High accuracy', Colors.blue),
          const SizedBox(height: 8),
          _stepRow('3', 'GPS confirms → mark attendance', '✅ No false alarms',
              Colors.teal),
        ],
      ),
    );
  }

  Widget _stepRow(String num, String title, String badge, Color color) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Center(
              child: Text(num,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold))),
        ),
        const SizedBox(width: 10),
        Expanded(
            child: Text(title,
                style:
                    const TextStyle(fontSize: 13, color: AppColors.darkGrey))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6)),
          child: Text(badge,
              style: TextStyle(
                  fontSize: 11, color: color, fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }

  // ── Status card ───────────────────────────────────────────────────────────
  Widget _buildStatusCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _service.isRunning ? AppColors.success : Colors.grey,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _service.isRunning ? 'ACTIVE' : 'STOPPED',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: _service.isRunning ? AppColors.success : Colors.grey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(_statusMessage,
              style: const TextStyle(
                  fontSize: 13, color: AppColors.darkGrey, height: 1.5)),
        ],
      ),
    );
  }

  // ── Last event card ───────────────────────────────────────────────────────
  Widget _buildLastEventCard() {
    final isEnter = _lastEvent == AttendanceEvent.entered;
    final color = isEnter ? AppColors.success : AppColors.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(isEnter ? Icons.login : Icons.logout, color: color, size: 36),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(isEnter ? 'ENTERED OFFICE' : 'EXITED OFFICE',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16, color: color)),
              Text('Last confirmed attendance event',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600])),
            ],
          ),
        ],
      ),
    );
  }

  // ── Last verify card ──────────────────────────────────────────────────────
  Widget _buildLastVerifyCard() {
    final r = _lastVerify!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.gps_fixed, color: Colors.blue, size: 18),
              SizedBox(width: 8),
              Text('Last GPS Verification',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppColors.darkGrey)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child: _verifyBox('Distance',
                      '${r.distanceMeters.toStringAsFixed(0)}m', Colors.blue)),
              const SizedBox(width: 10),
              Expanded(
                  child: _verifyBox(
                      'Accuracy',
                      '${r.accuracyMeters.toStringAsFixed(0)}m',
                      Colors.orange)),
              const SizedBox(width: 10),
              Expanded(
                  child: _verifyBox(
                      'Result',
                      r.insideZone ? 'INSIDE ✅' : 'OUTSIDE ❌',
                      r.insideZone ? AppColors.success : AppColors.error)),
            ],
          ),
          const SizedBox(height: 8),
          Text('Time: ${r.timestamp.toString().substring(11, 19)}',
              style: TextStyle(fontSize: 11, color: Colors.grey[500])),
        ],
      ),
    );
  }

  Widget _verifyBox(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.2))),
      child: Column(
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 10, color: color, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.bold, color: color),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  // ── Saved logs card ───────────────────────────────────────────────────────
  Widget _buildSavedLogsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history, color: AppColors.primary, size: 18),
              const SizedBox(width: 8),
              const Text('Event Log',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppColors.darkGrey)),
              const Spacer(),
              TextButton(
                onPressed: () async {
                  await _service.clearLogs();
                  _loadSavedLogs();
                },
                child: const Text('Clear', style: TextStyle(fontSize: 12)),
              ),
              TextButton(
                onPressed: _loadSavedLogs,
                child: const Text('Refresh', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const Divider(),
          if (_savedLogs.isEmpty)
            Center(
                child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                  'No events yet.\nStart the service and walk near the office.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[500], fontSize: 13)),
            ))
          else
            ..._savedLogs.take(15).map((log) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.circle,
                          size: 6, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(log,
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.darkGrey))),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  // ── GPS data card (tab 1) ─────────────────────────────────────────────────
  Widget _buildGpsDataCard() {
    final p = _position!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.gps_fixed, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Text('Your GPS Data',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: AppColors.darkGrey)),
              const Spacer(),
              if (_isContinuous)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: Colors.teal.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                            color: Colors.teal, shape: BoxShape.circle)),
                    const SizedBox(width: 4),
                    const Text('LIVE',
                        style: TextStyle(
                            fontSize: 11,
                            color: Colors.teal,
                            fontWeight: FontWeight.bold)),
                  ]),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: _gpsBox('LATITUDE', p.latitude.toStringAsFixed(6),
                    Icons.north, Colors.blue)),
            const SizedBox(width: 10),
            Expanded(
                child: _gpsBox('LONGITUDE', p.longitude.toStringAsFixed(6),
                    Icons.east, Colors.indigo)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _gpsBox('ACCURACY', '${p.accuracy.toStringAsFixed(1)}m',
                    Icons.radar, Colors.orange)),
            const SizedBox(width: 10),
            Expanded(
                child: _gpsBox('ALTITUDE', '${p.altitude.toStringAsFixed(1)}m',
                    Icons.height, Colors.purple)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _gpsBox(
                    'SPEED',
                    '${(p.speed * 3.6).toStringAsFixed(1)} km/h',
                    Icons.speed,
                    Colors.teal)),
            const SizedBox(width: 10),
            Expanded(
                child: _gpsBox('HEADING', '${p.heading.toStringAsFixed(1)}°',
                    Icons.explore, Colors.green)),
          ]),
          const SizedBox(height: 14),
          _buildAccuracyBar(p.accuracy),
        ],
      ),
    );
  }

  Widget _gpsBox(String label, String value, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: color.withOpacity(0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(0.2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 10, color: color, fontWeight: FontWeight.bold))
          ]),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.bold, color: color)),
        ]),
      );

  Widget _buildAccuracyBar(double accuracy) {
    String quality;
    Color color;
    double pct;
    if (accuracy <= 5) {
      quality = 'Excellent';
      color = Colors.green;
      pct = 1.0;
    } else if (accuracy <= 15) {
      quality = 'Good';
      color = Colors.lightGreen;
      pct = 0.75;
    } else if (accuracy <= 30) {
      quality = 'Fair';
      color = Colors.orange;
      pct = 0.5;
    } else {
      quality = 'Poor';
      color = AppColors.error;
      pct = 0.25;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('Signal Quality',
            style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500)),
        Text(quality,
            style: TextStyle(
                fontSize: 12, color: color, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
              value: pct,
              backgroundColor: Colors.grey[200],
              valueColor: AlwaysStoppedAnimation<Color>(color),
              minHeight: 8)),
    ]);
  }

  // ── Geofence result card (tab 1) ──────────────────────────────────────────
  Widget _buildGeofenceResultCard() {
    final inside = _isInsideZone!;
    final dist = _distanceToOffice!;
    final color = inside ? AppColors.success : AppColors.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withOpacity(0.3))),
          child: Column(children: [
            Icon(inside ? Icons.check_circle : Icons.cancel,
                color: color, size: 48),
            const SizedBox(height: 8),
            Text(inside ? 'INSIDE ZONE ✅' : 'OUTSIDE ZONE ❌',
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(
                inside
                    ? 'You are within the allowed radius'
                    : 'You are outside the allowed radius',
                style: TextStyle(fontSize: 13, color: color.withOpacity(0.8))),
          ]),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
              child: _distBox(
                  'Distance',
                  dist >= 1000
                      ? '${(dist / 1000).toStringAsFixed(2)}km'
                      : '${dist.toStringAsFixed(1)}m',
                  Icons.straighten,
                  Colors.blue)),
          const SizedBox(width: 10),
          Expanded(
              child: _distBox('Allowed Zone', '${kGeofenceRadius.toInt()}m',
                  Icons.radio_button_checked, AppColors.primary)),
          const SizedBox(width: 10),
          Expanded(
              child: _distBox(
                  inside ? 'Margin Left' : 'Over By',
                  '${(inside ? kGeofenceRadius - dist : dist - kGeofenceRadius).toStringAsFixed(0)}m',
                  inside ? Icons.arrow_downward : Icons.arrow_upward,
                  inside ? Colors.green : AppColors.error)),
        ]),
      ]),
    );
  }

  Widget _distBox(String label, String value, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: color.withOpacity(0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(0.2))),
        child: Column(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.bold, color: color),
              textAlign: TextAlign.center),
          Text(label,
              style: TextStyle(fontSize: 10, color: Colors.grey[600]),
              textAlign: TextAlign.center),
        ]),
      );

  // ── GPS log card (tab 1) ──────────────────────────────────────────────────
  Widget _buildGpsLogCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 3))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.history, color: AppColors.primary, size: 18),
            const SizedBox(width: 8),
            const Text('GPS Log',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: AppColors.darkGrey)),
            const Spacer(),
            TextButton(
                onPressed: () => setState(() => _gpsLogs.clear()),
                child: const Text('Clear', style: TextStyle(fontSize: 12))),
          ]),
          const Divider(),
          ..._gpsLogs.map((log) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Icon(log.inside ? Icons.check_circle : Icons.cancel,
                      color: log.inside ? AppColors.success : AppColors.error,
                      size: 15),
                  const SizedBox(width: 8),
                  Text(log.time,
                      style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w500)),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Text(
                          '${log.lat.toStringAsFixed(5)}, ${log.lon.toStringAsFixed(5)}',
                          style: const TextStyle(fontSize: 11),
                          overflow: TextOverflow.ellipsis)),
                  Text('${log.distance.toStringAsFixed(0)}m',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: log.inside
                              ? AppColors.success
                              : AppColors.error)),
                ]),
              )),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String msg) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: AppColors.error.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.error.withOpacity(0.4))),
        child: Row(children: [
          const Icon(Icons.error_outline, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
              child: Text(msg,
                  style:
                      const TextStyle(color: AppColors.error, fontSize: 13))),
        ]),
      );
}

// ── GPS log model ─────────────────────────────────────────────────────────────
class _GpsLog {
  final String time;
  final double lat, lon, accuracy, distance;
  final bool inside;
  _GpsLog(
      {required this.time,
      required this.lat,
      required this.lon,
      required this.accuracy,
      required this.distance,
      required this.inside});
}
