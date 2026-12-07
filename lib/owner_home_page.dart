import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'barber_shop_details_page.dart';
import 'profile_page.dart';
import 'opening_hours_editor.dart';
import 'owner_moderation_tracker.dart';
import 'promotion_page.dart';
import 'package:audioplayers/audioplayers.dart';
import 'notification_service.dart';

const Color accentOrange = Color(0xFF147D73);
const Color primaryTeal = Color(0xFF147D73);
const Color bgLight = Color(0xFFF8FAFC);
const Color textDark = Color(0xFF1E293B);
const Color textGray = Color(0xFF64748B);
const Color borderLight = Color(0xFFE2E8F0);
const Color cardBg = Colors.white;

class OwnerHomePage extends StatefulWidget {
  const OwnerHomePage({super.key});

  @override
  State<OwnerHomePage> createState() => _OwnerHomePageState();
}

class _OwnerHomePageState extends State<OwnerHomePage> {
  int _selectedIndex = 0;
  final PageController _pageController = PageController();

  List<Map<String, dynamic>> _allShops = [];
  Map<String, dynamic>? _selectedShop;
  bool _isLoadingShops = true;

  @override
  void initState() {
    super.initState();
    _loadAllShops();
  }

  Future<void> _loadAllShops() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final response = await Supabase.instance.client
          .from('barber_shops')
          .select()
          .eq('owner_id', userId)
          .order('created_at');

      final List<Map<String, dynamic>> shops =
          List<Map<String, dynamic>>.from(response);

      if (mounted) {
        setState(() {
          _allShops = shops;
          _selectedShop = shops.isNotEmpty ? shops.first : null;
          _isLoadingShops = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading shops: $e");
      if (mounted) setState(() => _isLoadingShops = false);
    }
  }

  void _changeShop(Map<String, dynamic> newShop) {
    setState(() => _selectedShop = newShop);
  }

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
    _pageController.jumpToPage(index);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingShops) {
      return const Scaffold(
        body:
            Center(child: SpinKitPulsingGrid(color: accentOrange, size: 50.0)),
      );
    }

    return Scaffold(
      backgroundColor: bgLight,
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _selectedShop == null
              ? _NoShopView(onRefresh: _loadAllShops)
              : _DashboardTab(
                  selectedShop: _selectedShop!,
                  allShops: _allShops,
                  onShopChanged: _changeShop,
                  onRefresh: _loadAllShops,
                ),
          _selectedShop == null
              ? _NoShopView(onRefresh: _loadAllShops)
              : _AcceptedBookingsTab(selectedShop: _selectedShop!),
          _selectedShop == null
              ? _NoShopView(onRefresh: _loadAllShops)
              : _MyShopTab(
                  selectedShop: _selectedShop!,
                  onRefresh: _loadAllShops,
                ),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: cardBg,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          backgroundColor: cardBg,
          selectedItemColor: accentOrange,
          unselectedItemColor: textGray,
          showUnselectedLabels: true,
          type: BottomNavigationBarType.fixed,
          elevation: 0,
          selectedLabelStyle: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: GoogleFonts.poppins(fontSize: 11),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_outlined),
              activeIcon: Icon(Icons.dashboard),
              label: 'Requests',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.calendar_month_outlined),
              activeIcon: Icon(Icons.calendar_month),
              label: 'Schedule',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.storefront_outlined),
              activeIcon: Icon(Icons.storefront),
              label: 'My Shop',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}

class _NoShopView extends StatelessWidget {
  final VoidCallback onRefresh;

