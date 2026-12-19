import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization/app_locale.dart';
import '../../firebase_options.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
}

class NotificationService {
  NotificationService();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static void Function(Map<String, dynamic> payload)? onNotificationTap;

  static const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'roshta_urgent_alerts_v2',
    'Roshta Urgent Alerts',
    description:
        'Instant notifications for prescription requests and pharmacy replies',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static const String _startupPermissionsKey = 'startup_permissions_requested';

  Future<void> initNotifications() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
    );

    await _localNotifications.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (details) {
        final raw = details.payload;
        if (raw == null || raw.isEmpty) return;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            onNotificationTap?.call(decoded);
          }
        } catch (_) {
          onNotificationTap?.call({'requestId': raw});
        }
      },
    );

    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidImplementation?.requestNotificationsPermission();
    await androidImplementation?.createNotificationChannel(channel);

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    FirebaseMessaging.onMessage.listen(_showForegroundNotification);
    FirebaseMessaging.onMessageOpenedApp.listen(_handleRemoteTap);

    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleRemoteTap(initialMessage);
    }
  }

  Future<void> requestStartupPermissionsOnce() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_startupPermissionsKey) ?? false) return;

    await preferences.setBool(_startupPermissionsKey, true);

    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      criticalAlert: false,
    );

    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidImplementation?.requestNotificationsPermission();

    final locationPermission = await Geolocator.checkPermission();
    if (locationPermission == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }
  }

  Future<void> saveTokenAndListen(String uid, {required String role}) async {
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmToken': token,
          'role': role,
          'fcmUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      _messaging.onTokenRefresh.listen((newToken) {
        FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmToken': newToken,
          'fcmUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
    } catch (e) {
      debugPrint('FCM token registration skipped: $e');
    }
  }

  Future<void> subscribePharmacy() async {}

  Future<void> unsubscribePharmacy() async {}

  void _handleRemoteTap(RemoteMessage message) {
    if (message.data.isEmpty) return;
    onNotificationTap?.call(Map<String, dynamic>.from(message.data));
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;

    await showLocalAlert(
      title: notification.title ?? AppLocale.appName,
      body: notification.body ?? '',
      payloadData: Map<String, dynamic>.from(message.data),
    );
  }

  Future<void> showLocalAlert({
    required String title,
    required String body,
    Map<String, dynamic>? payloadData,
  }) async {
    await _localNotifications.show(
      id: DateTime.now().microsecondsSinceEpoch.remainder(2147483647),
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          enableVibration: true,
          styleInformation: BigTextStyleInformation(body),
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: payloadData == null ? null : jsonEncode(payloadData),
    );
  }
}
