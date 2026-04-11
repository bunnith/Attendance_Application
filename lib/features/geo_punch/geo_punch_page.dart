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
import '../../widgets/success_dialog.dart';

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

    // Listen for user data changes (e.g., when admin updates checkin_mode)
    ref.listenManual(authProvider, (previous, next) {
      if (previous?.user?.checkinMode != next.user?.checkinMode) {
        final user = next.user;
        if (user != null) {
          // Update selected method if current one is no longer available
          if (_selectedMethod == 'gps' && !user.canUseGps) {
            if (user.canUseQr) {
              setState(() => _selectedMethod = 'qr');
            }
          } else if (_selectedMethod == 'qr' && !user.canUseQr) {
            if (user.canUseGps) {
              setState(() {
                _selectedMethod = 'gps';
                _getLocation();
              });
            }
          }
          // If new method became available and we had none before
          else if (_selectedMethod == 'gps' &&
              !previous!.user!.canUseGps &&
              user.canUseGps) {
            setState(() => _getLocation());
          } else if (_selectedMethod == 'qr' &&
              !previous!.user!.canUseQr &&
              user.canUseQr) {
            setState(() {});
          }
        }
      }
    });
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
        CheckInSuccessDialog.show(
          context,
          time: formatCurrentTime(),
          method: 'GPS',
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
        CheckInSuccessDialog.show(
          context,
          time: formatCurrentTime(),
          method: 'QR Code',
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

    // Auto-correct selected method if current one is no longer valid
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_selectedMethod == 'gps' && !canUseGps && canUseQr) {
        setState(() => _selectedMethod = 'qr');
      } else if (_selectedMethod == 'qr' && !canUseQr && canUseGps) {
        setState(() {
          _selectedMethod = 'gps';
          if (_lat == null && _error == null) _getLocation();
        });
      }
    });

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

          // If only GPS is available (no tabs), show GPS section
          if (!canUseQr && canUseGps && _selectedMethod != 'gps') ...[
            _buildGpsSection(now),
          ],

          // If only QR is available (no tabs), show QR section
          if (!canUseGps && canUseQr && _selectedMethod != 'qr') ...[
            _buildQrSection(),
          ],
        ],
      ),
    );
  }

  Widget _buildMethodTabs(bool canUseGps, bool canUseQr) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.grey[200]!,
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          if (canUseGps)
            Expanded(
              child: _buildTabButton(
                icon: Icons.my_location_rounded,
                label: 'GPS',
                isSelected: _selectedMethod == 'gps',
                onTap: () {
                  setState(() => _selectedMethod = 'gps');
                  if (_lat == null && _error == null) _getLocation();
                },
              ),
            ),
          if (canUseGps && canUseQr) const SizedBox(width: 8),
          if (canUseQr)
            Expanded(
              child: _buildTabButton(
                icon: Icons.qr_code_scanner_rounded,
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 22,
              color: isSelected ? Colors.white : Colors.grey[600],
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: isSelected ? Colors.white : Colors.grey[600],
                letterSpacing: 0.2,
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
        // Modern location status card
        Container(
          height: 240,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.primary.withOpacity(0.08),
                AppColors.primary.withOpacity(0.03),
              ],
            ),
            border: Border.all(
              color: AppColors.primary.withOpacity(0.2),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.08),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Center(
            child: _loadingLocation
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(
                        color: AppColors.primary,
                        strokeWidth: 3,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Getting your location...',
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  )
                : _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppColors.error.withOpacity(0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.location_off_rounded,
                                color: AppColors.error,
                                size: 48,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.error,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (_errorType == 'service_disabled')
                              ElevatedButton.icon(
                                onPressed: () async {
                                  await Geolocator.openLocationSettings();
                                },
                                icon: const Icon(Icons.settings_rounded,
                                    size: 18),
                                label: const Text('Open Location Settings'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            if (_errorType == 'permission_denied_forever')
                              ElevatedButton.icon(
                                onPressed: () async {
                                  await openAppSettings();
                                },
                                icon: const Icon(Icons.settings_rounded,
                                    size: 18),
                                label: const Text('Open App Settings'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            if (_errorType != 'service_disabled' &&
                                _errorType != 'permission_denied_forever')
                              TextButton.icon(
                                onPressed: _getLocation,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Retry'),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                ),
                              ),
                          ],
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withOpacity(0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.location_on_rounded,
                              color: AppColors.primary,
                              size: 56,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Location Acquired',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (_accuracy != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.success.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: AppColors.success.withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.gps_fixed_rounded,
                                    size: 14,
                                    color: AppColors.success,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Accuracy: ${_accuracy!.toStringAsFixed(1)}m',
                                    style: const TextStyle(
                                      color: AppColors.success,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
          ),
        ),
        const SizedBox(height: 18),

        // Location details card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.grey[200]!,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.pin_drop_rounded,
                      color: AppColors.primary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _address,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: AppColors.darkGrey,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.access_time_rounded,
                    size: 16,
                    color: Colors.grey[600],
                  ),
                  const SizedBox(width: 8),
                  Text(
                    now,
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // GPS Check-in Button with enhanced design
        SizedBox(
          width: double.infinity,
          height: 58,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _marked ? AppColors.success : AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: _marked ? 0 : 4,
              shadowColor: AppColors.primary.withOpacity(0.4),
            ),
            onPressed:
                (_isMarking || _marked || _loadingLocation || _error != null)
                    ? null
                    : _markGpsAttendance,
            child: _isMarking
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Checking in...',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _marked
                            ? Icons.check_circle_rounded
                            : Icons.my_location_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _marked ? 'Checked In!' : 'Clock-In via GPS',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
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
        // Enhanced QR visual card
        Container(
          height: 280,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.primary.withOpacity(0.08),
                AppColors.primary.withOpacity(0.03),
              ],
            ),
            border: Border.all(
              color: AppColors.primary.withOpacity(0.2),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.08),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.qr_code_2_rounded,
                  size: 88,
                  color: AppColors.primary.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'QR Code Scanner',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: AppColors.primary,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  'Scan the QR code at your office location to check in',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // QR Scan Button with enhanced design
        SizedBox(
          width: double.infinity,
          height: 58,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _marked ? AppColors.success : AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: _marked ? 0 : 4,
              shadowColor: AppColors.primary.withOpacity(0.4),
            ),
            onPressed: (_isMarking || _marked) ? null : _openQrScanner,
            child: _isMarking
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      ),
                      SizedBox(width: 12),
                      Text(
                        'Checking in...',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _marked
                            ? Icons.check_circle_rounded
                            : Icons.qr_code_scanner_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _marked ? 'Checked In!' : 'Scan QR Code',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// QR Scanner Page with Enhanced UI
class _QrScannerPage extends StatefulWidget {
  final Function(String) onScanned;

  const _QrScannerPage({required this.onScanned});

  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage>
    with SingleTickerProviderStateMixin {
  MobileScannerController? _controller;
  bool _hasScanned = false;
  late AnimationController _animationController;
  late Animation<double> _scanAnimation;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
    );

    // Setup scanning animation
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    )..repeat(reverse: true);

    _scanAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    _animationController.dispose();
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
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Camera preview
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),

          // Top gradient overlay
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 120,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.7),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // Title and controls
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.close_rounded,
                          color: Colors.white, size: 28),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Text(
                      'QR Attendance Scanner',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        shadows: [
                          Shadow(
                            color: Colors.black54,
                            blurRadius: 10,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.flash_on_rounded,
                          color: Colors.white),
                      onPressed: () => _controller?.toggleTorch(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.flip_camera_ios_rounded,
                          color: Colors.white),
                      onPressed: () => _controller?.switchCamera(),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Animated scanning frame
          Center(
            child: AnimatedBuilder(
              animation: _scanAnimation,
              builder: (context, child) {
                return Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: AppColors.primary
                          .withOpacity(0.8 + (_scanAnimation.value * 0.2)),
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary
                            .withOpacity(0.4 + (_scanAnimation.value * 0.3)),
                        blurRadius: 20 + (_scanAnimation.value * 10),
                        spreadRadius: 2 + (_scanAnimation.value * 3),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      // Corner decorations
                      Positioned(
                          top: -2, left: -2, child: _buildCornerDecoration()),
                      Positioned(
                          top: -2,
                          right: -2,
                          child: _buildCornerDecoration(isRight: true)),
                      Positioned(
                          bottom: -2,
                          left: -2,
                          child: _buildCornerDecoration(isBottom: true)),
                      Positioned(
                          bottom: -2,
                          right: -2,
                          child: _buildCornerDecoration(
                              isRight: true, isBottom: true)),

                      // Scanning line animation
                      Positioned(
                        top: _scanAnimation.value * 260,
                        left: 0,
                        right: 0,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                AppColors.primary.withOpacity(0.8),
                                Colors.transparent,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withOpacity(0.6),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                      ),

                      // QR icon in center
                      Center(
                        child: Icon(
                          Icons.qr_code_2_rounded,
                          size: 80,
                          color: Colors.white.withOpacity(0.2),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Bottom instruction with gradient background
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black.withOpacity(0.8),
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 14),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withOpacity(0.4),
                              blurRadius: 15,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.center_focus_strong_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Align QR code within the frame',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCornerDecoration({bool isRight = false, bool isBottom = false}) {
    return Container(
      width: 40,
      height: 40,
      child: CustomPaint(
        painter: _CornerPainter(
          isRight: isRight,
          isBottom: isBottom,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class _CornerPainter extends CustomPainter {
  final bool isRight;
  final bool isBottom;
  final Color color;

  _CornerPainter({
    required this.isRight,
    required this.isBottom,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();

    if (!isRight && !isBottom) {
      path.moveTo(0, size.height);
      path.lineTo(0, 0);
      path.lineTo(size.width, 0);
    } else if (isRight && !isBottom) {
      path.moveTo(0, 0);
      path.lineTo(size.width, 0);
      path.lineTo(size.width, size.height);
    } else if (!isRight && isBottom) {
      path.moveTo(0, 0);
      path.lineTo(0, size.height);
      path.lineTo(size.width, size.height);
    } else {
      path.moveTo(0, size.height);
      path.lineTo(size.width, size.height);
      path.lineTo(size.width, 0);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
