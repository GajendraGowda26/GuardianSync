import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sensors_plus/sensors_plus.dart';

class TelemetryService {
  final List<double> _smvWindow = [];
  StreamSubscription<AccelerometerEvent>? _accelerometerSub;
  Timer? _syncTimer;

  bool get isRunning => _syncTimer != null && _syncTimer!.isActive;

  /// Starts live accelerometer signal processing and batch posts features every 10 seconds.
  void startTelemetryCollection(String uid, String apiUrl) {
    if (isRunning) {
      debugPrint("⚠️ Telemetry collection already running. Skipping duplicate init.");
      return;
    }

    if (uid.isEmpty) {
      debugPrint("❌ Telemetry Start Aborted: Valid UID is required.");
      return;
    }

    debugPrint("🤖 GuardianSync: Starting live accelerometer math collection for UID: $uid...");

    // 1️⃣ Listen to raw accelerometer streams (m/s²)
    _accelerometerSub = accelerometerEventStream().listen((AccelerometerEvent event) {
      double smv = sqrt(pow(event.x, 2) + pow(event.y, 2) + pow(event.z, 2));
      _smvWindow.add(smv);
    });

    // 2️⃣ Compile statistical feature vectors every 10 seconds
    _syncTimer = Timer.periodic(const Duration(seconds: 10), (timer) async {
      if (_smvWindow.isEmpty) return;

      final List<double> currentSamples = List<double>.from(_smvWindow);
      _smvWindow.clear();

      // 3️⃣ Math Feature Engineering
      double mean = currentSamples.reduce((a, b) => a + b) / currentSamples.length;
      double variance = currentSamples.map((smv) => pow(smv - mean, 2)).reduce((a, b) => a + b) / currentSamples.length;
      double standardDeviation = sqrt(variance);

      bool motionDetected = standardDeviation > 0.1;

      // 4️⃣ Ship payload to FastAPI backend
      try {
        final String cleanApiUrl = apiUrl.endsWith('/') ? apiUrl.substring(0, apiUrl.length - 1) : apiUrl;

        final response = await http.post(
          Uri.parse('$cleanApiUrl/api/logs'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'uid': uid, // Uses the active UID passed to the service
            'timestamp': DateTime.now().toUtc().toIso8601String(),
            'device_unlocked': true,
            'motion_detected': motionDetected,
            'motion_std': double.parse(standardDeviation.toStringAsFixed(4)),
          }),
        );
        debugPrint("📡 Telemetry Sync [$uid] Response: ${response.statusCode}");
      } catch (e) {
        debugPrint("❌ Telemetry Sync Failure: $e");
      }
    });
  }

  /// Stops stream subscriptions and periodic timer cleanly.
  void stopTelemetryCollection() {
    _accelerometerSub?.cancel();
    _syncTimer?.cancel();
    _accelerometerSub = null;
    _syncTimer = null;
    _smvWindow.clear();
    debugPrint("🛑 Telemetry collection suspended cleanly.");
  }

  /// Reset active emergency alerts and reset status to 'Safe' in Firestore via FastAPI.
  Future<bool> resetUserAlarm(String uid, String apiUrl) async {
    if (uid.isEmpty) {
      debugPrint("❌ Alarm Reset Failed: Invalid UID.");
      return false;
    }

    final String cleanApiUrl = apiUrl.endsWith('/') ? apiUrl.substring(0, apiUrl.length - 1) : apiUrl;
    final url = Uri.parse('$cleanApiUrl/api/users/$uid/reset');

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        debugPrint("🔄 Alarm reset successfully for $uid!");
        return true;
      } else {
        debugPrint("❌ Failed to reset alarm [HTTP ${response.statusCode}]: ${response.body}");
        return false;
      }
    } catch (e) {
      debugPrint("🔌 Connection error during reset: $e");
      return false;
    }
  }
}