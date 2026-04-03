import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/api/app_colors.dart';
import '../../core/providers/providers.dart';
import '../../core/services/employee_service.dart';
import '../../core/services/device_service.dart';

class GeoPunchPage extends ConsumerStatefulWidget {
  const GeoPunchPage({Key? key}) : super(key: key);

  @override
  ConsumerState<GeoPunchPage> createState() => _GeoPunchPageState();
}

class _GeoPunchPageState extends ConsumerState<GeoPunchPage>
    with WidgetsBindingObserver {
  // GPS state
  bool _isMarking = false;
  bool _marked = false;
  bool _loadingLocation = true;
  String _address = 'Getting location...';
  double? _lat;
  double? _lng;
  double? _accuracy;
  String? _error;
  String? _errorType;

  // Selected method tab
  String _selectedMethod = 'gps';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Determine default selected method based on user permissions
    final user = ref.read(authProvider).user;
    if (user != null) {
      if (user.canUseGps) {
        _selectedMethod = 'gps';
        _getLocation();
      } else if (user.canUseQr) {
        _selectedMethod = 'qr';
      }
    } else {
      _getLocation();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _error != null &&
        !_loadingLocation &&
        _selectedMethod == 'gps') {
      _getLocation();
    }
  }

  Future<void> _getLocation() async {
    setState(() {
      _loadingLocation = true;
      _error = null;
      _errorType = null;
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _error = 'Location services are disabled.';
          _errorType = 'service_disabled';
          _loadingLocation = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() {
            _error = 'Location permission denied.';
            _errorType = 'permission_denied';
            _loadingLocation = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _error =
              'Location permission permanently denied. Enable in settings.';
          _errorType = 'permission_denied_forever';
          _loadingLocation = false;
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _lat = position.latitude;
        _lng = position.longitude;
        _accuracy = position.accuracy;
        _address =
            'Lat: ${_lat!.toStringAsFixed(6)}, Lng: ${_lng!.toStringAsFixed(6)}';
        _loadingLocation = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Failed to get location: $e';
        _errorType = 'other';
        _loadingLocation = false;
      });
    }
  }

  Future<void> _markGpsAttendance() async {
    if (_lat == null || _lng == null) return;
    setState(() => _isMarking = true);

    try {
      final service = ref.read(employeeServiceProvider);
      final device = ref.read(deviceServiceProvider);
      final deviceId = await device.getDeviceUuid();

      await service.gpsCheckIn(
        lat: _lat!,
        lng: _lng!,
        accuracy: _accuracy,
        deviceId: deviceId,
      );

      if (mounted) {
        setState(() {
          _isMarking = false;
          _marked = true;
        });
        ref.invalidate(todayAttendanceProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Attendance marked successfully!'),
              backgroundColor: AppColors.success),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isMarking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(e.toString()), backgroundColor: AppColors.error),
        );
      }
    }
  }

  void _openQrScanner() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _QrScannerPage(
          onScanned: (qrToken) async {
            Navigator.pop(context);
            await _markQrAttendance(qrToken);
          },
        ),
      ),
    );
  }

  Future<void> _markQrAttendance(String qrToken) async {
    setState(() => _isMarking = true);

    try {
      final service = ref.read(employeeServiceProvider);
      final device = ref.read(deviceServiceProvider);
      final deviceId = await device.getDeviceUuid();

      // Get current location for QR check-in (optional but recommended)
      double? lat, lng, accuracy;
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        ).timeout(const Duration(seconds: 5));
        lat = position.latitude;
        lng = position.longitude;
        accuracy = position.accuracy;
      } catch (_) {
        // Location is optional for QR check-in
      }

      await service.qrCheckIn(
        qrToken: qrToken,
        lat: lat,
        lng: lng,
        accuracy: accuracy,
        deviceId: deviceId,
      );

      if (mounted) {
        setState(() {
          _isMarking = false;
          _marked = true;
        });
        ref.invalidate(todayAttendanceProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('QR Check-in successful!'),
              backgroundColor: AppColors.success),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isMarking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(e.toString()), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final canUseGps = user?.canUseGps ?? true;
    final canUseQr = user?.canUseQr ?? false;
    final now = DateFormat('MMM dd, yyyy  hh:mm a').format(DateTime.now());

    // If user can't use any method, show message
    if (!canUseGps && !canUseQr) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.block, size: 64, color: Colors.grey[400]),
              const SizedBox(height: 16),
              Text(
                'No Check-in Methods Available',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Contact your administrator to enable check-in methods for your account.',
                style: TextStyle(color: Colors.grey[500]),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Method tabs (only if both methods available)
          if (canUseGps && canUseQr) ...[
            _buildMethodTabs(canUseGps, canUseQr),
            const SizedBox(height: 16),
          ],

          // GPS Check-in Section
          if (_selectedMethod == 'gps' && canUseGps) ...[
            _buildGpsSection(now),
          ],

          // QR Check-in Section
          if (_selectedMethod == 'qr' && canUseQr) ...[
            _buildQrSection(),
          ],
        ],
      ),
    );
  }

  Widget _buildMethodTabs(bool canUseGps, bool canUseQr) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          if (canUseGps)
            Expanded(
              child: _buildTabButton(
                icon: Icons.my_location,
                label: 'GPS',
                isSelected: _selectedMethod == 'gps',
                onTap: () {
                  setState(() => _selectedMethod = 'gps');
                  if (_lat == null && _error == null) _getLocation();
                },
              ),
            ),
          if (canUseQr)
            Expanded(
              child: _buildTabButton(
                icon: Icons.qr_code_scanner,
                label: 'QR Code',
                isSelected: _selectedMethod == 'qr',
                onTap: () => setState(() => _selectedMethod = 'qr'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? Colors.white : Colors.grey[600],
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isSelected ? Colors.white : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGpsSection(String now) {
    return Column(
      children: [
        // Location visual
        Container(
          height: 200,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: const Color(0xFFE8F0FE),
            border: Border.all(color: AppColors.primary.withOpacity(0.3)),
          ),
          child: Center(
            child: _loadingLocation
                ? const CircularProgressIndicator()
                : _error != null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.location_off,
                              color: AppColors.error, size: 48),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(_error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: AppColors.error, fontSize: 13)),
                          ),
                          const SizedBox(height: 12),
                          if (_errorType == 'service_disabled')
                            OutlinedButton.icon(
                              onPressed: () async {
                                await Geolocator.openLocationSettings();
                              },
                              icon: const Icon(Icons.settings, size: 18),
                              label: const Text('Open Location Settings'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side:
                                    const BorderSide(color: AppColors.primary),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          if (_errorType == 'permission_denied_forever')
                            OutlinedButton.icon(
                              onPressed: () async {
                                await openAppSettings();
                              },
                              icon: const Icon(Icons.settings, size: 18),
                              label: const Text('Open App Settings'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                side:
                                    const BorderSide(color: AppColors.primary),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          TextButton(
                              onPressed: _getLocation,
                              child: const Text('Retry')),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.location_on,
                              color: AppColors.primary, size: 48),
                          const SizedBox(height: 4),
                          const Text('Your Location',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary)),
                          if (_accuracy != null)
                            Text('Accuracy: ${_accuracy!.toStringAsFixed(1)}m',
                                style: TextStyle(
                                    color: Colors.grey[600], fontSize: 12)),
                        ],
                      ),
          ),
        ),
        const SizedBox(height: 16),

        // Location info
        Container(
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
            children: [
              Row(
                children: [
                  const Icon(Icons.location_on,
                      color: AppColors.primary, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(_address,
                          style: const TextStyle(
                              fontWeight: FontWeight.w500, fontSize: 13))),
                ],
              ),
              const SizedBox(height: 8),
              Text(now,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppColors.darkGrey)),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // GPS Check-in Button
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _marked ? AppColors.success : AppColors.primary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              elevation: 4,
            ),
            onPressed:
                (_isMarking || _marked || _loadingLocation || _error != null)
                    ? null
                    : _markGpsAttendance,
            icon: _isMarking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : Icon(_marked ? Icons.check : Icons.my_location,
                    color: Colors.white),
            label: Text(
              _isMarking
                  ? 'Checking in...'
                  : _marked
                      ? 'Checked In!'
                      : 'GPS Check-In',
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildQrSection() {
    return Column(
      children: [
        // QR visual
        Container(
          height: 250,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: const Color(0xFFF3E8FF),
            border: Border.all(color: Colors.purple.withOpacity(0.3)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code_2,
                  size: 80, color: Colors.purple.withOpacity(0.6)),
              const SizedBox(height: 16),
              const Text(
                'Scan QR Code',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: Colors.purple,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'Scan the QR code at your office location to check in',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.purple[300],
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // QR Scan Button
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _marked ? AppColors.success : Colors.purple,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              elevation: 4,
            ),
            onPressed: (_isMarking || _marked) ? null : _openQrScanner,
            icon: _isMarking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : Icon(_marked ? Icons.check : Icons.qr_code_scanner,
                    color: Colors.white),
            label: Text(
              _isMarking
                  ? 'Checking in...'
                  : _marked
                      ? 'Checked In!'
                      : 'Scan QR Code',
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white),
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// QR Scanner Page
class _QrScannerPage extends StatefulWidget {
  final Function(String) onScanned;

  const _QrScannerPage({required this.onScanned});

  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  MobileScannerController? _controller;
  bool _hasScanned = false;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasScanned) return;

    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      final String? code = barcode.rawValue;
      if (code != null && code.isNotEmpty) {
        setState(() => _hasScanned = true);
        widget.onScanned(code);
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title:
            const Text('Scan QR Code', style: TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on, color: Colors.white),
            onPressed: () => _controller?.toggleTorch(),
          ),
          IconButton(
            icon: const Icon(Icons.flip_camera_ios, color: Colors.white),
            onPressed: () => _controller?.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),
          // Overlay with scanning frame
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          // Instructions
          Positioned(
            bottom: 80,
            left: 0,
            right: 0,
            child: Text(
              'Point camera at the QR code',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withOpacity(0.8),
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