  const _NoShopView({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: accentOrange.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.storefront_rounded,
                    size: 72, color: accentOrange),
              ),
              const SizedBox(height: 24),
              Text(
                "No Salon Yet",
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                "Create your barber shop to start receiving bookings",
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 15,
                  color: textGray,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                icon: const Icon(Icons.add_business_rounded, size: 20),
                label: Text(
                  "Create Shop",
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentOrange,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const BarberShopDetailsPage()),
                  ).then((_) => onRefresh());
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardTab extends StatefulWidget {
  final Map<String, dynamic> selectedShop;
  final List<Map<String, dynamic>> allShops;
  final Function(Map<String, dynamic>) onShopChanged;
  final VoidCallback onRefresh;

  const _DashboardTab({
    required this.selectedShop,
    required this.allShops,
    required this.onShopChanged,
    required this.onRefresh,
  });

  @override
  State<_DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<_DashboardTab>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  @override
  bool get wantKeepAlive => true;

  List<Map<String, dynamic>> _bookings = [];
  bool _isBookingsLoading = false;
  late bool _isShopOpen;
  final TextEditingController _offerCtrl = TextEditingController();

  final AudioPlayer _audioPlayer = AudioPlayer();
  RealtimeChannel? _bookingChannel;
  bool _isRinging = false;

  bool _isAlertShowing = false;
  dynamic _currentAlertBookingId;
  final Set<dynamic> _handledBookingIds = <dynamic>{};
  bool _realtimeSubscribed = false;
  int _realtimeRetries = 0;
  static const int _maxRealtimeRetries = 5;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.onUrgentBookingReceived = (bookingId, type) {
      if (!mounted) return;
      _handleIncomingBookingNotification(bookingId);
    };
    NotificationService.onBookingHandledFromNotification = (bookingId, status) {
      _handledBookingIds.add(bookingId);
      _handledBookingIds.add(bookingId.toString());
      if (_currentAlertBookingId?.toString() == bookingId.toString() &&
          _isAlertShowing) {
        final nav = NotificationService.navigatorKey?.currentState ??
            Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) {
          nav.pop();
        }
        _isAlertShowing = false;
        _currentAlertBookingId = null;
        _stopRinging();
      }
      _loadBookingsForShop(widget.selectedShop['id']);
    };
    _initShopData();
    _setupRealtime();
    _audioPlayer.setReleaseMode(ReleaseMode.loop);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.onUrgentBookingReceived = null;
    NotificationService.onBookingHandledFromNotification = null;
    _removeBookingChannel();
    _stopRinging();
    _audioPlayer.dispose();
    _offerCtrl.dispose();
    super.dispose();
  }

  /// Stable topic per shop.
  String get _bookingTopic => 'bookings_shop_${widget.selectedShop['id']}';

  Future<void> _removeBookingChannel() async {
    final channel = _bookingChannel;
    _bookingChannel = null;
    _realtimeSubscribed = false;
    if (channel == null) return;
    try {
      await Supabase.instance.client.removeChannel(channel);
    } catch (e) {
      debugPrint("Error removing booking channel: $e");
    }
  }

  Future<void> _setupRealtime() async {
    final shopId = widget.selectedShop['id'];
    if (shopId == null) return;
    await _removeBookingChannel();

    if (!mounted) return;

    final channel = Supabase.instance.client
        .channel(_bookingTopic)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'salon_id',
            value: shopId,
          ),
          callback: (payload) {
            debugPrint("Realtime booking change: ${payload.eventType}");
            if (!mounted) return;
            final dynamic newRecord = payload.newRecord;
            final dynamic newId = newRecord is Map ? newRecord['id'] : null;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _loadBookingsForShop(shopId, targetBookingId: newId);
            });
          },
        );

    _bookingChannel = channel;

    channel.subscribe((status, error) {
      // Ignore callbacks from a channel that has already been replaced.
      if (!mounted || _bookingChannel != channel) return;

      debugPrint("Realtime subscribe status: $status ${error ?? ''}");

      if (status == RealtimeSubscribeStatus.subscribed) {
        _realtimeSubscribed = true;
        _realtimeRetries = 0;
        return;
      }

      _realtimeSubscribed = false;

      if (status == RealtimeSubscribeStatus.timedOut ||
          status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.closed) {
        if (_realtimeRetries < _maxRealtimeRetries) {
          _realtimeRetries++;
          debugPrint(
              "Realtime re-subscribe $_realtimeRetries/$_maxRealtimeRetries");
          Future.delayed(Duration(seconds: 2 * _realtimeRetries), () {
            if (mounted && _bookingChannel == channel) _setupRealtime();
          });
        }
      }

      // Fall back to a direct reload so any pending request still produces its popup.
      _loadBookingsForShop(shopId);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;

    // Reset retry counter on resume so reconnection is always attempted
    _realtimeRetries = 0;
    if (!_realtimeSubscribed) _setupRealtime();

    // Catch up on anything that arrived while we were away
    _loadBookingsForShop(widget.selectedShop['id']);
  }

  Future<void> _handleIncomingBookingNotification(String bookingIdStr) async {
    final parsedId = int.tryParse(bookingIdStr);
    final targetId = parsedId ?? bookingIdStr;
    if (_handledBookingIds.contains(targetId) ||
        _handledBookingIds.contains(parsedId) ||
        _handledBookingIds.contains(bookingIdStr)) {
      return;
    }

    try {
      final res = await Supabase.instance.client
          .from('bookings')
          .select('salon_id')
          .eq('id', targetId)
          .maybeSingle();

      if (res != null && res['salon_id'] != null) {
        final int bookingSalonId = (res['salon_id'] as num).toInt();
        final int? currentShopId = (widget.selectedShop['id'] as num?)?.toInt();

        if (currentShopId != null && bookingSalonId != currentShopId) {
          final targetShop = widget.allShops.firstWhere(
            (s) => (s['id'] as num?)?.toInt() == bookingSalonId,
            orElse: () => widget.selectedShop,
          );
          if ((targetShop['id'] as num?)?.toInt() != currentShopId) {
            widget.onShopChanged(targetShop);
            return;
          }
        }
      }
    } catch (e) {
      debugPrint("Error auto-switching shop for booking notification: $e");
    }

    _loadBookingsForShop(widget.selectedShop['id'], targetBookingId: targetId);
  }

  void _showIncomingBookingAlert(Map<String, dynamic> booking) {
    final rawId = booking['id'];
    final bookingId = int.tryParse(rawId?.toString() ?? '') ?? rawId;

    if (_isAlertShowing ||
        !mounted ||
        _handledBookingIds.contains(bookingId) ||
        _handledBookingIds.contains(rawId.toString())) {
      return;
    }

    _isAlertShowing = true;
    _currentAlertBookingId = bookingId;
    _startRinging();

    final bool isReschedule = booking['reschedule_requested'] == true;
    final dt = DateTime.tryParse(booking['booking_date'] ?? '')?.toLocal();
    final timeStr = dt != null ? DateFormat('d MMM • h:mm a').format(dt) : '—';

    final String? rawRescheduleDate = booking['reschedule_date'];
    final String newTimeStr = rawRescheduleDate != null
        ? DateFormat('d MMM • h:mm a')
            .format(DateTime.parse(rawRescheduleDate).toLocal())
        : '—';

    final serviceName = booking['service_name'] ?? 'Service';
    final price = booking['price'] ?? 0;
    final reason = booking['reschedule_reason'];
    final customer = booking['customer'] as Map<String, dynamic>? ?? {};
    final customerName = customer['full_name'] as String? ??
        customer['name'] as String? ??
        'Customer';

    final targetContext =
        NotificationService.navigatorKey?.currentContext ?? context;

    showDialog(
      context: targetContext,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: accentOrange.withValues(alpha: 0.3),
                  blurRadius: 40,
                  spreadRadius: 4,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [accentOrange, Color(0xFF0D5C54)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          isReschedule
                              ? Icons.update_rounded
                              : Icons.notifications_active_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isReschedule
                              ? 'Reschedule Request!'
                              : 'New Booking Request!',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 20,
                          ),
                        ),
                        Text(
                          widget.selectedShop['name'] ?? '',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        if (isReschedule) ...[
                          _alertDetailRow(
                              Icons.person_rounded, 'Customer', customerName),
                          const SizedBox(height: 12),
                          _alertDetailRow(
                              Icons.content_cut_rounded, 'Service', serviceName),
                          const SizedBox(height: 12),
                          _alertDetailRow(Icons.history_rounded,
                              'Original Date & Time', timeStr),
                          const SizedBox(height: 12),
                          _alertDetailRow(Icons.event_available_rounded,
                              'Requested New Time', newTimeStr),
                          if (reason != null &&
                              reason.toString().trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _alertDetailRow(Icons.comment_rounded, 'Reason',
                                reason.toString().trim()),
                          ],
                          const SizedBox(height: 12),
                          _alertDetailRow(Icons.currency_rupee_rounded,
                              'Amount', '₹${price.toString()}'),
                        ] else ...[
                          _alertDetailRow(
                              Icons.content_cut_rounded, 'Service', serviceName),
                          const SizedBox(height: 12),
                          _alertDetailRow(
                              Icons.schedule_rounded, 'Date & Time', timeStr),
                          const SizedBox(height: 12),
                          _alertDetailRow(Icons.currency_rupee_rounded,
                              'Amount', '₹${price.toString()}'),
                        ],
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  _handledBookingIds.add(bookingId);
                                  _handledBookingIds.add(bookingId.toString());
                                  _currentAlertBookingId = null;
                                  _isAlertShowing = false;
                                  Navigator.of(dialogCtx).pop();
                                  _stopRinging();
                                  NotificationService.instance
                                      .cancelNotification(bookingId.toString());

                                  if (mounted) {
                                    setState(() {
                                      _bookings.removeWhere(
                                          (b) => b['id'] == bookingId);
                                    });
                                  }

                                  if (isReschedule) {
                                    _rejectRescheduleBooking(booking);
                                  } else {
                                    _updateBookingStatus(booking, 'rejected');
                                  }
                                },
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(14),
                                    border:
                                        Border.all(color: Colors.red.shade200),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.cancel_rounded,
                                          color: Colors.red.shade600, size: 20),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Reject',
                                          style: GoogleFonts.poppins(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                            color: Colors.red.shade600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  _handledBookingIds.add(bookingId);
                                  _handledBookingIds.add(bookingId.toString());
                                  _currentAlertBookingId = null;
                                  _isAlertShowing = false;
                                  Navigator.of(dialogCtx).pop();
                                  _stopRinging();
                                  NotificationService.instance
                                      .cancelNotification(bookingId.toString());

                                  if (mounted) {
                                    setState(() {
                                      _bookings.removeWhere(
                                          (b) => b['id'] == bookingId);
                                    });
                                  }

                                  if (isReschedule) {
                                    _acceptRescheduleBooking(booking);
                                  } else {
                                    _updateBookingStatus(booking, 'accepted');
                                  }
                                },
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [accentOrange, Color(0xFF0D5C54)],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.check_circle_rounded,
                                          color: Colors.white, size: 20),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Accept',
                                          style: GoogleFonts.poppins(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                            color: Colors.white,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      _isAlertShowing = false;
      _currentAlertBookingId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final remaining = _bookings
            .where((b) =>
                !_handledBookingIds.contains(b['id']) &&
                !_handledBookingIds.contains(b['id']?.toString()))
            .toList();
        if (remaining.isNotEmpty) {
          _showIncomingBookingAlert(remaining.first);
        } else {
          _stopRinging();
        }
      });
    });
  }

  Widget _alertDetailRow(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bgLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, color: accentOrange, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  softWrap: true,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _startRinging() async {
    if (_isRinging || !mounted) return;
    setState(() => _isRinging = true);
    debugPrint("🔔 Starting ringing...");
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.play(UrlSource(
        'https://cdn.pixabay.com/download/audio/2021/08/09/audio_3eces7e4fc.mp3?filename=notification-sound-7062.mp3',
      ));
      debugPrint("🔔 Audio started successfully");
    } catch (e) {
      debugPrint("❌ Error playing primary sound: $e");
      try {
        await _audioPlayer.play(UrlSource(
          'https://www.soundjay.com/buttons/sounds/beep-07a.mp3',
        ));
      } catch (e2) {
        debugPrint("❌ Fallback audio also failed: $e2");
      }
    }
  }

  void _stopRinging() async {
    if (!_isRinging) return;
    // dispose() calls this, and setState is not allowed there.
    if (mounted) {
      setState(() => _isRinging = false);
    } else {
      _isRinging = false;
    }
    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint("Error stopping sound: $e");
    }
  }

  Future<void> _checkPendingAndStopRinging() async {
    final pendingCountRes = await Supabase.instance.client
        .from('bookings')
        .select('id')
        .eq('salon_id', widget.selectedShop['id'])
        .or('status.eq.pending,reschedule_requested.eq.true');

    final count = (pendingCountRes as List).length;
    if (count == 0) {
      _stopRinging();
    }
  }

  @override
  void didUpdateWidget(covariant _DashboardTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedShop['id'] != widget.selectedShop['id']) {
      _removeBookingChannel();
      _stopRinging();
      _initShopData();
      _setupRealtime();
    }
  }

  void _initShopData() {
    setState(() {
      _isShopOpen = widget.selectedShop['is_open'] ?? false;
      _offerCtrl.text = widget.selectedShop['today_offer'] ?? '';
    });
    _loadBookingsForShop(widget.selectedShop['id']);
  }

  Future<void> _loadBookingsForShop(int shopId,
      {dynamic targetBookingId}) async {
    if (!mounted) return;
    setState(() => _isBookingsLoading = true);

    try {
      final bookingsRes = await Supabase.instance.client
          .from('bookings')
          .select()
          .eq('salon_id', shopId)
          .or('status.eq.pending,reschedule_requested.eq.true')
          .order('created_at', ascending: false);

      final rawBookings = List<Map<String, dynamic>>.from(bookingsRes);

      // Strict isolation to prevent cross-shop request leakage when owner has multiple shops
      rawBookings.removeWhere((b) => (b['salon_id'] as num?)?.toInt() != shopId);

      List<Map<String, dynamic>> merged = [];
      if (rawBookings.isNotEmpty) {
        final userIds = rawBookings.map((b) => b['user_id']).toSet().toList();
        final profilesRes = await Supabase.instance.client
            .from('profiles')
            .select()
            .filter('id', 'in', userIds);

        final profiles = List<Map<String, dynamic>>.from(profilesRes);

        merged = rawBookings.map((b) {
          final profile = profiles.firstWhere(
            (p) => p['id'] == b['user_id'],
            orElse: () => <String, dynamic>{},
          );
          return {...b, 'customer': profile};
        }).toList();
      }

      // Filter out any bookings handled in this session
      merged.removeWhere((b) =>
          _handledBookingIds.contains(b['id']) ||
          _handledBookingIds.contains(b['id']?.toString()));

      // Ignore a response for a shop the owner already switched away from.
      if (!mounted || shopId != widget.selectedShop['id']) return;

      setState(() {
        _bookings = merged;
        _isBookingsLoading = false;
      });

      if (merged.isNotEmpty) {
        _startRinging();
        if (!_isAlertShowing) {
          Map<String, dynamic>? target;
          if (targetBookingId != null) {
            target = merged.firstWhere(
              (b) => b['id'].toString() == targetBookingId.toString(),
              orElse: () => merged.firstWhere(
                (b) => b['reschedule_requested'] == true,
                orElse: () => merged.first,
              ),
            );
          } else {
            target = merged.firstWhere(
              (b) => b['reschedule_requested'] == true,
              orElse: () => merged.first,
            );
          }
          _showIncomingBookingAlert(target);
        }
      } else {
        _stopRinging();
      }
    } catch (e) {
      debugPrint("Bookings load error: $e");
      if (mounted) setState(() => _isBookingsLoading = false);
    }
  }

  Future<void> _acceptRescheduleBooking(Map<String, dynamic> booking) async {
    final rawId = booking['id'];
    final bookingId = int.tryParse(rawId?.toString() ?? '') ?? rawId;
    final customerId = booking['user_id'];
    final salonId = booking['salon_id'] ?? widget.selectedShop['id'];
    final rawNewDate = booking['reschedule_date'];

    try {
      await Supabase.instance.client.rpc(
        'accept_reschedule',
        params: {'p_booking_id': bookingId},
      );

      final String newTimeText = rawNewDate != null
          ? DateFormat('MMM dd, hh:mm a')
              .format(DateTime.parse(rawNewDate).toLocal())
          : 'new time';

      try {
        await Supabase.instance.client.from('inbox_messages').insert({
          'user_id': customerId,
          'salon_id': salonId,
          'booking_id': bookingId,
          'title': 'Reschedule Accepted',
          'message':
              'Your reschedule request for ${widget.selectedShop['name']} was approved. New time: $newTimeText',
          'type': 'reschedule_accepted',
          'is_read': false,
        });
      } catch (e) {
        debugPrint("Inbox message error: $e");
      }

      try {
        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': customerId,
          'title': 'Reschedule Accepted',
          'body':
              'Your reschedule request for ${widget.selectedShop['name']} was approved. New time: $newTimeText',
          'type': 'reschedule_accepted',
          'booking_id': bookingId,
        });
      } catch (e) {
        debugPrint("Push notification error: $e");
      }

      await _loadBookingsForShop(widget.selectedShop['id']);
      await _checkPendingAndStopRinging();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Reschedule request accepted!"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } on PostgrestException catch (e) {
      _handledBookingIds.remove(bookingId);
      _handledBookingIds.remove(bookingId.toString());
      _loadBookingsForShop(widget.selectedShop['id']);
      if (mounted) {
        String errorMsg = e.message;
        if (e.message.contains('SLOT_CONFLICT') || e.code == 'SLOT_CONFLICT') {
          errorMsg = "Cannot accept: Barber is already booked for this requested time slot.";
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      _handledBookingIds.remove(bookingId);
      _handledBookingIds.remove(bookingId.toString());
      _loadBookingsForShop(widget.selectedShop['id']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _rejectRescheduleBooking(Map<String, dynamic> booking) async {
    final rawId = booking['id'];
    final bookingId = int.tryParse(rawId?.toString() ?? '') ?? rawId;
    final customerId = booking['user_id'];
    final salonId = booking['salon_id'] ?? widget.selectedShop['id'];

    try {
      await Supabase.instance.client.rpc(
        'reject_reschedule',
        params: {'p_booking_id': bookingId},
      );

      try {
        await Supabase.instance.client.from('inbox_messages').insert({
          'user_id': customerId,
          'salon_id': salonId,
          'booking_id': bookingId,
          'title': 'Reschedule Declined',
          'message':
              'Your reschedule request for ${widget.selectedShop['name']} was declined.',
          'type': 'reschedule_rejected',
          'is_read': false,
        });
      } catch (e) {
        debugPrint("Inbox message error: $e");
      }

      try {
        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': customerId,
          'title': 'Reschedule Declined',
          'body':
              'Your reschedule request for ${widget.selectedShop['name']} was declined.',
          'type': 'reschedule_rejected',
          'booking_id': bookingId,
        });
      } catch (e) {
        debugPrint("Push notification error: $e");
      }

      await _loadBookingsForShop(widget.selectedShop['id']);
      await _checkPendingAndStopRinging();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Reschedule request declined"),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      _handledBookingIds.remove(bookingId);
      _handledBookingIds.remove(bookingId.toString());
      _loadBookingsForShop(widget.selectedShop['id']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _updateBookingStatus(Map<String, dynamic> booking, String status) async {
    final rawId = booking['id'];
    final bookingId = int.tryParse(rawId?.toString() ?? '') ?? rawId;
    final salonId = booking['salon_id'] ?? widget.selectedShop['id'];

    String? customerId = booking['user_id']?.toString();
    if (customerId == null || customerId.isEmpty) {
      try {
        final res = await Supabase.instance.client
            .from('bookings')
            .select('user_id')
            .eq('id', bookingId)
            .maybeSingle();
        customerId = res?['user_id']?.toString();
      } catch (e) {
        debugPrint("Error looking up customerId: $e");
      }
    }

    try {
      final update = <String, dynamic>{'status': status};
      if (status == 'rejected') {
        // A rejected booking that keeps reschedule_requested=true still matches
        // the owner's "pending OR reschedule_requested" query, so the alert
        // would come back forever.
        update['reschedule_requested'] = false;
        update['reschedule_date'] = null;
        update['reschedule_reason'] = null;
      }

      await Supabase.instance.client
          .from('bookings')
          .update(update).eq('id', bookingId);

      try {
        await Supabase.instance.client.from('inbox_messages').insert({
          'user_id': customerId,
          'salon_id': salonId,
          'booking_id': bookingId,
          'title': status == 'accepted'
              ? 'Appointment Accepted'
              : 'Appointment Rejected',
          'message': status == 'accepted'
              ? 'Your appointment at ${widget.selectedShop['name']} is confirmed.'
              : 'Unfortunately your booking was not accepted.',
          'type': status == 'accepted' ? 'booking_accepted' : 'booking_rejected',
          'is_read': false,
        });
      } catch (e) {
        debugPrint("Inbox message error: $e");
      }

      try {
        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': customerId,
          'title': status == 'accepted'
              ? 'Appointment Accepted'
              : 'Appointment Rejected',
          'body': status == 'accepted'
              ? 'Your booking at ${widget.selectedShop['name']} is confirmed!'
              : 'Your booking at ${widget.selectedShop['name']} was declined.',
          'type': status == 'accepted' ? 'booking_accepted' : 'booking_rejected',
          'booking_id': bookingId,
        });
      } catch (e) {
        debugPrint("Push notification error: $e");
      }

      await _loadBookingsForShop(widget.selectedShop['id']);
      await _checkPendingAndStopRinging();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(status == 'accepted' ? 'Accepted!' : 'Rejected'),
            backgroundColor: status == 'accepted' ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint("Status update error: $e");
      _handledBookingIds.remove(bookingId);
      _handledBookingIds.remove(bookingId.toString());
      _loadBookingsForShop(widget.selectedShop['id']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to update status: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _toggleStatus(bool value) async {
    setState(() => _isShopOpen = value);
    await Supabase.instance.client
        .from('barber_shops')
        .update({'is_open': value}).eq('id', widget.selectedShop['id']);
  }

  void _showShopSelector() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Select Salon",
                      style: GoogleFonts.poppins(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ...widget.allShops.map((shop) {
                      final isSelected =
                          shop['id'] == widget.selectedShop['id'];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        leading: CircleAvatar(
                          backgroundColor: isSelected
                              ? accentOrange.withValues(alpha: 0.15)
                              : borderLight,
                          child: Text(
                            shop['name'][0].toUpperCase(),
                            style: TextStyle(
                              color: isSelected ? accentOrange : textGray,
                            ),
                          ),
                        ),
                        title: Text(
                          shop['name'],
                          style: GoogleFonts.poppins(
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.w500,
                            color: isSelected ? accentOrange : textDark,
                          ),
                        ),
                        onTap: () {
                          widget.onShopChanged(shop);
                          Navigator.pop(context);
                        },
                      );
                    }),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      leading: CircleAvatar(
                        backgroundColor: accentOrange.withValues(alpha: 0.1),
                        child: const Icon(Icons.add_business_rounded,
                            color: accentOrange),
                      ),
                      title: Text(
                        "Add New Salon",
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const BarberShopDetailsPage()),
                        ).then((_) => widget.onRefresh());
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        title: GestureDetector(
          onTap: _showShopSelector,
          child: Row(
            children: [
              Text(
                "Salon: ",
                style: GoogleFonts.poppins(fontSize: 14, color: textGray),
              ),
              Flexible(
                child: Text(
                  widget.selectedShop['name'] ?? '—',
                  style: GoogleFonts.poppins(
                    color: textDark,
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_down_rounded,
                  color: accentOrange, size: 22),
            ],
          ),
        ),
        actions: [
          if (_isRinging)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.notifications_active_rounded,
                      color: Colors.orange.shade700, size: 28),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: accentOrange,
        onRefresh: () => _loadBookingsForShop(widget.selectedShop['id']),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_isRinging)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.orange.shade700, Colors.orange.shade500],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_active_rounded,
                          color: Colors.white, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Incoming booking requests are waiting!',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Shop Status",
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: textDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isShopOpen ? "Accepting bookings" : "Offline",
                          style: GoogleFonts.poppins(
                              fontSize: 13, color: textGray),
                        ),
                      ],
                    ),
                    Switch.adaptive(
                      value: _isShopOpen,
                      activeThumbColor: accentOrange,
                      inactiveTrackColor: Colors.grey.shade300,
                      onChanged: _toggleStatus,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        "New Booking Requests",
                        style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                      ),
                      if (_bookings.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.orange,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_bookings.length}',
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  IconButton(
                    icon:
                        const Icon(Icons.refresh_rounded, color: accentOrange),
                    onPressed: () =>
                        _loadBookingsForShop(widget.selectedShop['id']),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_isBookingsLoading)
                const Center(
                    child: SpinKitPulsingGrid(color: accentOrange, size: 50.0))
              else if (_bookings.isEmpty)
                _buildEmptyState(
                    "No pending requests", Icons.hourglass_empty_rounded)
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _bookings.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (context, i) {
                    final b = _bookings[i];
                    final bool isReschedule = b['reschedule_requested'] == true;
                    return _BookingCard(
                      booking: b,
                      onAccept: () {
                        final rawId = b['id'];
                        final bookingId =
                            int.tryParse(rawId?.toString() ?? '') ?? rawId;
                        _handledBookingIds.add(bookingId);
                        _handledBookingIds.add(bookingId.toString());
                        NotificationService.instance
                            .cancelNotification(bookingId.toString());
                        if (mounted) {
                          setState(() {
                            _bookings.removeWhere((item) =>
                                item['id'] == bookingId ||
                                item['id']?.toString() == bookingId.toString());
                          });
                        }
                        if (isReschedule) {
                          _acceptRescheduleBooking(b);
                        } else {
                          _updateBookingStatus(b, 'accepted');
                        }
                      },
                      onReject: () {
                        final rawId = b['id'];
                        final bookingId =
                            int.tryParse(rawId?.toString() ?? '') ?? rawId;
                        _handledBookingIds.add(bookingId);
                        _handledBookingIds.add(bookingId.toString());
                        NotificationService.instance
                            .cancelNotification(bookingId.toString());
                        if (mounted) {
                          setState(() {
                            _bookings.removeWhere((item) =>
                                item['id'] == bookingId ||
                                item['id']?.toString() == bookingId.toString());
                          });
                        }
                        if (isReschedule) {
                          _rejectRescheduleBooking(b);
                        } else {
                          _updateBookingStatus(b, 'rejected');
                        }
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(
          children: [
            Icon(icon, size: 64, color: textGray.withValues(alpha: 0.4)),
            const SizedBox(height: 16),
            Text(
              message,
              style: GoogleFonts.poppins(fontSize: 16, color: textGray),
            ),
          ],
        ),
      ),
    );
  }
}

