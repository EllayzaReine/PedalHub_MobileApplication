import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

// ── Background message handler ────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseBackgroundMessageHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('🔔 [BG] FCM message: ${message.notification?.title}');
}

// ── FirebaseService ───────────────────────────────────────────────────────────

class FirebaseService {
  FirebaseService._();
  static final FirebaseService instance = FirebaseService._();

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final SupabaseClient _supabase = SupabaseConfig.client;

  static const _channel = AndroidNotificationChannel(
    'pedalhub_notifications',
    'PedalHub Notifications',
    description: 'Ride alerts and application updates',
    importance: Importance.high,
  );

  final FlutterLocalNotificationsPlugin _localNotif =
      FlutterLocalNotificationsPlugin();

  // ── Full init — called from main.dart after confirmed fully set-up user ────
  // userId is passed explicitly to avoid timing issues in release builds
  // where _supabase.auth.currentUser may still be null
  Future<void> initialize({
    required String userId,
    required void Function(Map<String, dynamic> data) onNotificationTap,
  }) async {
    await _setupLocalNotifications();
    await _requestPermission();
    await _saveTokenToSupabase(userId: userId);
    _listenForeground(onNotificationTap);
    _listenTokenRefresh(userId: userId);
    _handleAppOpenedFromNotification(onNotificationTap);
  }

  // ── Token-only init — called from AuthProvider.signIn() ───────────────────
  Future<void> initializeTokenOnly({required String userId}) async {
    await _requestPermission();
    await _saveTokenToSupabase(userId: userId);
    _listenTokenRefresh(userId: userId);
  }

  // ── Local notification channel setup ─────────────────────────────────────

  Future<void> _setupLocalNotifications() async {
    await _localNotif
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _localNotif.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
    );
  }

  // ── Permission ────────────────────────────────────────────────────────────

  Future<void> _requestPermission() async {
    final settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('🔔 FCM permission: ${settings.authorizationStatus.name}');
  }

  // ── Token management ──────────────────────────────────────────────────────

  Future<void> _saveTokenToSupabase({required String userId}) async {
    debugPrint('🔔 Saving token for user: $userId');

    final token = await _fcm.getToken();
    if (token == null) {
      debugPrint('🔔 FCM token is null — skipping save');
      return;
    }

    debugPrint('🔔 FCM TOKEN: ${token.substring(0, 20)}...');
    await _upsertToken(userId: userId, token: token);
    debugPrint('🔔 Token saved!');
  }

  Future<void> _upsertToken({
    required String userId,
    required String token,
  }) async {
    try {
      await _supabase.from('device_tokens').upsert({
        'user_id': userId,
        'token': token,
        'platform': Platform.isIOS ? 'ios' : 'android',
      }, onConflict: 'user_id, token');
    } catch (e) {
      debugPrint('Error saving FCM token: $e');
    }
  }

  // Delete this device's token on logout
  Future<void> deleteTokenOnLogout() async {
    try {
      final token = await _fcm.getToken();
      if (token == null) return;

      await _supabase.from('device_tokens').delete().eq('token', token);

      await _fcm.deleteToken();
    } catch (e) {
      debugPrint('Error deleting FCM token: $e');
    }
  }

  void _listenTokenRefresh({required String userId}) {
    _fcm.onTokenRefresh.listen((newToken) async {
      await _upsertToken(userId: userId, token: newToken);
    });
  }

  // ── Foreground messages ───────────────────────────────────────────────────

  void _listenForeground(void Function(Map<String, dynamic>) onTap) {
    FirebaseMessaging.onMessage.listen((message) {
      debugPrint('🔔 [FG] FCM: ${message.notification?.title}');

      final notification = message.notification;
      if (notification == null) return;

      _localNotif.show(
        message.hashCode,
        notification.title,
        notification.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: _dataToPayload(message.data),
      );
    });
  }

  // ── App opened from a tapped notification ────────────────────────────────

  void _handleAppOpenedFromNotification(
    void Function(Map<String, dynamic>) onTap,
  ) {
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('🔔 [BG tap] FCM: ${message.data}');
      onTap(message.data);
    });

    _fcm.getInitialMessage().then((message) {
      if (message != null) {
        debugPrint('🔔 [Terminated tap] FCM: ${message.data}');
        onTap(message.data);
      }
    });
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _dataToPayload(Map<String, dynamic> data) {
    return data.entries.map((e) => '${e.key}=${e.value}').join('&');
  }

  static Map<String, String> payloadToData(String payload) {
    return Map.fromEntries(
      payload.split('&').map((p) {
        final parts = p.split('=');
        return MapEntry(parts[0], parts.length > 1 ? parts[1] : '');
      }),
    );
  }
}
