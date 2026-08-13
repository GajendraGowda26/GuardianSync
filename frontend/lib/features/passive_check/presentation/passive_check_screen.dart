import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:sensors_plus/sensors_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:frontend/features/contacts/presentation/contacts_screen.dart';
import 'package:frontend/features/passive_check/data/telemetry_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PassiveCheckScreen extends StatefulWidget {
  final String apiUrl;
  const PassiveCheckScreen({super.key, required this.apiUrl});

  @override
  State<PassiveCheckScreen> createState() => _PassiveCheckScreenState();
}

class _PassiveCheckScreenState extends State<PassiveCheckScreen> with WidgetsBindingObserver {
  bool _localSafeOverride = false;

  double _accelX = 0.0;
  double _accelY = 0.0;
  double _accelZ = 0.0;
  bool _motionDetected = false;

  final List<double> _smvWindow = [];
  double _currentMotionStd = 0.0;

  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  Timer? _automationTimer;

  String? _activeUid;
  final TelemetryService _telemetryService = TelemetryService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _accelerometerSubscription = accelerometerEventStream().listen((AccelerometerEvent event) {
      if (!mounted) return;

      double smv = sqrt(pow(event.x, 2) + pow(event.y, 2) + pow(event.z, 2));
      _smvWindow.add(smv);

      bool currentMotionState = (event.x.abs() > 1.5 || event.y.abs() > 1.5 || event.z.abs() > 1.5);

      if (_motionDetected != currentMotionState ||
          (_accelX - event.x).abs() > 0.2 ||
          (_accelY - event.y).abs() > 0.2 ||
          (_accelZ - event.z).abs() > 0.2) {
        setState(() {
          _accelX = event.x;
          _accelY = event.y;
          _accelZ = event.z;
          _motionDetected = currentMotionState;
        });
      }
    });

