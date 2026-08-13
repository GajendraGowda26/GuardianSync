import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------------------
// TOP-LEVEL BACKGROUND ENTRY POINT (ISOLATE SAFE - NO MAIN ISOLATE IMPORTS)
// ---------------------------------------------------------------------------
@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  WidgetsFlutterBinding.ensureInitialized();

  // Listen for stop command sent from UI
  service.on('stopService').listen((event) {
    service.stopSelf();
  });

  final List<double> bgSmvWindow = [];
  bool bgMotionDetected = false;

  // Listen to accelerometer events safely in background isolate
  accelerometerEventStream().listen((AccelerometerEvent event) {
    double smv = sqrt(pow(event.x, 2) + pow(event.y, 2) + pow(event.z, 2));
    bgSmvWindow.add(smv);
    bgMotionDetected = (event.x.abs() > 1.5 || event.y.abs() > 1.5 || event.z.abs() > 1.5);
  });

  // Periodic Telemetry Transmission Loop
  Timer.periodic(const Duration(seconds: 10), (timer) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? activeUid = prefs.getString('active_user_uid');
      final String? apiUrl = prefs.getString('api_url') ?? "http://10.82.106.190:8000";

      if (activeUid == null || bgSmvWindow.isEmpty) return;

      final List<double> currentSamples = List<double>.from(bgSmvWindow);
      bgSmvWindow.clear();

      double mean = currentSamples.reduce((a, b) => a + b) / currentSamples.length;
      double variance = currentSamples
          .map((smv) => pow(smv - mean, 2))
          .reduce((a, b) => a + b) / currentSamples.length;
      double standardDeviation = sqrt(variance);
      double currentMotionStd = double.parse(standardDeviation.toStringAsFixed(4));

      // 🟢 PRINT TO FRONTEND TERMINAL FOR REAL-TIME PROOF
      debugPrint('📡 [24/7 DAEMON] Pushing telemetry -> UID: $activeUid | Motion Std: $currentMotionStd');

      await http.post(
        Uri.parse('$apiUrl/api/logs'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'uid': activeUid,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'device_unlocked': true,
          'motion_detected': bgMotionDetected,
          'motion_std': currentMotionStd,
        }),
      );
    } catch (e) {
      debugPrint('❌ Background Telemetry Push Failed: $e');
    }
  });
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  return true;
}

// ---------------------------------------------------------------------------
// BACKGROUND SERVICE MANAGER CLASS (RUNS IN MAIN UI ISOLATE)
// ---------------------------------------------------------------------------
class BackgroundServiceManager {
  static Future<void> initializeService() async {
    final service = FlutterBackgroundService();

    // 1. Create native notification channel to prevent Android 13/14 crash
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'guardiansync_foreground', // Unique Channel ID
      'GuardianSync Foreground Service',
      description: 'Maintains GuardianSync passive telemetry in background.',
      importance: Importance.low,
    );

    final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
        FlutterLocalNotificationsPlugin();

    // Register channel directly with Android native system
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    // 2. Configure the background service
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onStart,
        autoStart: true,
        isForegroundMode: true,
        notificationChannelId: 'guardiansync_foreground',
        initialNotificationTitle: 'GuardianSync Active',
        initialNotificationContent: 'Passive safety monitoring running...',
        foregroundServiceNotificationId: 888,
      ),
      iosConfiguration: IosConfiguration(
        autoStart: true,
        onForeground: onStart,
        onBackground: onIosBackground,
      ),
    );
  }
}