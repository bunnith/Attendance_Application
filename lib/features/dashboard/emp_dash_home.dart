import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/api/app_colors.dart';
import '../../core/providers/providers.dart';
import '../../core/services/employee_service.dart';
import '../../core/services/device_service.dart';
import '../../widgets/notification_bell.dart';
import '../../widgets/location_status_card.dart';
import '../../widgets/summary_carousel.dart';
import '../../widgets/quick_actions_grid.dart';
import '../../widgets/success_dialog.dart';
import '../leave/leave_main_page.dart';
import '../overtime/overtime_page.dart';
import '../schedule/schedule_page.dart';
import '../history/history_page.dart';

class EmpDashHome extends ConsumerStatefulWidget {
  const EmpDashHome({Key? key}) : super(key: key);

  @override
  ConsumerState<EmpDashHome> createState() => _EmpDashHomeState();
}

class _EmpDashHomeState extends ConsumerState<EmpDashHome> {
  bool _isCheckingIn = false;

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  Future<void> _handleGpsCheckIn() async {
    setState(() => _isCheckingIn = true);

    try {
      // Check location permission
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showError('Location services are disabled. Please enable them.');
        setState(() => _isCheckingIn = false);
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showError('Location permission denied.');
          setState(() => _isCheckingIn = false);
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showError(
            'Location permission permanently denied. Enable in settings.');
        setState(() => _isCheckingIn = false);
        return;
      }

      // Get location
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      // Perform check-in
      final service = ref.read(employeeServiceProvider);
      final device = ref.read(deviceServiceProvider);
      final deviceId = await device.getDeviceUuid();

      await service.gpsCheckIn(
        lat: position.latitude,
        lng: position.longitude,
        accuracy: position.accuracy,
        deviceId: deviceId,
      );

      ref.invalidate(todayAttendanceProvider);

      if (mounted) {
        setState(() => _isCheckingIn = false);
        CheckInSuccessDialog.show(
          context,
          time: formatCurrentTime(),
          method: 'GPS',
        );
      }
    } catch (e) {
      setState(() => _isCheckingIn = false);
      _showError(e.toString());
    }
  }

  Future<void> _handleQrCheckIn() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => _QrScannerPage(
          onScanned: (qrToken) {
            Navigator.pop(context, qrToken);
          },
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() => _isCheckingIn = true);

      try {
        final service = ref.read(employeeServiceProvider);
        final device = ref.read(deviceServiceProvider);
        final deviceId = await device.getDeviceUuid();

        // Get location optionally
        double? lat, lng, accuracy;
        try {
          final position = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
          ).timeout(const Duration(seconds: 5));
          lat = position.latitude;
          lng = position.longitude;
          accuracy = position.accuracy;
        } catch (_) {}

        await service.qrCheckIn(
          qrToken: result,
          lat: lat,
          lng: lng,
          accuracy: accuracy,
          deviceId: deviceId,
        );

        ref.invalidate(todayAttendanceProvider);

        if (mounted) {
          setState(() => _isCheckingIn = false);
          CheckInSuccessDialog.show(
            context,
            time: formatCurrentTime(),
            method: 'QR Code',
          );
        }
      } catch (e) {
        setState(() => _isCheckingIn = false);
        _showError(e.toString());
      }
    }
  }

  Future<void> _handleCheckOut() async {
    setState(() => _isCheckingIn = true);

    try {
      final service = ref.read(employeeServiceProvider);
      final device = ref.read(deviceServiceProvider);
      final deviceId = await device.getDeviceUuid();

      // Get location
      double? lat, lng, accuracy;
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        ).timeout(const Duration(seconds: 5));
        lat = position.latitude;
        lng = position.longitude;
        accuracy = position.accuracy;
      } catch (_) {}

      await service.gpsCheckIn(
        lat: lat ?? 0,
        lng: lng ?? 0,
        accuracy: accuracy,
        deviceId: deviceId,
      );

      ref.invalidate(todayAttendanceProvider);

      if (mounted) {
        setState(() => _isCheckingIn = false);
        CheckInSuccessDialog.show(
          context,
          time: formatCurrentTime(),
          method: 'GPS',
          isCheckOut: true,
        );
      }
    } catch (e) {
      setState(() => _isCheckingIn = false);
      _showError(e.toString());
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  void _navigateTo(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final attendanceAsync = ref.watch(todayAttendanceProvider);
    final historyAsync = ref.watch(attendanceHistoryProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final exit = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Confirm Exit'),
            content: const Text('Are you sure you want to exit?'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('No')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary),
                onPressed: () {
                  Navigator.pop(context, true);
                  SystemNavigator.pop();
                },
                child: const Text('Yes', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
        if (exit == true) SystemNavigator.pop();
      },
      child: RefreshIndicator(
        onRefresh: () async {
          await ref.read(authProvider.notifier).refreshUser();
          ref.invalidate(todayAttendanceProvider);
          ref.invalidate(attendanceHistoryProvider);
        },
        color: AppColors.primary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              // Header with gradient
              _buildHeader(user),

              const SizedBox(height: 24),

              // Attendance Home Dashboard Title
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Attendance Home Dashboard',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1A1A1A),
                    letterSpacing: 0.2,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Location Status Card
              attendanceAsync.when(
                data: (attendance) => LocationStatusCard(
                  attendance: attendance,
                  user: user,
                  workTimeRange: '08:00 - 17:00', // TODO: Get from schedule
                  isLoading: _isCheckingIn,
                  onGpsCheckIn: _handleGpsCheckIn,
                  onQrCheckIn: _handleQrCheckIn,
                  onCheckOut: _handleCheckOut,
                ),
                loading: () => LocationStatusCard(
                  user: user,
                  isLoading: true,
                ),
                error: (e, _) => LocationStatusCard(
                  user: user,
                  workTimeRange: '08:00 - 17:00',
                  onGpsCheckIn: _handleGpsCheckIn,
                  onQrCheckIn: _handleQrCheckIn,
                ),
              ),

              const SizedBox(height: 28),

              // Today Summary Section Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.calendar_today_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Today Summary',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A1A),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Summary Carousel
              historyAsync.when(
                data: (history) {
                  final records = history.data;
                  final now = DateTime.now();
                  final thisMonthRecords = records.where((r) {
                    final parts = r.date.split('-');
                    if (parts.length >= 2) {
                      return int.tryParse(parts[1]) == now.month &&
                          int.tryParse(parts[0]) == now.year;
                    }
                    return false;
                  }).toList();

                  final presentDays = thisMonthRecords
                      .where((r) => r.status?.toLowerCase() == 'present')
                      .length;
                  final totalHours = thisMonthRecords
                      .where((r) => r.totalHours != null)
                      .fold(0.0, (sum, r) => sum + r.totalHours!);
                  final lateDays = thisMonthRecords
                      .where((r) => r.checkInTiming == 'late')
                      .length;

                  return SummaryCarousel(
                    filterLabel: DateFormat('MMM yyyy').format(now),
                    cards: [
                      SummaryCardData(
                        title: 'Present Days',
                        value: presentDays.toString(),
                        suffix: 'days',
                        icon: Icons.check_circle_outline,
                        color: AppColors.success,
                        badge: 'This Month',
                      ),
                      SummaryCardData(
                        title: 'Work Hours',
                        value: totalHours.toStringAsFixed(1),
                        suffix: 'hrs',
                        icon: Icons.access_time,
                        color: AppColors.primary,
                        badge: 'Total',
                      ),
                      SummaryCardData(
                        title: 'Late Check-ins',
                        value: lateDays.toString(),
                        suffix: 'times',
                        icon: Icons.timer_off_outlined,
                        color: AppColors.warning,
                      ),
                      SummaryCardData(
                        title: 'Attendance Rate',
                        value: thisMonthRecords.isEmpty
                            ? '0'
                            : ((presentDays / thisMonthRecords.length) * 100)
                                .toStringAsFixed(0),
                        suffix: '%',
                        icon: Icons.trending_up,
                        color: AppColors.info,
                      ),
                    ],
                  );
                },
                loading: () => const SizedBox(
                  height: 130,
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                ),
                error: (_, __) => const SizedBox.shrink(),
              ),

              const SizedBox(height: 28),

              // Quick Actions Section Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.dashboard_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Quick Actions',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A1A),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Quick Actions Grid
              QuickActionsGrid(
                actions: [
                  QuickActionItem(
                    icon: Icons.history,
                    label: 'Attendance\nHistory',
                    color: AppColors.primary,
                    onTap: () => _navigateTo(const HistoryPage()),
                  ),
                  if (user?.canUseQr ?? false)
                    QuickActionItem(
                      icon: Icons.qr_code_scanner,
                      label: 'Scan QR',
                      color: const Color(0xFF9C27B0),
                      onTap: _handleQrCheckIn,
                    ),
                  if (user?.canUseGps ?? false)
                    QuickActionItem(
                      icon: Icons.my_location,
                      label: 'Live Location',
                      color: const Color(0xFF00BCD4),
                      onTap: _handleGpsCheckIn,
                    ),
                  QuickActionItem(
                    icon: Icons.event_note,
                    label: 'Leave\nRequest',
                    color: const Color(0xFFFF5722),
                    onTap: () => _navigateTo(const LeaveMainPage()),
                  ),
                  QuickActionItem(
                    icon: Icons.schedule,
                    label: 'Overtime',
                    color: const Color(0xFF4CAF50),
                    onTap: () => _navigateTo(const OvertimePage()),
                  ),
                  QuickActionItem(
                    icon: Icons.calendar_today,
                    label: 'Schedule',
                    color: const Color(0xFF2196F3),
                    onTap: () => _navigateTo(const SchedulePage()),
                  ),
                ],
              ),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(user) {
    final greeting = _getGreeting();
    final initials = (user?.name ?? 'E')
        .split(' ')
        .map((e) => e.isNotEmpty ? e[0] : '')
        .take(2)
        .join()
        .toUpperCase();

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: user?.profilePhoto != null
                      ? ClipOval(
                          child: Image.network(
                            user!.profilePhoto!,
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Text(
                              initials,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        )
                      : Text(
                          initials,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 14),

              // Greeting text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '$greeting, ',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.9),
                            fontSize: 14,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            user?.name?.split(' ').first ?? 'User',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user?.companyName ?? 'Company',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.75),
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Notification bell
              const NotificationBell(),
            ],
          ),
        ),
      ),
    );
  }
}

// Internal QR Scanner with Enhanced UI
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

          // Title and close button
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
      ..strokeWidth = 4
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