class _AcceptedBookingsTab extends StatefulWidget {
  final Map<String, dynamic> selectedShop;
  const _AcceptedBookingsTab({required this.selectedShop});

  @override
  State<_AcceptedBookingsTab> createState() => _AcceptedBookingsTabState();
}

class _AcceptedBookingsTabState extends State<_AcceptedBookingsTab> {
  List<Map<String, dynamic>> _acceptedBookings = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchAcceptedBookings();
  }

  @override
  void didUpdateWidget(covariant _AcceptedBookingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedShop['id'] != widget.selectedShop['id']) {
      _fetchAcceptedBookings();
    }
  }

  Future<void> _fetchAcceptedBookings() async {
    setState(() => _isLoading = true);
    try {
      final res = await Supabase.instance.client
          .from('bookings')
          .select('*, barber_shops(name)')
          .eq('salon_id', widget.selectedShop['id'])
          .eq('status', 'accepted')
          .order('booking_date');

      final raw = List<Map<String, dynamic>>.from(res);

      // Strict isolation to prevent cross-shop request leakage when owner has multiple shops
      raw.removeWhere((b) =>
          (b['salon_id'] as num?)?.toInt() !=
          (widget.selectedShop['id'] as num?)?.toInt());

      List<Map<String, dynamic>> merged = [];
      if (raw.isNotEmpty) {
        final userIds = raw.map((b) => b['user_id']).toSet().toList();
        final profiles = List<Map<String, dynamic>>.from(
          await Supabase.instance.client
              .from('profiles')
              .select()
              .filter('id', 'in', userIds),
        );

        merged = raw.map((b) {
          final p = profiles.firstWhere((p) => p['id'] == b['user_id'],
              orElse: () => {});
          return {...b, 'customer': p};
        }).toList();
      }

      if (mounted) {
        setState(() {
          _acceptedBookings = merged;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Schedule load error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markCompleted(Map<String, dynamic> booking) async {
    final bookingId = booking['id'];
    final salonId = widget.selectedShop['id'];

<<<<<<< HEAD
    double bookingRevenue =
        ((booking['amount_payable_to_salon'] ?? booking['price']) as num?)
                ?.toDouble() ??
            0.0;
=======
    double bookingRevenue = (booking['price'] as num?)?.toDouble() ?? 0.0;
>>>>>>> ae3954f (Save local Trimso changes)
    final addons = booking['addons'] as List<dynamic>? ?? [];
    for (var addon in addons) {
      if (addon['status'] == 'accepted') {
        bookingRevenue += (addon['price'] as num?)?.toDouble() ?? 0.0;
      }
    }

    try {
      await Supabase.instance.client.from('bookings').update({
        'status': 'completed',
        'reschedule_requested': false,
        'reschedule_date': null,
        'reschedule_reason': null,
      }).eq('id', bookingId);

      final shopData = await Supabase.instance.client
          .from('barber_shops')
          .select('total_bookings, total_earnings')
          .eq('id', salonId)
          .single();

      int currentBookings = (shopData['total_bookings'] as num?)?.toInt() ?? 0;
      double currentEarnings =
          (shopData['total_earnings'] as num?)?.toDouble() ?? 0.0;

      await Supabase.instance.client.from('barber_shops').update({
        'total_bookings': currentBookings + 1,
        'total_earnings': currentEarnings + bookingRevenue,
      }).eq('id', salonId);

      _fetchAcceptedBookings();
    } catch (e) {
      debugPrint("Error marking completed and updating revenue: $e");
    }
  }

  Future<void> _cancelBooking(Map<String, dynamic> booking) async {
    final bookingId = booking['id'];
    final salonId = booking['salon_id'] ?? widget.selectedShop['id'];

    String? customerId = booking['user_id']?.toString();
    if (customerId == null || customerId.isEmpty) {
      try {
        final res = await Supabase.instance.client
            .from('bookings')
            .select('user_id')
            .eq('id', bookingId)
            .maybeSingle();
        customerId = res?['user_id']?.toString();
      } catch (e) {
        debugPrint("Error looking up customerId: $e");
      }
    }

    await Supabase.instance.client.from('bookings').update({
      'status': 'rejected',
      'reschedule_requested': false,
      'reschedule_date': null,
      'reschedule_reason': null,
    }).eq('id', bookingId);

    if (customerId != null) {
      try {
        await Supabase.instance.client.from('inbox_messages').insert({
          'user_id': customerId,
          'salon_id': salonId,
          'booking_id': bookingId,
          'title': 'Appointment Cancelled',
          'message':
              'Your appointment at ${widget.selectedShop['name']} has been cancelled.',
          'type': 'booking_cancelled',
          'is_read': false,
        });
      } catch (e) {
        debugPrint("Inbox message error: $e");
      }

      try {
        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': customerId,
          'title': 'Appointment Cancelled',
          'body':
              'Your appointment at ${widget.selectedShop['name']} has been cancelled.',
          'type': 'booking_cancelled',
          'booking_id': bookingId,
        });
      } catch (e) {
        debugPrint("Push notification error: $e");
      }
    }

    _fetchAcceptedBookings();
  }

  Future<void> _acceptRescheduleInSchedule(Map<String, dynamic> b) async {
    try {
      await Supabase.instance.client.rpc(
        'accept_reschedule',
        params: {'p_booking_id': b['id']},
      );
      final customerId = b['user_id'];
      final rawNewDate = b['reschedule_date'];
      final String newTimeText = rawNewDate != null
          ? DateFormat('MMM dd, hh:mm a')
              .format(DateTime.parse(rawNewDate).toLocal())
          : 'new time';

      await Supabase.instance.client.from('inbox_messages').insert({
        'user_id': customerId,
        'salon_id': widget.selectedShop['id'],
        'booking_id': b['id'],
        'title': 'Reschedule Accepted',
        'message':
            'Your reschedule request for ${widget.selectedShop['name']} was approved. New time: $newTimeText',
        'type': 'reschedule_accepted',
        'is_read': false,
      });

      try {
        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': customerId,
          'title': 'Reschedule Accepted',
          'body':
              'Your reschedule request for ${widget.selectedShop['name']} was approved. New time: $newTimeText',
          'type': 'reschedule_accepted',
          'booking_id': b['id'],
        });
      } catch (e) {
        debugPrint("Push notification error: $e");
      }

      _fetchAcceptedBookings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Reschedule accepted"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        String errorMsg = e.message;
        if (e.message.contains('SLOT_CONFLICT') || e.code == 'SLOT_CONFLICT') {
          errorMsg =
              "Cannot accept: Barber is already booked for this requested time slot.";
        } else if (e.message.contains('NO_PENDING_RESCHEDULE') ||
            e.code == 'NO_PENDING_RESCHEDULE') {
          errorMsg = "This reschedule request is no longer pending.";
        } else if (e.message.contains('INVALID_TIME') ||
            e.code == 'INVALID_TIME') {
          errorMsg = "Requested reschedule time is already in the past.";
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text("Error accepting reschedule: $e"),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _rejectRescheduleInSchedule(Map<String, dynamic> b) async {
    try {
      await Supabase.instance.client.rpc(
        'reject_reschedule',
        params: {'p_booking_id': b['id']},
      );
      final customerId = b['user_id'];

      await Supabase.instance.client.from('inbox_messages').insert({
        'user_id': customerId,
        'salon_id': widget.selectedShop['id'],
        'booking_id': b['id'],
        'title': 'Reschedule Declined',
        'message':
            'Your reschedule request for ${widget.selectedShop['name']} was declined.',
        'type': 'reschedule_rejected',
        'is_read': false,
      });

      try {
        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': customerId,
          'title': 'Reschedule Declined',
          'body':
              'Your reschedule request for ${widget.selectedShop['name']} was declined.',
          'type': 'reschedule_rejected',
          'booking_id': b['id'],
        });
      } catch (e) {
        debugPrint("Push notification error: $e");
      }

      _fetchAcceptedBookings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Reschedule declined"),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error declining reschedule: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Upcoming Appointments",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            Text(
              widget.selectedShop['name'] ?? '',
              style: GoogleFonts.poppins(fontSize: 13, color: textGray),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: accentOrange),
            onPressed: _fetchAcceptedBookings,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: SpinKitPulsingGrid(color: accentOrange, size: 50.0))
          : _acceptedBookings.isEmpty
              ? _buildEmptyState(
                  "No upcoming appointments", Icons.event_available_rounded)
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _acceptedBookings.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final b = _acceptedBookings[index];
                    final customer = b['customer'] ?? {};
                    final dt = DateTime.parse(b['booking_date']).toLocal();
                    final paymentStatus = b['payment_status'] ?? 'pending';

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  customer['full_name'] ?? 'Client',
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16,
                                    color: textDark,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                DateFormat('d MMM • h:mm a').format(dt),
                                style: GoogleFonts.poppins(
                                  color: accentOrange,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            b['service_name'] ?? 'Service',
                            style: GoogleFonts.poppins(
                                color: textGray, fontSize: 14),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                paymentStatus == 'paid'
                                    ? Icons.check_circle_rounded
                                    : Icons.pending_actions_rounded,
                                size: 16,
                                color: paymentStatus == 'paid'
                                    ? Colors.green
                                    : Colors.orange,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                paymentStatus == 'paid'
                                    ? "Paid Online"
                                    : "Pay at Salon",
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: paymentStatus == 'paid'
                                      ? Colors.green
                                      : Colors.orange,
                                ),
                              ),
                            ],
                          ),
                          if (b['reschedule_requested'] == true) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: primaryTeal.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: primaryTeal.withValues(alpha: 0.3)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.update_rounded,
                                          size: 18, color: primaryTeal),
                                      const SizedBox(width: 8),
                                      Text(
                                        "Reschedule Requested",
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: primaryTeal,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (b['reschedule_date'] != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      "New requested time: ${DateFormat('d MMM • h:mm a').format(DateTime.parse(b['reschedule_date']).toLocal())}",
                                      style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: textDark,
                                      ),
                                    ),
                                  ],
                                  if (b['reschedule_reason'] != null &&
                                      (b['reschedule_reason'] as String)
                                          .trim()
                                          .isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      "Reason: \"${b['reschedule_reason']}\"",
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                        color: textGray,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () =>
                                              _rejectRescheduleInSchedule(b),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                Colors.red.shade700,
                                            side: BorderSide(
                                                color: Colors.red.shade300),
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 8),
                                          ),
                                          child: const Text("Decline"),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed: () =>
                                              _acceptRescheduleInSchedule(b),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: primaryTeal,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 8),
                                          ),
                                          child: const Text("Accept",
                                              style: TextStyle(
                                                  color: Colors.white)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: () => _cancelBooking(b),
                                style: TextButton.styleFrom(
                                    foregroundColor: Colors.red.shade700),
                                child: const Text("Cancel"),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () => _markCompleted(b),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: accentOrange,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                ),
                                child: const Text("Mark Complete"),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: textGray.withValues(alpha: 0.4)),
          const SizedBox(height: 16),
          Text(message,
              style: GoogleFonts.poppins(fontSize: 16, color: textGray)),
        ],
      ),
    );
  }
}

