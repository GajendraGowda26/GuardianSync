import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Service & Screen Imports
import 'package:frontend/core/services/background_service_manager.dart';
import 'package:frontend/features/passive_check/presentation/passive_check_screen.dart';
import 'package:frontend/features/splash/splash_screen.dart';
import 'package:frontend/features/onboarding/presentation/onboarding_screen.dart';

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Initialize Firebase
  try {
    await Firebase.initializeApp();
    debugPrint("🔥 Firebase App pipeline initialized successfully!");
  } catch (e) {
    debugPrint("❌ Failed to initialize Firebase natively: $e");
  }

  // 2. Load Environment Variables
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("Error loading .env file: $e");
  }

  // 3. Cache API URL for Background Isolate Access
  final String apiUrl = dotenv.get('API_BASE_URL', fallback: 'http://10.82.106.190:8000');
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_url', apiUrl);
  } catch (e) {
    debugPrint("⚠️ Failed to cache API URL for background isolate: $e");
  }

  // 4. Request System Permissions BEFORE Initializing Service
  try {
    if (await Permission.notification.isDenied) {
      await Permission.notification.request();
    }
  } catch (e) {
    debugPrint("⚠️ Notification permission request skipped/failed: $e");
  }

  // 5. Spin up the Isolate-Safe Background Daemon
  try {
    await BackgroundServiceManager.initializeService();
    debugPrint("✅ Background telemetry isolate initialized safely.");
  } catch (e) {
    debugPrint("❌ Failed to initialize background isolate: $e");
  }

  runApp(const GuardianSyncApp());
}

class GuardianSyncApp extends StatelessWidget {
  const GuardianSyncApp({super.key});

  @override
  Widget build(BuildContext context) {
    final String clerkPublishableKey = dotenv.get('CLERK_PUBLISHABLE_KEY', fallback: '');
    final String apiUrl = dotenv.get('API_BASE_URL', fallback: 'http://10.82.106.190:8000');

    debugPrint('🚀 DEBUG: Flutter is currently looking for backend at: ---> "$apiUrl"');

    return ClerkAuth(
      config: ClerkAuthConfig(publishableKey: clerkPublishableKey),
      child: MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        title: 'GuardianSync',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
          useMaterial3: true,
        ),
        home: const SplashScreenWrapper(),
        routes: {
          '/auth': (context) => AuthenticationGate(apiUrl: apiUrl),
          '/home': (context) => PassiveCheckScreen(apiUrl: apiUrl),
        },
      ),
    );
  }
}

class SplashScreenWrapper extends StatefulWidget {
  const SplashScreenWrapper({super.key});

  @override
  State<SplashScreenWrapper> createState() => _SplashScreenWrapperState();
}

class _SplashScreenWrapperState extends State<SplashScreenWrapper> {
  @override
  void initState() {
    super.initState();
    _navigateToAuth();
  }

  void _navigateToAuth() async {
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed('/auth');
  }

  @override
  Widget build(BuildContext context) {
    return const SplashScreen();
  }
}

class AuthenticationGate extends StatefulWidget {
  final String apiUrl;
  const AuthenticationGate({super.key, required this.apiUrl});

  @override
  State<AuthenticationGate> createState() => _AuthenticationGateState();
}

class _AuthenticationGateState extends State<AuthenticationGate> {
  Future<bool>? _onboardingFuture;
  String? _cachedUid;

  Future<bool> _checkOnboardingStatus(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    
    // Check local cache first for instant routing
    bool? localStatus = prefs.getBool('onboarding_completed_$uid');
    if (localStatus == true) {
      return true;
    }

    // Fallback to checking the backend server
    try {
      final response = await http
          .get(Uri.parse('${widget.apiUrl}/api/users/$uid'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        bool isCompleted = data['onboarding_completed'] == true;
        if (isCompleted) {
          await prefs.setBool('onboarding_completed_$uid', true);
        }
        return isCompleted;
      }
    } catch (e) {
      debugPrint("Error fetching onboarding status: $e");
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ClerkAuthBuilder(
        builder: (context, authState) {
          if (authState.session != null) {
            final String uid = authState.session!.user.id;

            // Prevent redundant HTTP calls on every state rebuild
            if (_cachedUid != uid) {
              _cachedUid = uid;
              SharedPreferences.getInstance().then((prefs) {
                prefs.setString('active_user_uid', uid);
              });
              _onboardingFuture = _checkOnboardingStatus(uid);
            }

            return FutureBuilder<bool>(
              future: _onboardingFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: Color(0xFF00C853)),
                  );
                }

                if (snapshot.hasData && snapshot.data == true) {
                  return PassiveCheckScreen(apiUrl: widget.apiUrl);
                }

                return OnboardingScreen(
                  uid: uid,
                  backendUrl: widget.apiUrl,
                );
              },
            );
          }

          return const Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: ClerkAuthentication(),
              ),
            ),
          );
        },
      ),
    );
  }
}