    _automationTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _sendAutomatedTelemetry();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      debugPrint("📱 App Resumed: Triggering stream refresh...");
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accelerometerSubscription?.cancel();
    _automationTimer?.cancel();
    super.dispose();
  }

  Future<void> _sendAutomatedTelemetry() async {
    if (_smvWindow.isEmpty || !mounted || _activeUid == null) return;

    final List<double> currentSamples = List<double>.from(_smvWindow);
    _smvWindow.clear();

    double mean = currentSamples.reduce((a, b) => a + b) / currentSamples.length;
    double variance = currentSamples.map((smv) => pow(smv - mean, 2)).reduce((a, b) => a + b) / currentSamples.length;
    double standardDeviation = sqrt(variance);

    _currentMotionStd = double.parse(standardDeviation.toStringAsFixed(4));

    try {
      await http.post(
        Uri.parse('${widget.apiUrl}/api/logs'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'uid': _activeUid,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'device_unlocked': true,
          'motion_detected': _motionDetected,
          'motion_std': _currentMotionStd,
        }),
      );
    } catch (e) {
      debugPrint('❌ Telemetry Sync Failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ClerkAuth.of(context).session;
    final String currentUid = session?.user?.id ?? "user_3Guw48trgUDRnfvzDKiihR2hJsD";

    if (_activeUid != currentUid) {
      _activeUid = currentUid;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setString('active_user_uid', _activeUid!);
      });
    }

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(_activeUid)
          .snapshots(includeMetadataChanges: true),
      builder: (streamContext, snapshot) {
        // Prevents screen flash by maintaining current view state during reconnects
        String status = "Safe";
        String? bufferInitiatedAt;
        List<dynamic> activeContacts = [];

        if (snapshot.hasData && snapshot.data != null && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          final realFirestoreStatus = data['status'] ?? "Safe";

          if (realFirestoreStatus != "Safe" && _localSafeOverride) {
            _localSafeOverride = false;
          }

          bufferInitiatedAt = data['buffer_initiated_at'];
          activeContacts = data['emergency_contacts'] ?? [];
          status = _localSafeOverride ? "Safe" : realFirestoreStatus;

          debugPrint("🔥 Live Stream Status: $status | User: $_activeUid");
        }

        Color themeColor;
        Color cardColor;
        IconData statusIcon;
        String statusTitle;
        String statusSubtitle;

        if (status == "Verification Buffer Active") {
          themeColor = Colors.amber[700]!;
          cardColor = Colors.amber.withOpacity(0.08);
          statusIcon = Icons.hourglass_empty_rounded;
          statusTitle = "Safety Verification Pending";
          statusSubtitle = "Are you safe? Clear this warning before countdown ends!";
        } else if (status == "Emergency Alert") {
          themeColor = Colors.red[700]!;
          cardColor = Colors.red.withOpacity(0.08);
          statusIcon = Icons.gpp_bad_rounded;
          statusTitle = "EMERGENCY ALERT ACTIVE";
          statusSubtitle = "SOS Broadcast complete. Critical alerts sent to your Trusted Circle.";
        } else {
          themeColor = Colors.deepPurple;
          cardColor = Colors.deepPurple.withOpacity(0.05);
          statusIcon = Icons.shield_rounded;
          statusTitle = "Passive Monitoring Active";
          statusSubtitle = "Automated background sync interval: 10s";
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('GuardianSync Dashboard'),
            backgroundColor: themeColor.withOpacity(0.1),
            elevation: 0,
            actions: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: status == "Emergency Alert" ? const SizedBox.shrink() : const ClerkUserButton(),
              )
            ],
          ),
          body: Container(
            color: themeColor.withOpacity(0.02),
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(statusIcon, color: themeColor, size: 90),
                    const SizedBox(height: 24),
                    Text(
                      statusTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: themeColor),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      child: Text(
                        statusSubtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                    ),
                    if (status == "Verification Buffer Active" && bufferInitiatedAt != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16.0),
                        key: const ValueKey('countdown_holder'),
                        child: _CountdownTimerWidget(
                          bufferInitiatedAt: bufferInitiatedAt,
                          onTimeout: () {},
                        ),
                      ),
                    const SizedBox(height: 24),
                    if (status == "Emergency Alert")
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 8.0),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(0.1),
                            border: Border.all(color: Colors.red[400]!, width: 1.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.contact_phone, color: Colors.red[700]),
                                  const SizedBox(width: 8),
                                  Text(
                                    "Notified Trusted Contacts:",
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red[900], fontSize: 14),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              activeContacts.isEmpty
                                  ? const Text("⚠️ No emergency contacts configured in system database.",
                                      style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic))
                                  : Column(
                                      children: activeContacts.map((contact) {
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 4.0),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(contact['name'] ?? 'Unknown Name',
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                              Text(contact['phone'] ?? '',
                                                  style: const TextStyle(fontFamily: 'monospace', color: Colors.grey, fontSize: 13)),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                            ],
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32.0),
                      child: Card(
                        color: cardColor,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: themeColor.withOpacity(0.2)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            children: [
                              Text(
                                'Live Motion: ${_motionDetected ? "MOVING" : "STILL"}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _motionDetected ? Colors.red : Colors.green,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Window Motion Std Dev: $_currentMotionStd',
                                style: TextStyle(fontWeight: FontWeight.bold, color: themeColor, fontSize: 13),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'X: ${_accelX.toStringAsFixed(2)} | Y: ${_accelY.toStringAsFixed(2)} | Z: ${_accelZ.toStringAsFixed(2)}',
                                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    if (status != "Safe")
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: status == "Emergency Alert" ? Colors.red[600] : Colors.green[600],
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 3,
                                ),
                                icon: Icon(status == "Emergency Alert" ? Icons.lock_open : Icons.security, size: 24),
                                label: Text(
                                  status == "Emergency Alert" ? 'RESET SYSTEM STATE - I AM SAFE' : 'I AM SAFE - CLEAR ALARM',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                                ),
                                onPressed: () async {
                                  bool resetSuccess = await _telemetryService.resetUserAlarm(
                                    _activeUid!,
                                    widget.apiUrl,
                                  );

                                  if (resetSuccess && mounted) {
                                    setState(() {
                                      _localSafeOverride = true;
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    if (status != "Emergency Alert")
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => ContactsScreen(apiUrl: widget.apiUrl),
                                ),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: themeColor, width: 1.5),
                              foregroundColor: themeColor,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.people_outline, size: 22),
                            label: const Text(
                              'Manage Emergency Contacts',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 32),
                    status == "Safe"
                        ? const Column(
                            children: [
                              CircularProgressIndicator(strokeWidth: 2),
                              SizedBox(height: 16),
                              Text('Streaming live sensor telemetry to server...',
                                  style: TextStyle(color: Colors.grey, fontSize: 13)),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.warning_amber_rounded, color: themeColor, size: 18),
                              const SizedBox(width: 8),
                              Text(
                                status == "Emergency Alert"
                                    ? 'SYSTEM LOCKED IN EMERGENCY DISTRESS.'
                                    : 'System locked in Warning Mode.',
                                style: TextStyle(color: themeColor, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CountdownTimerWidget extends StatefulWidget {
  final String bufferInitiatedAt;
  final VoidCallback onTimeout;

  const _CountdownTimerWidget({
    required this.bufferInitiatedAt,
    required this.onTimeout,
  });

  @override
  State<_CountdownTimerWidget> createState() => _CountdownTimerWidgetState();
}

class _CountdownTimerWidgetState extends State<_CountdownTimerWidget> {
  late Timer _timer;
  int _secondsLeft = 10;

  @override
  void initState() {
    super.initState();
    _calculateTimeRemaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _calculateTimeRemaining();
    });
  }

  void _calculateTimeRemaining() {
    if (!mounted) {
      _timer.cancel();
      return;
    }

    final startTime = DateTime.parse(widget.bufferInitiatedAt).toLocal();
    final now = DateTime.now();
    final difference = now.difference(startTime).inSeconds;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _secondsLeft = max(0, 10 - difference);
      });

      if (_secondsLeft <= 0) {
        _timer.cancel();
        widget.onTimeout();
      }
    });
  }

  @override
  void dispose() {
    if (_timer.isActive) {
      _timer.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.amber[900],
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        "Escalating in: $_secondsLeft seconds",
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}