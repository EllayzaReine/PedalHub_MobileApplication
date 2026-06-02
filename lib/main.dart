import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'config/supabase_config.dart';
import 'config/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/bike_provider.dart';
import 'providers/notification_provider.dart';
import 'screens/startup_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/reset_password_screen.dart';
import 'screens/face_registration_screen_advanced.dart';
import 'screens/main/main_navigation.dart';
import 'screens/borrowing/short_term_active_ride_screen.dart';
import 'screens/semestral/active_longterm_ride_screen.dart';

import 'screens/semestral/longterm_status.dart';
import 'screens/semestral/renewal_status_screen_version2.dart';
import 'screens/borrowing/short_term_review_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'services/firebase_service.dart';
import 'firebase_options.dart';
import 'providers/dev_test_provider.dart'; // add this import

// ── Must be top-level — empty is intentional ──────────────────────────────────
// Geolocator and other plugins crash in background isolate so we keep this empty.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundMessageHandler(RemoteMessage message) async {}

// ── Global navigator key for deep-linking from notification tap ───────────────
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final ValueNotifier<String> emailVerifiedNotifier = ValueNotifier<String>('');
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Firebase first
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(firebaseBackgroundMessageHandler);

  // 2. Supabase second
  await SupabaseConfig.initialize();

  runApp(const PedalhubApp());
}

class PedalhubApp extends StatelessWidget {
  const PedalhubApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => BikeProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => DevTestProvider()),
      ],
      child: MaterialApp(
        title: 'Pedalhub',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        navigatorKey: navigatorKey,
        home: const AuthChecker(),
      ),
    );
  }
}

// =============================================================================
//  AuthChecker — decides which screen to show on app start
// =============================================================================

class AuthChecker extends StatefulWidget {
  const AuthChecker({Key? key}) : super(key: key);

  @override
  State<AuthChecker> createState() => _AuthCheckerState();
}

class _AuthCheckerState extends State<AuthChecker> {
  bool _isLoading = true;
  Widget? _initialScreen;
  String? _errorMessage;
  StreamSubscription? _authSubscription;

  @override
  void initState() {
    super.initState();
    _checkAuth();
    _listenForPasswordRecovery();
  }

