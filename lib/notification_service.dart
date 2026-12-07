import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/intl.dart';
import 'firebase_options.dart';

// Channel IDs
const String kBookingRequestsChannelId = 'booking_requests_channel';
const String kBookingRequestsChannelName = 'Urgent Booking Requests';
const String kBookingRequestsChannelDesc =
    'High importance alerts for incoming barber appointment requests.';

const String kGeneralNotificationsChannelId = 'general_notifications_channel';
const String kGeneralNotificationsChannelName = 'General Notifications';
const String kGeneralNotificationsChannelDesc =
    'Standard notifications for updates, reminders, and messages.';

// Action IDs (Android uses our own IDs, iOS comes from AppDelegate.swift)
const String kActionAccept = 'action_accept_booking';
const String kActionDecline = 'action_decline_booking';
const String kIosActionAccept = 'ACCEPT_ACTION';
const String kIosActionDecline = 'DECLINE_ACTION';

final FlutterLocalNotificationsPlugin _localNotifications =
    FlutterLocalNotificationsPlugin();

// A booking can legitimately produce several urgent alerts (request, then a
// reschedule request), so dedupe on type+booking and only for a short window.
const Duration _urgentDedupeWindow = Duration(minutes: 2);
final Map<String, DateTime> _recentUrgentNotifications = <String, DateTime>{};

bool _isDuplicateUrgent(String key) {
  final now = DateTime.now();
  _recentUrgentNotifications.removeWhere(
      (_, shownAt) => now.difference(shownAt) > _urgentDedupeWindow);
  if (_recentUrgentNotifications.containsKey(key)) return true;
  _recentUrgentNotifications[key] = now;
  return false;
}

bool _isUrgentType(String type) =>
    type == 'booking_request' ||
    type == 'booking_new' ||
    type == 'reschedule_request' ||
    type == 'addon_request';

int _stableNotificationId(String key) {
  var hash = 0;
  for (final unit in key.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash;
}

// Brand teal, duplicated here so this file does not import main.dart
const Color _snackBarColor = Color(0xFF147D73);

GlobalKey<NavigatorState>? _navigatorKey;
Future<void>? _backgroundDepsFuture;

/// Top-level or static action handler required for background action taps on Android
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) {
  _handleNotificationAction(notificationResponse);
}

/// Helper function to process Accept/Decline action taps
Future<void> _handleNotificationAction(NotificationResponse response) async {
  final String? actionId = response.actionId;
  final String? payload = response.payload;

  if (payload == null || payload.isEmpty) return;

  // Payload format: "<bookingId>:<type>" (e.g. "42:reschedule_request").
  // Legacy notifications with a bare integer ID are treated as booking_request.
  int? bookingId;
  String notificationType = 'booking_request';
  if (payload.contains(':')) {
    final parts = payload.split(':');
    bookingId = int.tryParse(parts[0]);
    notificationType = parts.sublist(1).join(':'); // rejoin in case type contains ':'
  } else {
    bookingId = int.tryParse(payload);
  }
  if (bookingId == null) return;

  // Taps can arrive on a background isolate where neither Supabase nor the
  // notifications plugin has been set up yet.
  await _ensureBackgroundDependencies();

  final bool isAccept =
      actionId == kActionAccept || actionId == kIosActionAccept;
  final bool isDecline =
      actionId == kActionDecline || actionId == kIosActionDecline;

  if (isAccept || isDecline) {
    debugPrint(
        '⚡ Notification Action ${isAccept ? 'ACCEPT' : 'DECLINE'} tapped for booking: $bookingId (type: $notificationType)');
    final status = isAccept ? 'accepted' : 'rejected';
    await _updateBookingFromNotification(bookingId, status, notificationType);
    NotificationService.onBookingHandledFromNotification?.call(bookingId, status);
  }

  // Cancel the notification after action
  await _localNotifications.cancel(bookingId);
}

