import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owns the app's single local notifications plugin.
///
/// `FlutterLocalNotificationsPlugin` is a process-wide singleton and every
/// `initialize` call replaces the tap callback, so warmth and chat share this
/// bootstrap instead of initialising the plugin themselves.
class NotificationPlugin {
  NotificationPlugin._();

  static final NotificationPlugin instance = NotificationPlugin._();

  static const icon = 'ic_stat_pathfinders';
  static const brandColor = Color(0xFFB86B4F);

  static const warmthChannelId = 'pathfinders_warmth';
  static const warmthChannelName = 'Warmth';
  static const warmthChannelDescription =
      'Kisses, hugs, and check-ins from your circle.';

  static const chatChannelId = 'pathfinders_chat_channel';
  static const chatChannelName = 'Crew chat';
  static const chatChannelDescription = 'Messages from your circles.';

  static const countdownChannelId = 'pathfinders_countdowns';
  static const countdownChannelName = 'Countdown reminders';
  static const countdownChannelDescription =
      'An evening heads-up before a countdown your circle planned.';

  static const _permissionAskedKey = 'notification_permission_asked';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _taps = StreamController<String>.broadcast();

  Future<void>? _ready;
  bool _launchPayloadRead = false;

  FlutterLocalNotificationsPlugin get plugin => _plugin;

  bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Payloads from notifications the member taps while the app is running.
  Stream<String> get taps => _taps.stream;

  Future<void> ensureInitialized() => _ready ??= _initialize();

  /// Hooks into [FirebaseMessaging.onMessageOpenedApp] so that tapping an FCM
  /// notification while the app is backgrounded routes through the same [taps]
  /// stream as a local-notification tap.
  ///
  /// Call once, after Firebase is initialized. Safe to call on web (no-op).
  void listenToFcmTaps() {
    if (kIsWeb) return;
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final kind = message.data['kind'] ?? message.data['type'];
      final String payload;

      if (kind == 'dm') {
        final threadId = message.data['thread_id'];
        final peerId = message.data['peer_id'] ?? message.data['sender_id'];
        if (threadId is! String ||
            threadId.isEmpty ||
            peerId is! String ||
            peerId.isEmpty) {
          return;
        }
        payload = jsonEncode({
          'type': 'dm',
          'kind': 'dm',
          'thread_id': threadId,
          'sender_id': peerId,
          'peer_id': peerId,
        });
        debugPrint(
          '[FCM] onMessageOpenedApp → DM thread=$threadId peer=$peerId',
        );
      } else {
        // Default to chat message
        final circleId = message.data['circle_id'];
        if (circleId is! String || circleId.isEmpty) return;
        payload = jsonEncode({'kind': 'chat', 'circle_id': circleId});
        debugPrint(
          '[FCM] onMessageOpenedApp → circle=$circleId payload=$payload',
        );
      }

      _taps.add(payload);
    });
  }

  /// The payload that cold-started the app, read at most once.
  Future<String?> takeLaunchPayload() async {
    if (!isSupported) return null;
    if (_launchPayloadRead) {
      _launchPayloadRead = true;
      return null;
    }
    _launchPayloadRead = true;
    await ensureInitialized();

    // Check if FCM notification cold-started the app
    if (!kIsWeb) {
      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();
      if (initialMessage != null) {
        final kind = initialMessage.data['kind'] ?? initialMessage.data['type'];
        if (kind == 'dm') {
          final threadId = initialMessage.data['thread_id'];
          final peerId =
              initialMessage.data['peer_id'] ??
              initialMessage.data['sender_id'];
          if (threadId is String &&
              threadId.isNotEmpty &&
              peerId is String &&
              peerId.isNotEmpty) {
            debugPrint(
              '[FCM] getInitialMessage → DM thread=$threadId peer=$peerId',
            );
            return jsonEncode({
              'type': 'dm',
              'kind': 'dm',
              'thread_id': threadId,
              'sender_id': peerId,
              'peer_id': peerId,
            });
          }
        } else {
          final circleId = initialMessage.data['circle_id'];
          if (circleId is String && circleId.isNotEmpty) {
            debugPrint('[FCM] getInitialMessage → circle=$circleId');
            return jsonEncode({'kind': 'chat', 'circle_id': circleId});
          }
        }
      }
    }

    // Check local notifications
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse?.payload;
  }

  /// Asks for notification permission once per install.
  ///
  /// The OS is the authority: when notifications are already enabled the
  /// prompt is skipped even if this build has not recorded a request.
  Future<void> ensurePermission(SharedPreferences preferences) async {
    if (!isSupported) return;
    if (preferences.getBool(_permissionAskedKey) ?? false) return;
    await ensureInitialized();

    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.areNotificationsEnabled() == false) {
        await android?.requestNotificationsPermission();
      }
    } else {
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }

    // A denial is recorded too: the system prompt only makes sense once, and
    // a member can still enable the channel from Settings later.
    await preferences.setBool(_permissionAskedKey, true);
  }

  Future<void> _initialize() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings(icon),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null) _taps.add(payload);
      },
    );

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        warmthChannelId,
        warmthChannelName,
        description: warmthChannelDescription,
        importance: Importance.high,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        chatChannelId,
        chatChannelName,
        description: chatChannelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        countdownChannelId,
        countdownChannelName,
        description: countdownChannelDescription,
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ),
    );
  }
}