  void _listenForPasswordRecovery() {
    _authSubscription = SupabaseConfig.client.auth.onAuthStateChange.listen((
      data,
    ) {
      // Password reset deep link → go to reset screen
      if (data.event == AuthChangeEvent.passwordRecovery) {
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
            (route) => false,
          );
        }
        return;
      }

      // Email change confirmed via setup-callback deep link →
      // app is already on SetupScreen which has its own listener,
      // so we just do nothing here and let SetupScreen handle it.
      if (data.event.name == 'emailChangeConfirmed' ||
          data.event.name == 'userUpdated') {
        final email = SupabaseConfig.client.auth.currentUser?.email ?? '';
        if (email.isNotEmpty && !email.endsWith('@pedalhub.com')) {
          emailVerifiedNotifier.value = email;
        }
        return;
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _checkAuth() async {
    try {
      await Future.any([
        _performCheck(),
        Future.delayed(
          const Duration(seconds: 10),
          () => throw TimeoutException('Auth check timed out'),
        ),
      ]);
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _errorMessage = 'Connection timeout. Please try again.';
          _initialScreen = const StartupScreen();
          _isLoading = false;
        });
      }
    } catch (e) {
      print('Auth check error: $e');
      if (mounted) {
        setState(() {
          _initialScreen = const StartupScreen();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _performCheck() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final result = await auth.checkAuthStatus();

    if (!mounted) return;

    // Not logged in → Startup
    if (result['isAuthenticated'] != true) {
      setState(() {
        _initialScreen = const StartupScreen();
        _isLoading = false;
      });
      return;
    }

    final userId = result['userId'] as String;

    // Save FCM token immediately after auth — regardless of setup state.
    // First-time users going through setup/face reg screens also need their
    // token saved so they receive notifications after completing onboarding.
    FirebaseService.instance
        .initializeTokenOnly(userId: userId)
        .catchError((e) => debugPrint('FCM token save error: $e'));

    // First login → Setup
    if (result['isFirstLogin'] == true) {
      setState(() {
        _initialScreen = SetupScreen(
          userId: userId,
          schoolId: result['schoolId'] ?? '',
          fullName: result['fullName'] ?? '',
          userType: result['userType'] ?? 'student',
          department: result['department'] ?? '',
          email: result['email'] ?? '',
        );
        _isLoading = false;
      });
      return;
    }

    // Setup done but no face data → Face Registration
    if (result['needsFaceRegistration'] == true) {
      setState(() {
        _initialScreen = FaceRegistrationScreenAdvanced(userId: userId);
        _isLoading = false;
      });
      return;
    }

    // ── Fully set up — safe to initialize Firebase here ───────────────────
    await FirebaseService.instance.initialize(
      userId: userId, // ← pass userId directly
      onNotificationTap: _handleNotificationDeepLink,
    );

    // Check for active ride sessions
    final activeSession = await _checkActiveSession(userId);
    if (!mounted) return;

    if (activeSession != null) {
      if (activeSession['sessionType'] == 'semestral' ||
          activeSession['sessionType'] == 'long_term') {
        setState(() {
          _initialScreen = ActiveLongTermRideScreen(
            sessionId: activeSession['sessionId'],
            bikeNumber: activeSession['bikeNumber'],
            applicationId: activeSession['applicationId'] ?? 0,
            userId: userId,
          );
          _isLoading = false;
        });
      } else {
        setState(() {
          _initialScreen = ShortTermActiveRideScreen(
            destination: activeSession['destination'] ?? 'Unknown',
            bikeNumber: activeSession['bikeNumber'] ?? 'Unknown',
            sessionId: activeSession['sessionId'],
            selectedDurationMinutes: activeSession['durationMinutes'] ?? 240,
          );
          _isLoading = false;
        });
      }
      return;
    }

    // All good → Home
    setState(() {
      _initialScreen = MainNavigation();
      _isLoading = false;
    });
  }

  Future<Map<String, dynamic>?> _checkActiveSession(String userId) async {
    try {
      final response = await SupabaseConfig.client
          .from('borrowing_sessions')
          .select(
            'id, session_type, destination_address, bike_id, selected_duration_minutes, application_id, status',
          )
          .eq('user_id', userId)
          .inFilter('status', [
            'active',
            'parked',
            'return_initiated',
            'overdue',
          ])
          .order('start_time', ascending: false)
          .limit(1)
          .maybeSingle();

      if (response == null) return null;

      final bikeResponse = await SupabaseConfig.client
          .from('bikes')
          .select('bike_number')
          .eq('id', response['bike_id'])
          .maybeSingle();

      if (bikeResponse == null) return null;

      return {
        'sessionId': response['id'],
        'sessionType': response['session_type'],
        'destination': response['destination_address'],
        'bikeNumber': bikeResponse['bike_number'],
        'durationMinutes': response['selected_duration_minutes'],
        'applicationId': response['application_id'],
      };
    } catch (e) {
      print('Error checking active session: $e');
      return null;
    }
  }

  // ── Notification deep-link handler ─────────────────────────────────────────
  void _handleNotificationDeepLink(Map<String, dynamic> data) {
    final relatedType = data['related_type'] as String?;
    final relatedId = data['related_id'] as String?;

    if (relatedType == null || relatedId == null) return;

    final id = int.tryParse(relatedId);
    if (id == null) return;

    switch (relatedType) {
      case 'renewal_application':
        navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => RenewalStatusScreenVersion2(
              renewalApplicationId: id,
              sessionId:
                  0, // placeholder — screen will fetch the correct session
            ),
          ),
        );
        break;
      case 'semestral_application':
        navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => LongTermStatusScreen(applicationId: id),
          ),
        );
        break;
      case 'short_term_request':
        navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => ShortTermReviewScreen(requestId: id),
          ),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.whiteColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                'assets/icon/app_icon.png',
                width: 80,
                height: 80,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.directions_bike,
                  size: 80,
                  color: AppTheme.redColor,
                ),
              ),
              const SizedBox(height: 24),
              CircularProgressIndicator(color: AppTheme.redColor),
              const SizedBox(height: 16),
              Text(
                'Initializing...',
                style: TextStyle(
                  fontSize: 16,
                  color: AppTheme.darkColor.withOpacity(0.7),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(fontSize: 14, color: AppTheme.redColor),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _isLoading = true;
                      _errorMessage = null;
                    });
                    _checkAuth();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.redColor,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return _initialScreen ?? const StartupScreen();
  }
}