/// Brings up Firebase, Supabase and the local-notifications plugin inside the
/// background isolate used by notification action taps. Safe to call from the
/// main isolate too: every step is a no-op once initialised.
Future<void> _ensureBackgroundDependencies() {
  return _backgroundDepsFuture ??= _initBackgroundDependencies();
}

Future<void> _initBackgroundDependencies() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    }
  } catch (e) {
    debugPrint('❌ Background Firebase init failed: $e');
  }

  try {
    if (dotenv.isInitialized == false) {
      await dotenv.load(fileName: '.env');
    }
    final url = dotenv.env['SUPABASE_URL'];
    final anonKey = dotenv.env['SUPABASE_ANON_KEY'];
    if (url == null || anonKey == null) {
      throw StateError('Supabase credentials are missing from .env');
    }
    await Supabase.initialize(url: url, anonKey: anonKey);
  } catch (e) {
    debugPrint('❌ Background Supabase init failed: $e');
  }

  try {
    await NotificationService.instance.initForBackgroundIsolate();
  } catch (e) {
    debugPrint('❌ Background notifications init failed: $e');
  }

  await _waitForSession();
}

/// `Supabase.initialize` kicks off session recovery without awaiting it, so a
/// background action arriving right after init would otherwise run RLS checks
/// against no user and silently fail.
Future<void> _waitForSession(
    {Duration timeout = const Duration(seconds: 10)}) async {
  try {
    final auth = Supabase.instance.client.auth;
    if (auth.currentSession != null) return;

    final completer = Completer<void>();
    final subscription = auth.onAuthStateChange.listen((state) {
      if (state.session != null && !completer.isCompleted) {
        completer.complete();
      }
    });

    try {
      await completer.future.timeout(timeout);
    } on TimeoutException {
      debugPrint(
          '⚠️ No Supabase session restored in background isolate; action may be rejected by RLS.');
    } finally {
      await subscription.cancel();
    }
  } catch (e) {
    debugPrint('❌ Could not wait for Supabase session: $e');
  }
}

