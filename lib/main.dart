import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'core/api/app_colors.dart';
import 'core/api/app_constants.dart';
import 'core/providers/providers.dart';
import 'core/providers/maintenance_provider.dart';
import 'core/services/notification_service.dart';
import 'features/auth/screen/qr_onboarding_page.dart';
import 'features/emp_main_page.dart';
import 'features/maintenance/maintenance_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment configuration
  await _loadEnvironment();

  // Initialize Hive (local storage)
  await Hive.initFlutter();

  // Initialize Firebase
  await _initializeFirebase();

  runApp(const ProviderScope(child: AttendanceApp()));
}

/// Load the appropriate .env file based on build mode
Future<void> _loadEnvironment() async {
  try {
    final envFile = kReleaseMode ? '.env.production' : '.env.development';
    await dotenv.load(fileName: envFile);
    debugPrint('[ENV] Loaded $envFile');
    debugPrint('[ENV] API URL: ${AppConstants.baseUrl}');
  } catch (e) {
    debugPrint('[ENV] Failed to load environment: $e');
    // App can still work with fallback values in AppConstants
  }
}

/// Initialize Firebase for push notifications
Future<void> _initializeFirebase() async {
  try {
    await Firebase.initializeApp();
    debugPrint('[Firebase] Initialized successfully');
  } catch (e) {
    debugPrint('[Firebase] Initialization failed: $e');
    // App can still work without Firebase (no push notifications)
  }
}

class AttendanceApp extends ConsumerStatefulWidget {
  const AttendanceApp({Key? key}) : super(key: key);

  @override
  ConsumerState<AttendanceApp> createState() => _AttendanceAppState();
}

class _AttendanceAppState extends ConsumerState<AttendanceApp> {
  @override
  void initState() {
    super.initState();
    // Initialize notification service after app is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeNotifications();
    });
  }

  Future<void> _initializeNotifications() async {
    try {
      final notificationService = ref.read(notificationServiceProvider);
      await notificationService.initialize();
      debugPrint('[App] Notification service initialized');
    } catch (e) {
      debugPrint('[App] Failed to initialize notifications: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Employee Portal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: AppColors.primary,
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.primary,
          centerTitle: true,
          elevation: 0,
          titleTextStyle: AppTextStyles.appBar,
          iconTheme: IconThemeData(color: Colors.white),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends ConsumerStatefulWidget {
  const _AuthGate();

  @override
  ConsumerState<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<_AuthGate> {
  bool _initialMaintenanceChecked = false;
  bool _serverUnreachable = false;

  @override
  void initState() {
    super.initState();
    // Check maintenance status on startup before showing anything
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkMaintenanceStatus();
    });
  }

  /// Check maintenance status on startup - blocks login if active
  /// Has a 5-second timeout to prevent hanging if server is unreachable
  Future<void> _checkMaintenanceStatus() async {
    try {
      // Add a 5-second timeout to prevent hanging forever
      await ref
          .read(maintenanceProvider.notifier)
          .checkMaintenanceStatus()
          .timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint('[Auth] Maintenance check timed out - server unreachable');
          _serverUnreachable = true;
          return false; // Proceed anyway
        },
      );
    } catch (e) {
      debugPrint('[Auth] Failed to check maintenance status: $e');
      _serverUnreachable = true;
    } finally {
      if (mounted) {
        setState(() {
          _initialMaintenanceChecked = true;
        });

        // Show warning if server was unreachable
        if (_serverUnreachable) {
          _showServerUnreachableWarning();
        }
      }
    }
  }

  /// Show a warning snackbar when server is unreachable
  void _showServerUnreachableWarning() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.wifi_off, color: Colors.white, size: 20),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Cannot reach server. Check your network connection.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.orange.shade800,
            duration: const Duration(seconds: 5),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: 'RETRY',
              textColor: Colors.white,
              onPressed: () {
                setState(() {
                  _initialMaintenanceChecked = false;
                  _serverUnreachable = false;
                });
                _checkMaintenanceStatus();
              },
            ),
          ),
        );
      }
    });
  }

  /// Called when user is authenticated - register FCM token and fetch locations
  Future<void> _onAuthenticated() async {
    try {
      // Register FCM token with backend
      final notificationService = ref.read(notificationServiceProvider);
      await notificationService.getAndRegisterToken();

      // Fetch unread notification count
      await notificationService.fetchUnreadCount();

      // Start auto attendance if user has permission
      final authState = ref.read(authProvider);
      if (authState.user != null && authState.user!.canUseAutoGeofence) {
        debugPrint(
            '[Auth] User has auto_geofence permission, starting service...');
        await ref
            .read(autoAttendanceProvider.notifier)
            .startForUser(authState.user!);
      }

      debugPrint('[Auth] Post-authentication setup complete');
    } catch (e) {
      debugPrint('[Auth] Post-authentication setup failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final maintenanceState = ref.watch(maintenanceProvider);

    // Listen for maintenance state changes and navigate to maintenance page
    ref.listen(maintenanceProvider, (previous, next) {
      if (next.isActive && !(previous?.isActive ?? false)) {
        // Maintenance just became active, navigate to maintenance page
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MaintenancePage()),
          (route) => false,
        );
      } else if (!next.isActive && (previous?.isActive ?? false)) {
        // Maintenance ended, rebuild the tree to show appropriate screen
        // This will be handled by the normal auth flow below
      }
    });

    // Trigger post-auth setup when authenticated
    ref.listen(authProvider, (previous, next) {
      if (previous?.status != AuthStatus.authenticated &&
          next.status == AuthStatus.authenticated) {
        _onAuthenticated();
      }
    });

    // Show loading while initial maintenance check is in progress
    // This prevents showing login screen before we know maintenance status
    if (!_initialMaintenanceChecked || maintenanceState.isChecking) {
      return const Scaffold(
        backgroundColor: Color(0xFF0A0E21),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.business_center, color: Colors.white, size: 64),
              SizedBox(height: 16),
              Text(
                'Employee Portal',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 24),
              CircularProgressIndicator(color: Colors.white),
            ],
          ),
        ),
      );
    }

    // If maintenance is active, show maintenance page (blocks login completely)
    if (maintenanceState.isActive) {
      return const MaintenancePage();
    }

    switch (authState.status) {
      case AuthStatus.loading:
        return const Scaffold(
          backgroundColor: Color(0xFF0A0E21),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.business_center, color: Colors.white, size: 64),
                SizedBox(height: 16),
                Text(
                  'Employee Portal',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 24),
                CircularProgressIndicator(color: Colors.white),
              ],
            ),
          ),
        );
      case AuthStatus.authenticated:
        return const EmpMainPage();
      case AuthStatus.unauthenticated:
        // Login screen is only shown if maintenance is NOT active
        return const QrOnboardingPage();
    }
  }
}
