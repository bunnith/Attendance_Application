import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/api/app_colors.dart';
import '../../../core/providers/providers.dart';

class QrOnboardingPage extends ConsumerStatefulWidget {
  const QrOnboardingPage({Key? key}) : super(key: key);

  @override
  ConsumerState<QrOnboardingPage> createState() => _QrOnboardingPageState();
}

class _QrOnboardingPageState extends ConsumerState<QrOnboardingPage>
    with SingleTickerProviderStateMixin {
  MobileScannerController? _scannerCtrl;
  bool _isProcessing = false;
  bool _torchOn = false;
  bool _hasPermission = false;
  bool _permissionChecked = false;
  String? _cameraError;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.9, end: 1.1).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    _checkCameraPermission();
  }

  Future<void> _checkCameraPermission() async {
    final status = await Permission.camera.status;

    if (status.isGranted) {
      _initializeScanner();
    } else if (status.isDenied) {
      final result = await Permission.camera.request();
      if (result.isGranted) {
        _initializeScanner();
      } else {
        setState(() {
          _permissionChecked = true;
          _hasPermission = false;
          _cameraError = 'Camera permission is required to scan QR codes';
        });
      }
    } else if (status.isPermanentlyDenied) {
      setState(() {
        _permissionChecked = true;
        _hasPermission = false;
        _cameraError =
            'Camera permission permanently denied. Please enable it in Settings.';
      });
    }
  }

  void _initializeScanner() {
    _scannerCtrl = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
    );
    setState(() {
      _permissionChecked = true;
      _hasPermission = true;
    });
  }

  @override
  void dispose() {
    _scannerCtrl?.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isProcessing) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode == null || barcode.rawValue == null) return;

    final token = barcode.rawValue!;
    if (token.length != 64) {
      _showError('Invalid QR code. Please scan the QR code from your admin.');
      return;
    }

    setState(() => _isProcessing = true);
    _scannerCtrl?.stop();
    _handleQrLogin(token);
  }

  Future<void> _handleQrLogin(String token) async {
    await ref.read(authProvider.notifier).qrLogin(token);

    if (!mounted) return;

    final authState = ref.read(authProvider);
    if (authState.status == AuthStatus.authenticated) {
      // Success — AuthGate in main.dart will handle navigation
    } else {
      // Show detailed error message
      final errorMessage = _getReadableErrorMessage(authState.error);
      _showError(errorMessage);
      setState(() => _isProcessing = false);
      _scannerCtrl?.start();
    }
  }

  /// Convert technical errors to user-friendly messages
  String _getReadableErrorMessage(String? error) {
    if (error == null) return 'Login failed. Please try again.';

    final lowerError = error.toLowerCase();

    // Network/connection errors
    if (lowerError.contains('timeout') || lowerError.contains('timed out')) {
      return 'Server took too long to respond. Check your network and try again.';
    }
    if (lowerError.contains('no internet') ||
        lowerError.contains('connection error')) {
      return 'Cannot reach server. Make sure you\'re on the same WiFi as the server.';
    }
    if (lowerError.contains('connection refused') ||
        lowerError.contains('failed host lookup')) {
      return 'Server is not reachable. Check if the server is running.';
    }

    // QR code errors
    if (lowerError.contains('invalid') && lowerError.contains('qr')) {
      return 'Invalid or expired QR code. Ask your admin for a new one.';
    }
    if (lowerError.contains('expired')) {
      return 'QR code has expired. Ask your admin for a new one.';
    }

    // Device errors
    if (lowerError.contains('another device')) {
      return 'This account is registered on another device. Contact admin to reset.';
    }

    // Account errors
    if (lowerError.contains('deactivated') ||
        lowerError.contains('suspended')) {
      return 'Your account is not active. Contact your admin.';
    }

    // Return original message if no specific match
    return error;
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (_, next) {
      if (next.error != null && !_isProcessing) {
        _showError(next.error!);
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFF0A0E21),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 32),

            // ── Header ──
            const Icon(Icons.qr_code_scanner, color: Colors.white, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Scan QR to Login',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Ask your admin for the QR code\nto register your device',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withOpacity(0.7),
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 28),

            // ── Scanner ──
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: _buildScannerContent(),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // ── Instructions ──
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withOpacity(0.1)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      color: AppColors.primary.withOpacity(0.8), size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Point your camera at the QR code provided by your company admin',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildScannerContent() {
    // Still checking permission
    if (!_permissionChecked) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    // No permission
    if (!_hasPermission) {
      return Container(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.camera_alt_outlined,
                    color: Colors.white54, size: 64),
                const SizedBox(height: 16),
                Text(
                  _cameraError ?? 'Camera permission required',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () async {
                    await openAppSettings();
                  },
                  icon: const Icon(Icons.settings),
                  label: const Text('Open Settings'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _checkCameraPermission,
                  child: const Text('Try Again',
                      style: TextStyle(color: Colors.white70)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Has permission - show scanner
    return Stack(
      alignment: Alignment.center,
      children: [
        // Camera
        MobileScanner(
          controller: _scannerCtrl!,
          onDetect: _onDetect,
          errorBuilder: (context, error, child) {
            return Container(
              color: Colors.black,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline,
                          color: Colors.red, size: 64),
                      const SizedBox(height: 16),
                      Text(
                        'Camera error: ${error.errorCode.name}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: () {
                          _scannerCtrl?.start();
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),

        // Scanner overlay
        AnimatedBuilder(
          animation: _pulseAnim,
          builder: (context, child) {
            return Container(
              width: 220 * _pulseAnim.value,
              height: 220 * _pulseAnim.value,
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.primary.withOpacity(0.8),
                  width: 3,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
            );
          },
        ),

        // Processing overlay
        if (_isProcessing)
          Container(
            color: Colors.black54,
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 16),
                Text(
                  'Logging in...',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

        // Torch toggle
        Positioned(
          bottom: 16,
          right: 16,
          child: IconButton(
            onPressed: () {
              _scannerCtrl?.toggleTorch();
              setState(() => _torchOn = !_torchOn);
            },
            icon: Icon(
              _torchOn ? Icons.flash_on : Icons.flash_off,
              color: Colors.white,
              size: 28,
            ),
            style: IconButton.styleFrom(
              backgroundColor: Colors.black45,
              shape: const CircleBorder(),
            ),
          ),
        ),
      ],
    );
  }
}
