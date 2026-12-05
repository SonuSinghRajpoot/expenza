import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';

/// Handles notifications for export completion. Tapping opens the file.
class ExportNotificationService {
  static final ExportNotificationService _instance =
      ExportNotificationService._internal();
  factory ExportNotificationService() => _instance;

  ExportNotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  // A new channel id is needed for the new (quieter) importance: Android
  // keeps an existing channel's settings. The old one is deleted below.
  static const String _oldChannelId = 'expenza_export';
  static const String _channelId = 'expenza_report_exports';
  static const String _channelName = 'Report exports';
  static const String _channelDescription =
      'Tells you when an Excel or PDF report is ready to open.';
  static const String _smallIcon = 'ic_stat_expenza';

  /// Initialize. Call from main() before runApp.
  Future<void> initialize() async {
    if (_initialized) return;
    if (kIsWeb) return;

    const androidSettings = AndroidInitializationSettings(_smallIcon);
    const initSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.deleteNotificationChannel(channelId: _oldChannelId);
      // Low importance: shows in the shade without sound or a heads-up popup;
      // the user is already in the app when an export finishes.
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.low,
        ),
      );
    }

    _initialized = true;
  }

  void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) {
      OpenFilex.open(payload);
    }
  }

  /// Show notification that export completed. Tap to open file.
  Future<void> showExportReady({
    required String filePath,
    required String fileType,
  }) async {
    if (!_initialized) return;
    if (kIsWeb) return;

    // Android 13+: ask for notification permission in context (right after
    // the user's first export), not at app launch.
    if (Platform.isAndroid) {
      final status = await Permission.notification.status;
      if (status.isDenied) {
        final result = await Permission.notification.request();
        if (!result.isGranted) return;
      } else if (!status.isGranted) {
        return; // permanently denied or restricted: the in-app message is enough
      }
    }

    final fileName = filePath.replaceAll('\\', '/').split('/').last;

    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.low,
      priority: Priority.low,
      icon: _smallIcon,
      color: Color(0xFF2563EB),
      autoCancel: true,
      category: AndroidNotificationCategory.status,
    );

    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      id: 0,
      title: '$fileType report ready',
      body: '$fileName · Tap to open',
      notificationDetails: details,
      payload: filePath,
    );
  }
}
