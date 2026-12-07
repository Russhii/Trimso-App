import 'package:flutter/material.dart';
import 'dart:async';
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

    // Keyed by token as well as user: after a logout the token is deleted, so
    // the next login must persist the new token even for the same account.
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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  try {
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL']!,
      anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
    );
  } catch (e) {
    debugPrint('❌ Supabase initialization failed: $e');
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Firebase rotates device tokens; without this the stored token goes stale
    // and the device silently stops receiving pushes.
    FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
      try {
        final userId = Supabase.instance.client.auth.currentUser?.id;
        if (userId == null) return;
        await Supabase.instance.client
            .from('profiles')
            .update({'fcm_token': token}).eq('id', userId);
        debugPrint("FCM Token refreshed for $userId");
      } catch (e) {
        debugPrint("Error persisting refreshed FCM token: $e");
      }
    });

    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    debugPrint('User granted permission: ${settings.authorizationStatus}');
  } catch (e) {
    debugPrint("❌ Firebase initialization failed: $e");
  }

  // Initialize Notification Service
  await NotificationService.instance.init(navigatorKey);

  // Foreground FCM popup is wired once at app scope: registering it inside a
  // widget build meant a failed getToken() left the app with no popup at all,
  // and every rebuild stacked another duplicate listener.
  NotificationService.instance.wireForegroundMessaging();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Salon App',
      theme: ThemeData(
        brightness: Brightness.light,
        primaryColor: primaryTeal,
        scaffoldBackgroundColor: Colors.grey[50],
        textTheme: GoogleFonts.poppinsTextTheme(ThemeData.light().textTheme),
        colorScheme: ColorScheme.fromSwatch(primarySwatch: Colors.teal)
            .copyWith(secondary: primaryTeal),
        useMaterial3: true,
      ),
      builder: (context, child) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            final FocusScopeNode currentFocus = FocusScope.of(context);
            if (!currentFocus.hasPrimaryFocus && currentFocus.focusedChild != null) {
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

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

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
          return const LoginPage();
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _saveFcmTokenOnce(user.id);
        });

        return FutureBuilder(
          future: Supabase.instance.client
              .from('profiles')
              .select('full_name, user_type')
              .eq('id', user.id)
              .maybeSingle(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: SpinKitPulsingGrid(color: primaryTeal, size: 60.0),
                ),
              );
            }

            final profile = snap.data;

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
      duration: const Duration(milliseconds: 1200),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.0, 0.3, curve: Curves.easeIn)),
    );

    _logoScaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic)),
    );

    _scaleAnimation = Tween<double>(begin: 0.0, end: 50.0).animate(
      CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.3, 1.0, curve: Curves.easeInOutExpo)),
    );

    _controller.forward();

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        Navigator.pushReplacement(
          context,
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) =>
                const AuthWrapper(),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
              return FadeTransition(opacity: animation, child: child);
            },
            transitionDuration: const Duration(milliseconds: 400),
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
                child: ClipOval(
                  child: Image.asset(
                    'assets/file_00000000e3d47209a901dd74614a9f90.png',
                    width: 190,
                    height: 190,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
