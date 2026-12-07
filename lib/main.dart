import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'login_page.dart';
import 'home_page.dart';
import 'owner_home_page.dart';
import 'fill_profile_page.dart';
import 'firebase_options.dart';
import 'admin_dashboard.dart';
import 'notification_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

const Color primaryTeal = Color(0xFF147D73);
const Color lightTeal = Color(0xFF34D195);
const Color accentOrange = Color(0xFFF59E0B);
const Color bgLight = Color(0xFFF8FAFC);

final ValueNotifier<bool> isHardcodedAdminNotifier = ValueNotifier(false);

/// Tracks which user the device FCM token was already persisted for, so
/// AuthWrapper rebuilds (auth events, hourly token refresh) cannot repeat the
/// work. Reset on failure so the next rebuild retries.
String? _fcmTokenSavedFor;

Future<void> _saveFcmTokenOnce(String userId) async {
  try {
    final fcmToken = await FirebaseMessaging.instance.getToken();
    if (fcmToken == null) {
      debugPrint("FCM token unavailable, will retry on next rebuild");
      return;
    }

    final cacheKey = '$userId:$fcmToken';
    if (_fcmTokenSavedFor == cacheKey) return;
    _fcmTokenSavedFor = cacheKey;

    await Supabase.instance.client
        .from('profiles')
        .update({'fcm_token': fcmToken}).eq('id', userId);

    debugPrint("FCM Token saved: $fcmToken");
  } catch (e) {
    _fcmTokenSavedFor = null;
    debugPrint("Error saving FCM token: $e");
  }
}

Future<void> _requestPushPermissionAsync() async {
  try {
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    debugPrint('Push permission status: ${settings.authorizationStatus}');
  } catch (e) {
    debugPrint("Push permission request skipped: $e");
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  await Future.wait([
    () async {
      try {
        await Supabase.initialize(
          url: dotenv.env['SUPABASE_URL']!,
          anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
        );
      } catch (e) {
        debugPrint('❌ Supabase initialization failed: $e');
      }
    }(),
    () async {
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
        FirebaseMessaging.onBackgroundMessage(
            firebaseMessagingBackgroundHandler);
        FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
          try {
            final userId = Supabase.instance.client.auth.currentUser?.id;
            if (userId == null) return;
            await Supabase.instance.client
                .from('profiles')
                .update({'fcm_token': token}).eq('id', userId);
          } catch (e) {
            debugPrint("Error persisting refreshed FCM token: $e");
          }
        });
      } catch (e) {
        debugPrint("❌ Firebase initialization failed: $e");
      }
    }(),
  ]);

  await NotificationService.instance.init(navigatorKey);
  NotificationService.instance.wireForegroundMessaging();

  runApp(const MyApp());

  // Request OS notification permission asynchronously after first frame
  unawaited(_requestPushPermissionAsync());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData.light(useMaterial3: true);
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Trimso',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        primaryColor: primaryTeal,
        scaffoldBackgroundColor: bgLight,
        textTheme: GoogleFonts.poppinsTextTheme(baseTheme.textTheme),
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryTeal,
          primary: primaryTeal,
          secondary: accentOrange,
          surface: Colors.white,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1E293B),
          elevation: 0,
          scrolledUnderElevation: 0.5,
          titleTextStyle: GoogleFonts.poppins(
            color: const Color(0xFF1E293B),
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryTeal,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentTextStyle: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      builder: (context, child) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            final FocusScopeNode currentFocus = FocusScope.of(context);
            if (!currentFocus.hasPrimaryFocus &&
                currentFocus.focusedChild != null) {
              FocusManager.instance.primaryFocus?.unfocus();
            }
          },
          child: child,
        );
      },
      home: const SplashScreen(),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  String? _cachedUserId;
  Future<Map<String, dynamic>?>? _profileFuture;

  Future<Map<String, dynamic>?> _fetchUserProfile(String userId) async {
    try {
      return await Supabase.instance.client
          .from('profiles')
          .select('full_name, user_type, is_suspended')
          .eq('id', userId)
          .maybeSingle();
    } catch (_) {
      // Fallback if is_suspended column migration has not been run yet
      return await Supabase.instance.client
          .from('profiles')
          .select('full_name, user_type')
          .eq('id', userId)
          .maybeSingle();
    }
  }

  Future<Map<String, dynamic>?> _getProfileFuture(String userId) {
    if (_cachedUserId != userId || _profileFuture == null) {
      _cachedUserId = userId;
      _profileFuture = _fetchUserProfile(userId);
    }
    return _profileFuture!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          debugPrint("🔑 AuthState Change: ${snapshot.data!.event}");
        }

        final session = snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;
        final user = session?.user;

        if (user == null) {
          _fcmTokenSavedFor = null;
          _cachedUserId = null;
          _profileFuture = null;
          return const LoginPage();
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _saveFcmTokenOnce(user.id);
        });

        return FutureBuilder<Map<String, dynamic>?>(
          future: _getProfileFuture(user.id),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: SpinKitPulsingGrid(color: primaryTeal, size: 54.0),
                ),
              );
            }

            final profile = snap.data;
            if (profile?['is_suspended'] == true) {
              return _SuspendedAccountView(
                onSignOut: () async {
                  _fcmTokenSavedFor = null;
                  _cachedUserId = null;
                  _profileFuture = null;
                  await Supabase.instance.client.auth.signOut();
                },
              );
            }

            final String userType =
                (profile?['user_type'] ?? 'customer').toString().toLowerCase();

            if (userType == 'admin') {
              return const AdminNavigationWrapper();
            }

            if (profile == null ||
                profile['full_name'] == null ||
                (profile['full_name'] as String).trim().isEmpty) {
              return const FillProfilePage();
            }

            if (userType == 'barber' || userType == 'owner') {
              return const OwnerHomePage();
            } else {
              return const HomePage();
            }
          },
        );
      },
    );
  }
}

class _SuspendedAccountView extends StatelessWidget {
  final Future<void> Function() onSignOut;
  const _SuspendedAccountView({required this.onSignOut});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.block_rounded,
                      color: Colors.redAccent, size: 52),
                ),
                const SizedBox(height: 20),
                Text(
                  'Account Suspended',
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Your account has been suspended by an administrator. Please contact trimso.co@gmail.com for assistance.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: const Color(0xFF64748B),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: 200,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: onSignOut,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryTeal,
                    ),
                    child: const Text('Back to Login'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<double> _logoScaleAnimation;

  final Color splashBgColor = const Color(0xFF1C8E8E);

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.0, 0.35, curve: Curves.easeIn)),
    );

    _logoScaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic)),
    );

    _scaleAnimation = Tween<double>(begin: 0.0, end: 50.0).animate(
      CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.25, 1.0, curve: Curves.easeInOutExpo)),
    );

    _controller.forward();

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        Navigator.pushReplacement(
          context,
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) =>
                const AuthWrapper(),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
              return FadeTransition(opacity: animation, child: child);
            },
            transitionDuration: const Duration(milliseconds: 300),
          ),
        );
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(
      const AssetImage('assets/file_00000000e3d47209a901dd74614a9f90.png'),
      context,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _scaleAnimation,
            builder: (context, child) {
              return Transform.scale(
                scale: _scaleAnimation.value,
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: splashBgColor,
                    shape: BoxShape.circle,
                  ),
                ),
              );
            },
          ),
          Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: ScaleTransition(
                scale: _logoScaleAnimation,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/file_00000000e3d47209a901dd74614a9f90.png',
                          width: 176,
                          height: 176,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