class _MyShopTab extends StatefulWidget {
  final Map<String, dynamic> selectedShop;
  final VoidCallback? onRefresh;
  const _MyShopTab({required this.selectedShop, this.onRefresh});

  @override
  State<_MyShopTab> createState() => _MyShopTabState();
}

class _MyShopTabState extends State<_MyShopTab> {
  bool _isLoading = true;
  int _totalBookings = 0;
  double _totalRevenue = 0.0;
  double? _liveRating;

  @override
  void initState() {
    super.initState();
    _liveRating = (widget.selectedShop['rating'] as num?)?.toDouble();
    _fetchShopStats();
  }

  @override
  void didUpdateWidget(covariant _MyShopTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedShop['id'] != widget.selectedShop['id']) {
      _liveRating = (widget.selectedShop['rating'] as num?)?.toDouble();
      _fetchShopStats();
    }
  }

  Future<void> _fetchShopStats() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final shopId = widget.selectedShop['id'];

      final shopData = await Supabase.instance.client
          .from('barber_shops')
          .select('rating')
          .eq('id', shopId)
          .maybeSingle();

      double? updatedRating = _liveRating;
      if (shopData != null && shopData['rating'] != null) {
        updatedRating = double.tryParse(shopData['rating'].toString());
      }

      final res = await Supabase.instance.client
          .from('bookings')
