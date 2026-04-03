import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/app_constants.dart';
import '../api/dio_client.dart';

/// Background message handler (must be top-level function)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('[FCM] Background message: ${message.messageId}');
}

/// Notification Service Provider
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(ref);
});

/// Unread notification count provider
final unreadNotificationCountProvider = StateProvider<int>((ref) => 0);

class NotificationService {
  final Ref _ref;
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  bool _initialized = false;

  NotificationService(this._ref);

  /// Initialize Firebase Messaging and local notifications
  Future<void> initialize() async {
    if (_initialized) return;

    // Set up background handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Request permission
    await _requestPermission();

    // Initialize local notifications
    await _initializeLocalNotifications();

    // Configure foreground notification presentation
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // Listen to foreground messages
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Handle notification tap when app is in background/terminated
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    // Check if app was opened from a notification
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationTap(initialMessage);
    }

    // Listen for token refresh
    _messaging.onTokenRefresh.listen(_handleTokenRefresh);

    _initialized = true;
    debugPrint('[FCM] Notification service initialized');
  }

  /// Request notification permissions
  Future<bool> _requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    final granted =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;

    debugPrint('[FCM] Permission ${granted ? 'granted' : 'denied'}');
    return granted;
  }

  /// Initialize local notifications plugin
  Future<void> _initializeLocalNotifications() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        _handleLocalNotificationTap(response);
      },
    );

    // Create Android notification channel
    if (Platform.isAndroid) {
      const channel = AndroidNotificationChannel(
        'attendance_notifications',
        'Attendance Notifications',
        description: 'Notifications for attendance app',
        importance: Importance.high,
      );
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
    }
  }

  /// Get FCM token and register with backend
  Future<String?> getAndRegisterToken() async {
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await _registerTokenWithBackend(token);
        await _storage.write(key: AppConstants.fcmTokenKey, value: token);
      }
      debugPrint('[FCM] Token: $token');
      return token;
    } catch (e) {
      debugPrint('[FCM] Error getting token: $e');
      return null;
    }
  }

  /// Register FCM token with backend
  Future<void> _registerTokenWithBackend(String token) async {
    try {
      final dioClient = _ref.read(dioClientProvider);
      await dioClient.dio.post(AppConstants.deviceToken, data: {
        'token': token,
        'platform': Platform.isIOS ? 'ios' : 'android',
      });
      debugPrint('[FCM] Token registered with backend');
    } catch (e) {
      debugPrint('[FCM] Error registering token: $e');
    }
  }

  /// Handle token refresh
  Future<void> _handleTokenRefresh(String token) async {
    debugPrint('[FCM] Token refreshed');
    await _registerTokenWithBackend(token);
    await _storage.write(key: AppConstants.fcmTokenKey, value: token);
  }

  /// Handle foreground message
  void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('[FCM] Foreground message: ${message.notification?.title}');

    // Update unread count
    _ref.read(unreadNotificationCountProvider.notifier).state++;

    // Show local notification
    final notification = message.notification;
    final android = message.notification?.android;

    if (notification != null) {
      _localNotifications.show(
        notification.hashCode,
        notification.title,
        notification.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'attendance_notifications',
            'Attendance Notifications',
            channelDescription: 'Notifications for attendance app',
            importance: Importance.high,
            priority: Priority.high,
            icon: android?.smallIcon ?? '@mipmap/ic_launcher',
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    }
  }

  /// Handle notification tap (from FCM)
  void _handleNotificationTap(RemoteMessage message) {
    debugPrint('[FCM] Notification tapped: ${message.data}');
    _processNotificationAction(message.data);
  }

  /// Handle local notification tap
  void _handleLocalNotificationTap(NotificationResponse response) {
    debugPrint('[FCM] Local notification tapped: ${response.payload}');
    if (response.payload != null) {
      try {
        final data = jsonDecode(response.payload!) as Map<String, dynamic>;
        _processNotificationAction(data);
      } catch (e) {
        debugPrint('[FCM] Error parsing notification payload: $e');
      }
    }
  }

  /// Process notification action based on type
  void _processNotificationAction(Map<String, dynamic> data) {
    final type = data['type'] as String?;
    debugPrint('[FCM] Processing notification type: $type');

    // TODO: Navigate to appropriate screen based on notification type
    // Example:
    // switch (type) {
    //   case 'leave_approved':
    //     Navigator.push(context, LeaveDetailsPage(id: data['leave_id']));
    //     break;
    //   case 'checkin_reminder':
    //     Navigator.push(context, CheckInPage());
    //     break;
    // }
  }

  /// Fetch unread notification count from backend
  Future<int> fetchUnreadCount() async {
    try {
      final dioClient = _ref.read(dioClientProvider);
      final response =
          await dioClient.dio.get(AppConstants.notificationsUnreadCount);
      final count = response.data['unread_count'] as int? ?? 0;
      _ref.read(unreadNotificationCountProvider.notifier).state = count;
      return count;
    } catch (e) {
      debugPrint('[FCM] Error fetching unread count: $e');
      return 0;
    }
  }

  /// Mark notification as read
  Future<void> markAsRead(int notificationId) async {
    try {
      final dioClient = _ref.read(dioClientProvider);
      await dioClient.dio
          .post('${AppConstants.notifications}/$notificationId/read');

      // Decrement unread count
      final current = _ref.read(unreadNotificationCountProvider);
      if (current > 0) {
        _ref.read(unreadNotificationCountProvider.notifier).state = current - 1;
      }
    } catch (e) {
      debugPrint('[FCM] Error marking notification as read: $e');
    }
  }

  /// Mark all notifications as read
  Future<void> markAllAsRead() async {
    try {
      final dioClient = _ref.read(dioClientProvider);
      await dioClient.dio.post(AppConstants.notificationsReadAll);
      _ref.read(unreadNotificationCountProvider.notifier).state = 0;
    } catch (e) {
      debugPrint('[FCM] Error marking all notifications as read: $e');
    }
  }

  /// Unregister FCM token (on logout)
  Future<void> unregisterToken() async {
    try {
      final token = await _storage.read(key: AppConstants.fcmTokenKey);
      if (token != null) {
        final dioClient = _ref.read(dioClientProvider);
        await dioClient.dio
            .delete(AppConstants.deviceToken, data: {'token': token});
        await _storage.delete(key: AppConstants.fcmTokenKey);
        debugPrint('[FCM] Token unregistered');
      }
    } catch (e) {
      debugPrint('[FCM] Error unregistering token: $e');
    }
  }

  /// Subscribe to topic (e.g., company-wide announcements)
  Future<void> subscribeToTopic(String topic) async {
    await _messaging.subscribeToTopic(topic);
    debugPrint('[FCM] Subscribed to topic: $topic');
  }

  /// Unsubscribe from topic
  Future<void> unsubscribeFromTopic(String topic) async {
    await _messaging.unsubscribeFromTopic(topic);
    debugPrint('[FCM] Unsubscribed from topic: $topic');
  }
}