/// Supabase status update execution from notification actions.
/// [notificationType] is the original type encoded in the notification payload
/// (e.g. 'reschedule_request', 'booking_request'). It is used to guard against
/// stale reschedule notifications arriving after the reschedule was already
/// processed in-app (at which point reschedule_requested is reset to false in DB).
Future<void> _updateBookingFromNotification(
    int bookingId, String status, [String notificationType = 'booking_request']) async {
  try {
    final client = Supabase.instance.client;
    final bool accepted = status == 'accepted';

    if (client.auth.currentSession == null) {
      debugPrint(
          '❌ No Supabase session available; cannot $status booking $bookingId from notification.');
      return;
    }

    final bookingRes = await client
        .from('bookings')
        .select(
            'user_id, salon_id, status, reschedule_requested, reschedule_date, barber_shops(name)')
        .eq('id', bookingId)
        .maybeSingle();

    if (bookingRes == null) return;

    final customerId = bookingRes['user_id'];
    final salonId = bookingRes['salon_id'];
    final salonName = (bookingRes['barber_shops'] as Map?)?['name'] ?? 'Salon';
    final bool isReschedule = bookingRes['reschedule_requested'] == true;
    final String? rescheduleDate = bookingRes['reschedule_date'] as String?;
    final String currentStatus = (bookingRes['status'] ?? '').toString();

    // Bug fix: A reschedule notification whose action arrives after the reschedule
    // was already handled in-app will find reschedule_requested=false and
    // status='pending'. Without the type check, this would fall through to the
    // else branch and wrongly do a plain accept/reject on the entire booking.
    // Bail out early when the notification was originally for a reschedule but
    // the DB already shows reschedule_requested=false (already processed).
    final bool notificationWasForReschedule =
        notificationType == 'reschedule_request';
    if (notificationWasForReschedule && !isReschedule) {
      debugPrint(
          'ℹ️ Booking $bookingId reschedule was already handled; ignoring stale notification action.');
      return;
    }

    // A stale notification (already handled on another device or by the
    // in-app popup) must not flip a rejected/declined booking back.
    if (!isReschedule && currentStatus != 'pending') {
      debugPrint(
          'ℹ️ Booking $bookingId is already $currentStatus; ignoring notification action.');
      return;
    }

    if (isReschedule) {
      // A plain status update would leave reschedule_requested=true and never
      // move the appointment, so the request has to go through its own RPC.
      await client.rpc(
        accepted ? 'accept_reschedule' : 'reject_reschedule',
        params: {'p_booking_id': bookingId},
      );
    } else {
      await client
          .from('bookings')
          .update({'status': status}).eq('id', bookingId);
    }

    String title;
    String message;
    String type;

    if (isReschedule) {
      final String newTimeText = rescheduleDate != null
          ? DateFormat('MMM dd, hh:mm a')
              .format(DateTime.parse(rescheduleDate).toLocal())
          : 'the new time';
      title = accepted ? 'Reschedule Accepted' : 'Reschedule Declined';
      message = accepted
          ? 'Your reschedule request for $salonName was approved. New time: $newTimeText'
          : 'Your reschedule request for $salonName was declined.';
      type = accepted ? 'reschedule_accepted' : 'reschedule_rejected';
    } else {
      title = accepted ? 'Appointment Accepted' : 'Appointment Rejected';
      message = accepted
          ? 'Your appointment at $salonName is confirmed!'
          : 'Your booking request at $salonName was not accepted.';
      type = accepted ? 'booking_accepted' : 'booking_rejected';
    }

    await client.from('inbox_messages').insert({
      'user_id': customerId,
      'salon_id': salonId,
      'booking_id': bookingId,
      'title': title,
      'message': message,
      'type': type,
      'is_read': false,
    });

    // The action ran on the owner's device, so the customer only learns about
    // it if this device pushes the update to them.
    try {
      await client.functions.invoke('send-push-notification', body: {
        'user_id': customerId,
        'title': title,
        'body': message,
        'type': type,
        'booking_id': bookingId,
      });
    } catch (e) {
      debugPrint('❌ Push notification to customer failed: $e');
    }
  } catch (e) {
    debugPrint('❌ Error updating booking from notification: $e');
  }
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static GlobalKey<NavigatorState>? get navigatorKey => _navigatorKey;

  /// Callback to alert the UI (e.g. Barber Dashboard) of an incoming urgent booking request
  static void Function(String bookingId, String type)? onUrgentBookingReceived;

  /// Callback when a booking was accepted or rejected from notification tray
  static void Function(int bookingId, String status)?
      onBookingHandledFromNotification;

  bool _isInitialized = false;
  StreamSubscription<RemoteMessage>? _onMessageSub;

  Future<void> init(GlobalKey<NavigatorState> navigatorKey) async {
    _navigatorKey = navigatorKey;
    await _initPlugin(
      onDidReceiveNotificationResponse: (response) {
        _handleNotificationAction(response);
        if (response.actionId == null || response.actionId!.isEmpty) {
          // Body tapped -> Navigate to main screen
          navigatorKey.currentState?.popUntil((route) => route.isFirst);
          final String? rawPayload = response.payload;
          if (rawPayload != null && rawPayload.isNotEmpty) {
            // Payload format: "<bookingId>:<type>" — parse both parts.
            final bId = rawPayload.contains(':')
                ? rawPayload.split(':').first
                : rawPayload;
            final bType = rawPayload.contains(':')
                ? rawPayload.split(':').sublist(1).join(':')
                : 'booking_request';
            onUrgentBookingReceived?.call(bId, bType);
          }
        }
      },
    );

    // When the app is launched *by* accepting/declining, the tap never reaches
    // onDidReceiveNotificationResponse - it is only exposed through the launch
    // details. Without this the action was silently ignored on a cold start.
    try {
      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      final response = launchDetails?.notificationResponse;
      final actionId = response?.actionId;
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        if (actionId != null && actionId.isNotEmpty) {
          // Do not block startup on the booking RPC + push.
          unawaited(_handleNotificationAction(response!));
        } else if (response?.payload != null && response!.payload!.isNotEmpty) {
          // Payload may be "<bookingId>:<type>" — extract just the booking ID
          // for the in-app callback.
          final rawPayload = response.payload!;
          final bId = rawPayload.contains(':') ? rawPayload.split(':').first : rawPayload;
          final bType = rawPayload.contains(':')
              ? rawPayload.split(':').sublist(1).join(':')
              : 'booking_request';
          WidgetsBinding.instance.addPostFrameCallback((_) {
            onUrgentBookingReceived?.call(bId, bType);
          });
        }
      }
    } catch (e) {
      debugPrint('❌ Failed to read notification launch details: $e');
    }
  }

  /// Initialise the plugin from the FCM background isolate, which has no
  /// navigator to route taps to.
  Future<void> initForBackgroundIsolate() => _initPlugin();

  Future<void> _initPlugin({
    void Function(NotificationResponse response)?
        onDidReceiveNotificationResponse,
  }) async {
    if (_isInitialized) return;

    // 1. Android Initialization Settings
    const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');

    // 2. iOS Initialization Settings
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings =
        InitializationSettings(android: androidInit, iOS: iosInit);

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    // 3. Create Android Notification Channels
    if (Platform.isAndroid) {
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (androidPlugin != null) {
        // Urgent Channel
        const urgentChannel = AndroidNotificationChannel(
          kBookingRequestsChannelId,
          kBookingRequestsChannelName,
          description: kBookingRequestsChannelDesc,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        );

        // General Channel
        const generalChannel = AndroidNotificationChannel(
          kGeneralNotificationsChannelId,
          kGeneralNotificationsChannelName,
          description: kGeneralNotificationsChannelDesc,
          importance: Importance.defaultImportance,
          playSound: true,
          enableVibration: true,
        );

        await androidPlugin.createNotificationChannel(urgentChannel);
        await androidPlugin.createNotificationChannel(generalChannel);
      }
    }

    _isInitialized = true;
  }

  /// Registers the foreground FCM listener once for the whole app lifetime.
  ///
  /// Keeping this here (instead of inside a widget build) means a failed token
  /// fetch can no longer leave the app with no foreground popup at all.
  void wireForegroundMessaging() {
    if (_onMessageSub != null) return;
    _onMessageSub = FirebaseMessaging.onMessage.listen(_onForegroundMessage);
  }

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    final data = message.data;
    final String title =
        (message.notification?.title ?? data['title'] ?? '').toString();
    final String body =
        (message.notification?.body ?? data['body'] ?? '').toString();

    debugPrint('📬 Foreground FCM message received: ${message.data}');
    if (title.isEmpty && body.isEmpty) return;

    final String type = (data['type'] ?? '').toString();
    final String bookingId = (data['booking_id'] ?? '').toString();

    // Booking requests must stay actionable even when the owner already has
    // the app open, so show a real notification instead of a plain SnackBar.
    if (_isUrgentType(type) && bookingId.isNotEmpty) {
      await showUrgentBookingNotification(
        bookingId: bookingId,
        type: type,
        title: title.isNotEmpty ? title : 'New Booking Request!',
        body: body.isNotEmpty
            ? body
            : 'You have a new appointment booking request.',
      );
      // Immediately notify the active in-app view so the popup displays reliably
      onUrgentBookingReceived?.call(bookingId, type);
      return;
    }

    // While the app is in the foreground the OS shows no system notification,
    // so this SnackBar is the only popup the user gets.
    final context = _navigatorKey?.currentContext;
    if (context == null || !context.mounted) {
      debugPrint('ℹ️ No mounted navigator context, foreground popup skipped.');
      return;
    }

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    final String text = title.isEmpty
        ? body
        : body.isEmpty
            ? title
            : '$title\n$body';

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: _snackBarColor,
          duration: const Duration(seconds: 5),
        ),
      );
  }

  /// Show an urgent notification for new pending booking requests or reschedules
  Future<void> showUrgentBookingNotification({
    required String bookingId,
    required String title,
    required String body,
    String type = 'booking_request',
  }) async {
    final String dedupeKey = '$type:$bookingId';
    if (_isDuplicateUrgent(dedupeKey)) {
      debugPrint(
          'ℹ️ Urgent $type notification for booking $bookingId already shown. Skipping duplicate.');
      return;
    }

    // Encode both booking ID and notification type in the payload so that the
    // action handler can distinguish reschedule vs regular booking notifications.
    // Format: "<bookingId>:<type>" (e.g. "42:reschedule_request").
    final String payload = '$bookingId:$type';
    final int notificationId =
        int.tryParse(bookingId) ?? _stableNotificationId(dedupeKey);

    final androidDetails = AndroidNotificationDetails(
      kBookingRequestsChannelId,
      kBookingRequestsChannelName,
      channelDescription: kBookingRequestsChannelDesc,
      importance: Importance.max,
      priority: Priority.high,
      color: const Color(0xFF147D73),
      playSound: true,
      enableVibration: true,
      visibility: NotificationVisibility.public,
      styleInformation: BigTextStyleInformation(body),
      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction(
          kActionAccept,
          'Accept',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          kActionDecline,
          'Decline',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    final details =
        NotificationDetails(android: androidDetails, iOS: iosDetails);

    await _localNotifications.show(
      notificationId,
      title,
      body,
      details,
      payload: payload,
    );
  }

  /// Show a normal app notification
  Future<void> showNormalNotification({
    required String id,
    required String title,
    required String body,
  }) async {
    // Never reuse the raw booking ID here: an urgent request for the same
    // booking would otherwise be silently replaced by a low-priority update.
    final int notificationId = _stableNotificationId('normal:$id');

    const androidDetails = AndroidNotificationDetails(
      kGeneralNotificationsChannelId,
      kGeneralNotificationsChannelName,
      channelDescription: kGeneralNotificationsChannelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      playSound: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details =
        NotificationDetails(android: androidDetails, iOS: iosDetails);

    await _localNotifications.show(
      notificationId,
      title,
      body,
      details,
      payload: id,
    );
  }

  /// Cancel a specific notification
  Future<void> cancelNotification(String bookingId) async {
    final int notificationId = int.tryParse(bookingId) ?? bookingId.hashCode;
    await _localNotifications.cancel(notificationId);
  }
}

/// Background FCM message handler entry point
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint("📬 Background FCM message received: ${message.data}");

  // This isolate only displays a notification; actions boot the app and go
  // through _ensureBackgroundDependencies (Supabase session included).
  try {
    await NotificationService.instance.initForBackgroundIsolate();
  } catch (e) {
    debugPrint('❌ Background notifications init failed: $e');
  }

  final data = message.data;
  final String type = (data['type'] ?? '').toString();
  final String bookingId = (data['booking_id'] ?? '').toString();

  final String title =
      message.notification?.title ?? data['title'] ?? 'Booking Update';
  final String body =
      message.notification?.body ?? data['body'] ?? '';

  // Reschedule requests need the same heads-up + Accept/Decline treatment as
  // new bookings, otherwise the owner only gets a silent low-priority alert.
  if (_isUrgentType(type)) {
    if (bookingId.isEmpty) {
      // Without a booking ID the actions have nothing to act on.
      await NotificationService.instance.showNormalNotification(
        id: 'urgent-${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        body: body,
      );
      return;
    }
    await NotificationService.instance.showUrgentBookingNotification(
      bookingId: bookingId,
      type: type,
      title: title.isNotEmpty ? title : 'New Booking Request!',
      body: body.isNotEmpty
          ? body
          : 'You have a new appointment booking request.',
    );
  } else if (body.isNotEmpty || title.isNotEmpty) {
    // Normal notification
    await NotificationService.instance.showNormalNotification(
      id: bookingId.isNotEmpty
          ? bookingId
          : DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      body: body,
    );
  }
}