<<<<<<< HEAD
          .select('price, amount_payable_to_salon, status, addons')
=======
          .select('price, status, addons')
>>>>>>> ae3954f (Save local Trimso changes)
          .eq('salon_id', shopId)
          .neq('status', 'rejected');

      final list = List<dynamic>.from(res);
      int count = list.length;
      double revenue = 0.0;

      for (var b in list) {
        if (b['status'] == 'completed') {
<<<<<<< HEAD
          revenue += ((b['amount_payable_to_salon'] ?? b['price']) as num?)
                  ?.toDouble() ??
              0;
=======
          revenue += (b['price'] as num?)?.toDouble() ?? 0;
>>>>>>> ae3954f (Save local Trimso changes)
          final addons = b['addons'] as List<dynamic>? ?? [];
          for (var addon in addons) {
            if (addon['status'] == 'accepted') {
              revenue += (addon['price'] as num?)?.toDouble() ?? 0;
            }
          }
        }
      }

      if (mounted) {
        setState(() {
          _totalBookings = count;
          _totalRevenue = revenue;
          _liveRating = updatedRating;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Stats error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openServiceManager(BuildContext context, int shopId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ManageServicesSheet(shopId: shopId),
    );
  }

  void _openStaffManager(BuildContext context, int shopId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ManageStaffSheet(shopId: shopId),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
          child: SpinKitPulsingGrid(color: accentOrange, size: 50.0));
    }

    final shop = widget.selectedShop;
    final imageUrl = (shop['image_urls'] as List<dynamic>?)?.isNotEmpty == true
        ? shop['image_urls'][0] as String
        : '';

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        title: Text(
          "My Salon",
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: accentOrange),
            onPressed: _fetchShopStats,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 6)),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: borderLight,
                      image: imageUrl.isNotEmpty
                          ? DecorationImage(
                              image: NetworkImage(imageUrl), fit: BoxFit.cover)
                          : null,
                    ),
                    child: imageUrl.isEmpty
                        ? Icon(Icons.storefront_rounded,
                            size: 40, color: textGray.withValues(alpha: 0.6))
                        : null,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shop['name'] ?? 'Your Salon',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          shop['address'] ?? 'Location not set',
                          style: GoogleFonts.poppins(
                              fontSize: 14, color: textGray),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.star_rounded,
                                size: 16, color: Colors.amber),
                            const SizedBox(width: 4),
                            Text(
                              _liveRating != null
                                  ? _liveRating!.toStringAsFixed(1)
                                  : '—',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    title: "Total Bookings",
                    value: "$_totalBookings",
                    icon: Icons.calendar_today_rounded,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _StatCard(
                    title: "Revenue",
                    value: "₹${_totalRevenue.toStringAsFixed(0)}",
                    icon: Icons.currency_rupee_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),
            Text(
              "Manage Salon",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.4,
              children: [
                _MenuCard(
                  icon: Icons.content_cut_rounded,
                  title: "Services",
                  color: Colors.blue,
                  onTap: () =>
                      _openServiceManager(context, widget.selectedShop['id']),
                ),
                _MenuCard(
                  icon: Icons.people_alt_rounded,
                  title: "Staff",
                  color: Colors.indigo,
                  onTap: () =>
                      _openStaffManager(context, widget.selectedShop['id']),
                ),
                _MenuCard(
                  icon: Icons.schedule_rounded,
                  title: "Hours",
                  color: accentOrange,
                  onTap: () async {
                    final current =
                        widget.selectedShop['opening_hours'] as String?;
                    final updated = await Navigator.push<String?>(
                      context,
                      MaterialPageRoute(
                        builder: (context) => OpeningHoursEditorPage(
                          shopId: widget.selectedShop['id'].toString(),
                          currentHours: current,
                        ),
                      ),
                    );

                    if (updated != null && mounted) {
                      _fetchShopStats();
                    }
                  },
                ),
                _MenuCard(
                  icon: Icons.edit_rounded,
                  title: "Edit Shop",
                  color: Colors.teal,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BarberShopDetailsPage(
                            shopId: widget.selectedShop['id']),
                      ),
                    ).then((_) => _fetchShopStats());
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              "Moderation Settings",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const OwnerModerationTrackerPage(),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.orange.shade50, Colors.orange.shade100.withValues(alpha: 0.5)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.orange.shade200, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.orange.shade200.withValues(alpha: 0.15),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        color: Colors.orange,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.flag_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Flagged Reviews Tracker",
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Track reviews you flagged and their moderation status.",
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: textGray,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: textGray,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "Marketing & Promotions",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => PromotionPage(
                      salonId: int.parse(shop['id'].toString()),
                      salonName: shop['name']?.toString() ?? 'My Salon',
                    ),
                  ),
                ).then((_) {
                  if (mounted) {
                    _fetchShopStats();
                    widget.onRefresh?.call();
                  }
                });
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.teal.shade50, Colors.teal.shade100.withValues(alpha: 0.5)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.teal.shade200, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.teal.shade200.withValues(alpha: 0.15),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        color: Color(0xFF147D73),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.rocket_launch_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Promote Your Salon",
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            shop['promotion_tier'] != null && shop['promotion_tier'] != 'none'
                                ? "Active plan: ${shop['promotion_tier'].toString().toUpperCase()}"
                                : "Subscribe to promotion tiers and boost your search ranking.",
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: textGray,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: textGray,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [cardBg, bgLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderLight, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 15,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: textGray, size: 22),
          const SizedBox(height: 16),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: textDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: GoogleFonts.poppins(fontSize: 13, color: textGray),
          ),
        ],
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  const _MenuCard({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderLight, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                color: textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManageServicesSheet extends StatefulWidget {
  final int shopId;
  const _ManageServicesSheet({required this.shopId});

  @override
  State<_ManageServicesSheet> createState() => _ManageServicesSheetState();
}

class _ManageServicesSheetState extends State<_ManageServicesSheet> {
  List<Map<String, dynamic>> _services = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    final res = await Supabase.instance.client
        .from('services')
        .select()
        .eq('salon_id', widget.shopId);
    if (mounted) {
      setState(() {
        _services = List<Map<String, dynamic>>.from(res);
        _isLoading = false;
      });
    }
  }

  Future<void> _addService(String name, double price) async {
    await Supabase.instance.client.from('services').insert({
      'salon_id': widget.shopId,
      'name': name.trim(),
      'price': price,
    });
    _fetch();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Manage Services",
                style: GoogleFonts.poppins(
                    fontSize: 22, fontWeight: FontWeight.w700, color: textDark),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_rounded,
                    color: accentOrange, size: 32),
                onPressed: _showAddServiceDialog,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: borderLight),
          const SizedBox(height: 12),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: SpinKitPulsingGrid(color: accentOrange, size: 40.0))
                : _services.isEmpty
                    ? Center(
                        child: Text(
                          "No services added yet",
                          style: GoogleFonts.poppins(
                              color: textGray, fontSize: 16),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _services.length,
                        itemBuilder: (context, i) {
                          final s = _services[i];
                          return ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 8),
                            leading: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: accentOrange.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.content_cut_rounded,
                                  color: accentOrange, size: 22),
                            ),
                            title: Text(
                              s['name'] ?? '—',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600),
                            ),
                            trailing: Text(
                              "₹${(s['price'] as num?)?.toStringAsFixed(0) ?? '—'}",
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w700,
                                color: accentOrange,
                                fontSize: 16,
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  void _showAddServiceDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text("Add Service",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: "Service Name",
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: "Price (₹)",
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel", style: TextStyle(color: textGray))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentOrange,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              final name = nameCtrl.text.trim();
              final priceStr = priceCtrl.text.trim();
              if (name.isEmpty || priceStr.isEmpty) return;
              final price = double.tryParse(priceStr) ?? 0;
              if (price <= 0) return;
              _addService(name, price);
              Navigator.pop(ctx);
            },
            child: const Text("Add", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _ManageStaffSheet extends StatefulWidget {
  final int shopId;
  const _ManageStaffSheet({required this.shopId});

  @override
  State<_ManageStaffSheet> createState() => _ManageStaffSheetState();
}

class _ManageStaffSheetState extends State<_ManageStaffSheet> {
  List<Map<String, dynamic>> _staff = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    final res = await Supabase.instance.client
        .from('staff')
        .select()
        .eq('salon_id', widget.shopId);
    if (mounted) {
      setState(() {
        _staff = List<Map<String, dynamic>>.from(res);
        _isLoading = false;
      });
    }
  }

  Future<void> _addStaff(String name, String? specialty) async {
    await Supabase.instance.client.from('staff').insert({
      'salon_id': widget.shopId,
      'name': name.trim(),
      'specialty':
          specialty?.trim().isNotEmpty == true ? specialty!.trim() : null,
    });
    _fetch();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Manage Team",
                style: GoogleFonts.poppins(
                    fontSize: 22, fontWeight: FontWeight.w700, color: textDark),
              ),
              IconButton(
                icon: const Icon(Icons.person_add_rounded,
                    color: accentOrange, size: 32),
                onPressed: _showAddStaffDialog,
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: borderLight),
          const SizedBox(height: 12),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: SpinKitPulsingGrid(color: accentOrange, size: 40.0))
                : _staff.isEmpty
                    ? Center(
                        child: Text(
                          "No staff members added",
                          style: GoogleFonts.poppins(
                              color: textGray, fontSize: 16),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _staff.length,
                        itemBuilder: (context, i) {
                          final member = _staff[i];
                          return ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 8),
                            leading: CircleAvatar(
                              radius: 26,
                              backgroundColor:
                                  accentOrange.withValues(alpha: 0.15),
                              child: Text(
                                (member['name'] as String?)
                                        ?.substring(0, 1)
                                        .toUpperCase() ??
                                    '?',
                                style: GoogleFonts.poppins(
                                  color: accentOrange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            title: Text(
                              member['name'] ?? '—',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600),
                            ),
                            subtitle: member['specialty'] != null
                                ? Text(
                                    member['specialty'],
                                    style: GoogleFonts.poppins(
                                        color: textGray, fontSize: 13),
                                  )
                                : null,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  void _showAddStaffDialog() {
    final nameCtrl = TextEditingController();
    final specialtyCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text("Add Team Member",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: "Full Name",
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: specialtyCtrl,
              decoration: InputDecoration(
                labelText: "Specialty (optional)",
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel", style: TextStyle(color: textGray))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentOrange,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              _addStaff(name, specialtyCtrl.text);
              Navigator.pop(ctx);
            },
            child: const Text("Add", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  final Map<String, dynamic> booking;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _BookingCard({
    required this.booking,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final customer = booking['customer'] ?? {};
    final name = customer['full_name'] ?? 'Guest';
    final phone = customer['phone'] ?? '—';
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';

    final service = booking['service_name'] ?? 'Service';
<<<<<<< HEAD
    final price = ((booking['amount_payable_to_salon'] ?? booking['price']) as num?)
            ?.toDouble() ??
        0.0;
    final platformCharge =
        (booking['platform_booking_charge'] as num?)?.toDouble();
=======
    final price = (booking['price'] as num?)?.toDouble() ?? 0.0;
>>>>>>> ae3954f (Save local Trimso changes)
    final dt = DateTime.parse(booking['booking_date']).toLocal();
    final dateStr = DateFormat('d MMM • h:mm a').format(dt);
    final paymentStatus = booking['payment_status'] ?? 'pending';

    final bool isReschedule = booking['reschedule_requested'] == true;
    final String? rawRescheduleDate = booking['reschedule_date'];
    final String? rescheduleReason = booking['reschedule_reason'];
    final String newDateStr = rawRescheduleDate != null
        ? DateFormat('d MMM • h:mm a')
            .format(DateTime.parse(rawRescheduleDate).toLocal())
        : '—';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: isReschedule
                ? primaryTeal.withValues(alpha: 0.5)
                : borderLight,
            width: isReschedule ? 1.8 : 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          if (isReschedule)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                color: primaryTeal,
                borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.update_rounded,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    "RESCHEDULE REQUESTED",
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            decoration: BoxDecoration(
              color: isReschedule
                  ? primaryTeal.withValues(alpha: 0.06)
                  : accentOrange.withValues(alpha: 0.07),
              borderRadius: isReschedule
                  ? null
                  : const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service,
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: textDark,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      if (isReschedule) ...[
                        Row(
                          children: [
                            const Icon(Icons.history_rounded,
                                size: 15, color: textGray),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                "Current: $dateStr",
                                style: GoogleFonts.poppins(
                                  color: textGray,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 12,
                                  decoration: TextDecoration.lineThrough,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.event_available_rounded,
                                size: 16, color: primaryTeal),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                "Requested: $newDateStr",
                                style: GoogleFonts.poppins(
                                  color: primaryTeal,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        Row(
                          children: [
                            const Icon(Icons.access_time_rounded,
                                size: 16, color: accentOrange),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                dateStr,
                                style: GoogleFonts.poppins(
                                  color: accentOrange,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
<<<<<<< HEAD
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      "₹${price.toStringAsFixed(0)}",
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: isReschedule ? primaryTeal : accentOrange,
                      ),
                    ),
                    Text(
                      "Salon Payable",
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: textGray,
                      ),
                    ),
                    if (platformCharge != null)
                      Text(
                        "Platform: ₹${platformCharge.toStringAsFixed(0)}",
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          color: textGray,
                        ),
                      ),
                  ],
=======
                Text(
                  "₹${price.toStringAsFixed(0)}",
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: isReschedule ? primaryTeal : accentOrange,
                  ),
>>>>>>> ae3954f (Save local Trimso changes)
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: textDark,
                      child: Text(
                        initials,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              color: textDark,
                            ),
                          ),
                          Text(
                            phone,
                            style: GoogleFonts.poppins(
                                fontSize: 13, color: textGray),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (isReschedule &&
                    rescheduleReason != null &&
                    rescheduleReason.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: bgLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderLight),
                    ),
                    child: Text(
                      "Reason: \"$rescheduleReason\"",
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: textDark,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      paymentStatus == 'paid'
                          ? Icons.check_circle_rounded
                          : Icons.pending_actions_rounded,
                      size: 16,
                      color: paymentStatus == 'paid'
                          ? Colors.green
                          : Colors.orange,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      paymentStatus == 'paid' ? "Paid Online" : "Pay at Salon",
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: paymentStatus == 'paid'
                            ? Colors.green
                            : Colors.orange,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onReject,
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: Colors.red.shade300),
                          foregroundColor: Colors.red.shade700,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                            isReschedule ? "Reject Reschedule" : "Reject",
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: onAccept,
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              isReschedule ? primaryTeal : accentOrange,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                            isReschedule ? "Accept Reschedule" : "Accept",
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
