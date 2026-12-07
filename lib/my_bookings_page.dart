import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';

const Color primaryTeal = Color(0xFF147D73);
const Color accentOrange = Color(0xFFF59E0B);
const Color bgLight = Color(0xFFF8FAFC);
const Color textDark = Color(0xFF1E293B);
const Color textGray = Color(0xFF64748B);

class MyBookingsPage extends StatefulWidget {
  const MyBookingsPage({super.key});

  @override
  State<MyBookingsPage> createState() => _MyBookingsPageState();
}

class _MyBookingsPageState extends State<MyBookingsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          "My Bookings",
          style: GoogleFonts.poppins(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: primaryTeal,
          labelColor: primaryTeal,
          unselectedLabelColor: textGray,
          labelStyle: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
          indicatorWeight: 3,
          indicatorSize: TabBarIndicatorSize.tab,
          tabs: const [
            Tab(text: "Upcoming"),
            Tab(text: "History"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          BookingList(statusFilter: "upcoming"),
          BookingList(statusFilter: "history"),
        ],
      ),
    );
  }
}

class BookingList extends StatefulWidget {
  final String statusFilter;

  const BookingList({super.key, required this.statusFilter});

  @override
  State<BookingList> createState() => _BookingListState();
}

class _BookingListState extends State<BookingList> {
  late Future<List<Map<String, dynamic>>> _bookingsFuture;
  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeDebounce;

  @override
  void initState() {
    super.initState();
    _bookingsFuture = _fetchBookings();
    _setupRealtime();
  }

  @override
  void dispose() {
    _realtimeDebounce?.cancel();
    final channel = _realtimeChannel;
    _realtimeChannel = null;
    // removeChannel also unregisters the topic on the client; unsubscribe()
    // alone leaves it behind and the topic is reused on every tab rebuild.
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  void _setupRealtime() {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    _realtimeChannel = Supabase.instance.client
        .channel('public:bookings_user_${widget.statusFilter}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            _realtimeDebounce?.cancel();
            _realtimeDebounce = Timer(const Duration(milliseconds: 300), () {
              _refreshList();
            });
          },
        )
        .subscribe();
  }

  void _refreshList() {
    if (mounted) {
      setState(() {
        _bookingsFuture = _fetchBookings();
      });
    }
  }

  Future<List<Map<String, dynamic>>> _fetchBookings() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;

    if (userId == null) return [];

    try {
      List<String> statuses;
      if (widget.statusFilter == "upcoming") {
        statuses = ['pending', 'accepted'];
      } else {
        statuses = ['completed', 'rejected', 'cancelled'];
      }

      final response = await Supabase.instance.client
          .from('bookings')
          .select('*, barber_shops(name, image_urls, owner_id, address)')
          .eq('user_id', userId)
          .filter('status', 'in', statuses)
          .order('booking_date', ascending: widget.statusFilter == 'upcoming');

      return (response as List).cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('Error fetching bookings: $e');
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _bookingsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: primaryTeal));
        }

        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Error loading bookings',
              style: GoogleFonts.poppins(color: Colors.redAccent, fontSize: 16),
            ),
          );
        }

        final bookings = snapshot.data ?? [];

        if (bookings.isEmpty) {
          return _buildEmptyState();
        }

        return RefreshIndicator(
          color: primaryTeal,
          onRefresh: () async => _refreshList(),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: bookings.length,
            itemBuilder: (context, index) {
              final booking = bookings[index];
              return BookingCard(
                booking: booking,
                onUpdate: _refreshList,
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            widget.statusFilter == "upcoming"
                ? Icons.event_busy_outlined
                : Icons.history,
            size: 90,
            color: textGray.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 20),
          Text(
            widget.statusFilter == "upcoming"
                ? "No upcoming bookings"
                : "No past bookings yet",
            style: GoogleFonts.poppins(
              fontSize: 20,
              color: textGray,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.statusFilter == "upcoming"
                ? "Your upcoming appointments will appear here"
                : "Completed or cancelled bookings will show here",
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: textGray.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class BookingCard extends StatelessWidget {
  final Map<String, dynamic> booking;
  final VoidCallback onUpdate;

  const BookingCard({
    super.key,
    required this.booking,
    required this.onUpdate,
  });

  Future<void> _generateAndDownloadInvoice(BuildContext context) async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Downloading Invoice..."),
            backgroundColor: primaryTeal,
            duration: Duration(seconds: 1)),
      );

      final doc = pw.Document();

      final shopData = booking['barber_shops'] as Map<String, dynamic>? ?? {};
      final shopName = shopData['name'] ?? 'Barber Shop';
      final shopAddress = shopData['address'] ?? 'Local Barber';
      final serviceName = booking['service_name'] ?? 'Service';
      final basePrice =
          ((booking['amount_payable_to_salon'] ?? booking['price']) as num?)
                  ?.toDouble() ??
              0.0;
      final platformCharge =
          (booking['platform_booking_charge'] as num?)?.toDouble() ?? 0.0;
      final bookingId = booking['id']?.toString() ?? '000';

      final DateTime dateTime =
          DateTime.parse(booking["booking_date"]).toLocal();
      final String formattedDate =
          DateFormat('MMMM d, yyyy - h:mm a').format(dateTime);

      final List<dynamic> rawAddons =
          booking['addons'] != null ? List.from(booking['addons']) : [];
      final acceptedAddons =
          rawAddons.where((a) => a['status'] == 'accepted').toList();

      double addonsTotal = 0;
      for (var a in acceptedAddons) {
        addonsTotal += (a['price'] as num?)?.toDouble() ?? 0.0;
      }

      final double grandTotal = basePrice + addonsTotal + platformCharge;
      final double taxableValue = grandTotal / 1.18;
      final double gstAmount = grandTotal - taxableValue;

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(40),
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(shopName,
                            style: pw.TextStyle(
                                fontSize: 24, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 4),
                        pw.Text(shopAddress,
                            style: const pw.TextStyle(
                                fontSize: 12, color: PdfColors.grey700)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text("TAX INVOICE",
                            style: pw.TextStyle(
                                fontSize: 20,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.teal)),
                        pw.SizedBox(height: 4),
                        pw.Text("Invoice #: INV-$bookingId"),
                        pw.Text(
                            "Date: ${DateFormat('dd MMM yyyy').format(DateTime.now())}"),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 40),
                pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.grey100,
                      borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
                    ),
                    child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                    ((booking['reschedule_count'] as num?)?.toInt() ?? 0) > 0
                                        ? "Appointment Date & Time (Rescheduled):"
                                        : "Appointment Date & Time:",
                                    style: pw.TextStyle(
                                        fontWeight: pw.FontWeight.bold)),
                                pw.SizedBox(height: 4),
                                pw.Text(formattedDate),
                              ]),
                          pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.end,
                              children: [
                                pw.Text("Payment Status:",
                                    style: pw.TextStyle(
                                        fontWeight: pw.FontWeight.bold)),
                                pw.SizedBox(height: 4),
                                pw.Text(
                                    (booking['payment_status'] ?? 'Pending')
                                        .toString()
                                        .toUpperCase(),
                                    style: pw.TextStyle(
                                        color:
                                            booking['payment_status'] == 'paid'
                                                ? PdfColors.green
                                                : PdfColors.orange)),
                              ]),
                        ])),
                pw.SizedBox(height: 30),
                pw.TableHelper.fromTextArray(
                  context: context,
                  border: null,
                  headerStyle: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                  headerDecoration:
                      const pw.BoxDecoration(color: PdfColors.teal),
                  cellHeight: 30,
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerRight,
                  },
                  data: [
                    ['Description', 'Amount (INR)'],
                    ['$serviceName (Salon Payable)', basePrice.toStringAsFixed(2)],
                    if (platformCharge > 0)
                      ['Platform Booking Charge', platformCharge.toStringAsFixed(2)],
                    ...acceptedAddons.map((addon) => [
                          'Add-on: ${addon['name']}',
                          (addon['price'] as num).toDouble().toStringAsFixed(2)
                        ]),
                  ],
                ),
                pw.Divider(color: PdfColors.grey400),
                pw.SizedBox(height: 10),
                pw.Container(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.end,
                        children: [
                          pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text("Taxable Value:"),
                                pw.Text("GST (18%):"),
                                pw.SizedBox(height: 8),
                                pw.Text("GRAND TOTAL:",
                                    style: pw.TextStyle(
                                        fontWeight: pw.FontWeight.bold,
                                        fontSize: 16)),
                              ]),
                          pw.SizedBox(width: 30),
                          pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.end,
                              children: [
                                pw.Text(taxableValue.toStringAsFixed(2)),
                                pw.Text(gstAmount.toStringAsFixed(2)),
                                pw.SizedBox(height: 8),
                                pw.Text(grandTotal.toStringAsFixed(2),
                                    style: pw.TextStyle(
                                        fontWeight: pw.FontWeight.bold,
                                        fontSize: 16)),
                              ]),
                        ])),
                pw.Spacer(),
                pw.Center(
                    child: pw.Text(
                  "Thank you for choosing $shopName!",
                  style: const pw.TextStyle(color: PdfColors.grey600),
                ))
              ],
            );
          },
        ),
      );

      final bytes = await doc.save();
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/Invoice_INV-$bookingId.pdf');

      await file.writeAsBytes(bytes);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Invoice saved successfully!"),
              backgroundColor: Colors.green),
        );
      }

      final result = await OpenFile.open(file.path);

      if (result.type != ResultType.done && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  "File saved, but no PDF viewer found on your phone to open it."),
              backgroundColor: accentOrange),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text("Failed to download: $e"),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showAddServiceSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: _AddServiceBottomSheet(
            salonId: booking['salon_id'],
            bookingId: booking['id'],
            onSuccess: onUpdate,
          ),
        ),
      ),
    );
  }

  Future<void> _cancelBooking(BuildContext context) async {
    try {
      await Supabase.instance.client.from('bookings').update({
        'status': 'rejected',
        'reschedule_requested': false,
        'reschedule_date': null,
        'reschedule_reason': null,
      }).eq('id', booking['id']);

      final shopData = booking['barber_shops'] as Map<String, dynamic>? ?? {};
      final ownerId = shopData['owner_id'];

      if (ownerId != null) {
        await Supabase.instance.client.from('inbox_messages').insert({
          'user_id': ownerId,
          'salon_id': booking['salon_id'],
          'booking_id': booking['id'],
          'title': 'Booking Cancelled',
          'message': 'A customer has cancelled their booking.',
          'type': 'booking_cancelled',
          'is_read': false,
        });

        try {
          final customerName = Supabase.instance.client.auth.currentUser
                  ?.userMetadata?['full_name'] ??
              'A customer';
          await Supabase.instance.client.functions
              .invoke('send-push-notification', body: {
            'user_id': ownerId,
            'title': 'Booking Cancelled',
            'body': '$customerName cancelled their booking.',
            'type': 'booking_cancelled',
            'booking_id': booking['id'],
          });
        } catch (e) {
          debugPrint("Push notification error: $e");
        }
      }

      onUpdate();
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text("Booking cancelled")));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    }
  }

  void _showCancelDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Cancel Booking?"),
        content: const Text("Are you sure you want to cancel this booking?"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text("No")),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _cancelBooking(context);
            },
            child:
                const Text("Yes, Cancel", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _rescheduleBooking(
      BuildContext context, DateTime newDate, String reason) async {
    try {
      await Supabase.instance.client.rpc('request_reschedule', params: {
        'p_booking_id': booking['id'],
        'p_new_date': newDate.toUtc().toIso8601String(),
        'p_reason': reason,
      });

      final shopData = booking['barber_shops'] as Map<String, dynamic>? ?? {};
      final ownerId = shopData['owner_id'];

      if (ownerId != null) {
        try {
          final String formattedNewDate = DateFormat('MMM dd, yyyy • hh:mm a')
              .format(newDate.toLocal());

          await Supabase.instance.client.from('inbox_messages').insert({
            'user_id': ownerId,
            'salon_id': booking['salon_id'],
            'booking_id': booking['id'],
            'title': 'Reschedule Request',
            'message':
                'A customer requested to reschedule to $formattedNewDate.${reason.trim().isNotEmpty ? " Reason: $reason" : ""}',
            'type': 'reschedule_request',
            'is_read': false,
          });

          await Supabase.instance.client.functions
              .invoke('send-push-notification', body: {
            'user_id': ownerId,
            'title': 'Reschedule Request',
            'body': 'A customer requested to reschedule to $formattedNewDate.',
            'type': 'reschedule_request',
            'booking_id': booking['id'],
          });
        } catch (inboxErr) {
          debugPrint("Error sending reschedule inbox/push message: $inboxErr");
        }
      }

      onUpdate();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Reschedule request sent")));
      }
    } on PostgrestException catch (e) {
      if (context.mounted) {
        String msg = e.message;
        if (e.message.contains('SLOT_CONFLICT') || e.code == 'SLOT_CONFLICT') {
          msg = "That time isn't available. Pick another.";
        } else if (e.message.contains('TOO_LATE') || e.code == 'TOO_LATE') {
          msg = "You can reschedule your appointment only when more than 5 hours remain before your appointment.";
        } else if (e.message.contains('RESCHEDULE_LIMIT') ||
            e.code == 'RESCHEDULE_LIMIT') {
          msg = "You can only reschedule once.";
        } else if (e.message.contains('ALREADY_PENDING') ||
            e.code == 'ALREADY_PENDING') {
          msg = "A request is already pending.";
        } else if (e.message.contains('INVALID_TIME') ||
            e.code == 'INVALID_TIME') {
          msg = "Pick a future time.";
        } else if (e.message.contains('BOOKING_INACTIVE') ||
            e.code == 'BOOKING_INACTIVE') {
          msg = "This booking can no longer be rescheduled.";
        } else if (e.message.contains('NOT_FOUND') || e.code == 'NOT_FOUND') {
          msg = "This booking no longer exists.";
        }

        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _showRescheduleDialog(BuildContext context) async {
    final int rescheduleCount =
        (booking['reschedule_count'] as num?)?.toInt() ?? 0;
    if (rescheduleCount >= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("You can only reschedule an appointment once."),
          backgroundColor: accentOrange,
        ),
      );
      return;
    }

    final bool isReschedulePending = booking['reschedule_requested'] == true;
    if (isReschedulePending) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("A reschedule request is already pending approval."),
          backgroundColor: accentOrange,
        ),
      );
      return;
    }

    final String? rawDate = booking['booking_date'];
    if (rawDate != null) {
      final DateTime bookingStartTime = DateTime.parse(rawDate).toLocal();
      final DateTime now = DateTime.now();
      final Duration timeUntilBooking = bookingStartTime.difference(now);

      final bool canReschedule = timeUntilBooking > const Duration(hours: 5);

      if (!canReschedule) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                "You can reschedule your appointment only when more than 5 hours remain before your appointment."),
            backgroundColor: accentOrange,
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }
    }

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => const _RescheduleModalSheet(),
    );

    if (result != null && context.mounted) {
      final DateTime newDateTime = result['dateTime'] as DateTime;
      final String reason = result['reason'] as String;
      _rescheduleBooking(context, newDateTime, reason);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = booking['status'] as String;
    final paymentStatus = booking['payment_status'] ?? 'pending';

    final isRejected = status == "rejected" || status == "cancelled";
    final isCompleted = status == "completed";
    final isAccepted = status == "accepted";

    final bool canDownloadInvoice = (paymentStatus == 'paid' || isCompleted);

    Color statusColor;
    Color statusBgColor;
    String statusText = status.toUpperCase();

    if (isRejected) {
      statusColor = Colors.red.shade700;
      statusBgColor = Colors.red.shade50;
    } else if (isCompleted) {
      statusColor = textGray;
      statusBgColor = textGray.withValues(alpha: 0.12);
    } else if (isAccepted) {
      statusColor = primaryTeal;
      statusBgColor = primaryTeal.withValues(alpha: 0.12);
      statusText = "ACCEPTED";
    } else {
      statusColor = accentOrange;
      statusBgColor = accentOrange.withValues(alpha: 0.12);
      statusText = "PENDING";
    }

    final DateTime dateTime = DateTime.parse(booking["booking_date"]).toLocal();
    final String formattedDate = DateFormat('EEE, MMM d').format(dateTime);
    final String formattedTime = DateFormat('h:mm a').format(dateTime);

    final String? endTimeStr = booking['end_time'];
    String endTimeFormatted = "";
    if (endTimeStr != null) {
      final endDateTime = DateTime.parse(endTimeStr).toLocal();
      endTimeFormatted = DateFormat('h:mm a').format(endDateTime);
    }

    final shopData = booking['barber_shops'] as Map<String, dynamic>? ?? {};
    final shopName = shopData['name'] ?? 'Unknown Shop';

    String shopImage = '';
    if (shopData['image_urls'] != null) {
      final List images = shopData['image_urls'] as List;
      if (images.isNotEmpty) {
        shopImage = images[0].toString();
      }
    }

    final List<dynamic> addons =
        booking['addons'] != null ? List.from(booking['addons']) : [];

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: shopImage.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: shopImage,
                        width: 72,
                        height: 72,
                        memCacheWidth: 220,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          width: 72,
                          height: 72,
                          color: Colors.grey[100],
                        ),
                        errorWidget: (_, __, ___) => Container(
                          width: 72,
                          height: 72,
                          color: Colors.grey[100],
                          child: const Icon(Icons.store, color: Colors.grey),
                        ),
                      )
                    : Container(
                        width: 72,
                        height: 72,
                        color: Colors.grey[100],
                        child: const Icon(Icons.store, color: Colors.grey),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shopName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      booking["service_name"] ?? "Service",
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: textGray,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today,
                                size: 16, color: primaryTeal),
                            const SizedBox(width: 6),
                            Text(
                              formattedDate,
                              style: GoogleFonts.poppins(
                                  color: textDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.access_time,
                                size: 16, color: primaryTeal),
                            const SizedBox(width: 6),
                            Text(
                              endTimeFormatted.isNotEmpty
                                  ? "$formattedTime - $endTimeFormatted"
                                  : formattedTime,
                              style: GoogleFonts.poppins(
                                  color: textDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                paymentStatus == 'paid'
                    ? Icons.check_circle_rounded
                    : Icons.pending_actions_rounded,
                size: 16,
                color: paymentStatus == 'paid' ? Colors.green : Colors.orange,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  paymentStatus == 'paid'
                      ? "Platform Charge Paid Online"
                      : "Pay at Salon",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color:
                        paymentStatus == 'paid' ? Colors.green : Colors.orange,
                  ),
                ),
              ),
              if (booking['amount_payable_to_salon'] != null ||
                  booking['price'] != null)
                Text(
                  "Salon: ₹${(((booking['amount_payable_to_salon'] ?? booking['price']) as num?)?.toDouble() ?? 0).toStringAsFixed(0)}",
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                ),
            ],
          ),
          if (booking['platform_booking_charge'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Platform Booking Charge${booking['platform_charge_city'] != null ? ' (${booking['platform_charge_city']})' : ''}",
                    style: GoogleFonts.poppins(fontSize: 12, color: textGray),
                  ),
                  Text(
                    "₹${(booking['platform_booking_charge'] as num).toDouble().toStringAsFixed(0)}",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: primaryTeal,
                    ),
                  ),
                ],
              ),
            ),
          if (addons.isNotEmpty) ...[
            const Divider(height: 24),
            Text(
              "Requested Add-ons:",
              style: GoogleFonts.poppins(
                  fontSize: 13, fontWeight: FontWeight.w600, color: textGray),
            ),
            const SizedBox(height: 8),
            ...addons.map((addon) {
              final status = addon['status'];
              Color color = accentOrange;
              IconData icon = Icons.access_time;
              TextDecoration decoration = TextDecoration.none;

              if (status == 'accepted') {
                color = primaryTeal;
                icon = Icons.check_circle;
              } else if (status == 'rejected') {
                color = Colors.red.shade700;
                icon = Icons.cancel;
                decoration = TextDecoration.lineThrough;
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "${addon['name']} (+₹${addon['price']})",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontSize: 14,
                            decoration: decoration,
                            color: textDark),
                      ),
                    ),
                    Text(
                      status.toString().toUpperCase(),
                      style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: color),
                    )
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                "₹${(booking["price"] as num).toStringAsFixed(0)}",
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canDownloadInvoice)
                      InkWell(
                        onTap: () => _generateAndDownloadInvoice(context),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: Colors.blue.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.receipt_long,
                                  size: 16, color: Colors.blue),
                              const SizedBox(width: 4),
                              Text(
                                "Invoice",
                                style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.blue),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (status == "pending" || status == "accepted")
                      InkWell(
                        onTap: () => _showAddServiceSheet(context),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: primaryTeal.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: primaryTeal.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.add,
                                  size: 16, color: primaryTeal),
                              const SizedBox(width: 4),
                              Text(
                                "Add Service",
                                style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: primaryTeal),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                          color: statusBgColor,
                          borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        statusText,
                        style: GoogleFonts.poppins(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (status == "pending" || status == "accepted") ...[
            const SizedBox(height: 16),
            Builder(
              builder: (context) {
                final int resCount =
                    (booking['reschedule_count'] as num?)?.toInt() ?? 0;
                final bool isResPending =
                    booking['reschedule_requested'] == true;
                final bool isResLimitReached = resCount >= 1;

                final String resButtonText = isResPending
                    ? "Reschedule Pending"
                    : isResLimitReached
                        ? "Rescheduled (Max 1)"
                        : "Reschedule";

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isResPending) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: primaryTeal.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: primaryTeal.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.update_rounded,
                                    size: 16, color: primaryTeal),
                                const SizedBox(width: 6),
                                Text(
                                  "Reschedule Request Pending",
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: primaryTeal,
                                  ),
                                ),
                              ],
                            ),
                            if (booking['reschedule_date'] != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                "Requested: ${DateFormat('EEE, MMM d • h:mm a').format(DateTime.parse(booking['reschedule_date']).toLocal())}",
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: textDark,
                                ),
                              ),
                            ],
                            if (booking['reschedule_reason'] != null &&
                                (booking['reschedule_reason'] as String)
                                    .trim()
                                    .isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                "Reason: \"${booking['reschedule_reason']}\"",
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontStyle: FontStyle.italic,
                                  color: textGray,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _showCancelDialog(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red.shade700,
                              side: BorderSide(color: Colors.red.shade200),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text("Cancel",
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600, fontSize: 14)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => _showRescheduleDialog(context),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isResPending
                                  ? accentOrange.withValues(alpha: 0.12)
                                  : isResLimitReached
                                      ? Colors.grey.shade100
                                      : primaryTeal.withValues(alpha: 0.12),
                              foregroundColor: isResPending
                                  ? const Color(0xFFD97706)
                                  : isResLimitReached
                                      ? textGray
                                      : primaryTeal,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 12, horizontal: 6),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                resButtonText,
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _AddServiceBottomSheet extends StatefulWidget {
  final int salonId;
  final int bookingId;
  final VoidCallback onSuccess;

  const _AddServiceBottomSheet({
    required this.salonId,
    required this.bookingId,
    required this.onSuccess,
  });

  @override
  State<_AddServiceBottomSheet> createState() => _AddServiceBottomSheetState();
}

class _AddServiceBottomSheetState extends State<_AddServiceBottomSheet> {
  List<Map<String, dynamic>> _services = [];
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _fetchServices();
  }

  Future<void> _fetchServices() async {
    try {
      final response = await Supabase.instance.client
          .from('services')
          .select()
          .eq('salon_id', widget.salonId);

      if (mounted) {
        setState(() {
          _services = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addServiceToBooking(Map<String, dynamic> service) async {
    setState(() => _isSaving = true);

    try {
      final res = await Supabase.instance.client
          .from('bookings')
          .select('addons, salon_id, barber_shops(owner_id, name)')
          .eq('id', widget.bookingId)
          .single();

      List<dynamic> currentAddons = [];
      if (res['addons'] != null && res['addons'] is List) {
        currentAddons = List.from(res['addons']);
      }

      final Map<String, dynamic> addonData = {
        "name": service['name'],
        "price": service['price'],
        "status": "pending"
      };

      currentAddons.add(addonData);

      await Supabase.instance.client
          .from('bookings')
          .update({'addons': currentAddons}).eq('id', widget.bookingId);

      final shopData = res['barber_shops'] as Map<String, dynamic>? ?? {};
      final ownerId = shopData['owner_id'];
      final salonName = shopData['name'] ?? 'Salon';

      if (ownerId != null) {
        try {
          final customerName = Supabase.instance.client.auth.currentUser
                  ?.userMetadata?['full_name'] ??
              'A customer';

          await Supabase.instance.client.from('inbox_messages').insert({
            'user_id': ownerId,
            'salon_id': res['salon_id'],
            'booking_id': widget.bookingId,
            'title': 'Add-on Service Request',
            'message':
                '$customerName requested to add "${service['name']}" (₹${service['price']}) to their booking at $salonName.',
            'type': 'addon_request',
            'is_read': false,
          });

          await Supabase.instance.client.functions
              .invoke('send-push-notification', body: {
            'user_id': ownerId,
            'title': 'Add-on Service Request',
            'body':
                '$customerName requested to add ${service['name']} (₹${service['price']}).',
            'type': 'addon_request',
            'booking_id': widget.bookingId,
          });
        } catch (notifErr) {
          debugPrint("Error sending add-on notification: $notifErr");
        }
      }

      if (mounted) {
        Navigator.pop(context);
        widget.onSuccess();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Add-on Service Request Sent!"),
            backgroundColor: primaryTeal,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = size.height;

    return Container(
      height: (height * 0.6).clamp(400.0, 800.0),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 50,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 20),
          Text("Add Service",
              style: GoogleFonts.poppins(
                  fontSize: 22, fontWeight: FontWeight.w700, color: textDark)),
          const SizedBox(height: 4),
          Text("Select a service to add to this booking",
              style: GoogleFonts.poppins(color: textGray, fontSize: 15)),
          const SizedBox(height: 20),
          if (_isSaving)
            const Expanded(
                child: Center(
                    child: CircularProgressIndicator(color: primaryTeal)))
          else if (_isLoading)
            const Expanded(
                child: Center(
                    child: CircularProgressIndicator(color: primaryTeal)))
          else if (_services.isEmpty)
            const Expanded(
                child: Center(child: Text("No extra services available")))
          else
            Expanded(
              child: ListView.separated(
                itemCount: _services.length,
                separatorBuilder: (c, i) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final service = _services[index];
                  return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Colors.grey[200]!),
                    ),
                    title: Text(
                      service['name'],
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: textDark),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("₹${service['price']}",
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: primaryTeal)),
                        const SizedBox(width: 12),
                        const Icon(Icons.add_circle_outline,
                            color: primaryTeal, size: 28),
                      ],
                    ),
                    onTap: () => _addServiceToBooking(service),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _RescheduleModalSheet extends StatefulWidget {
  const _RescheduleModalSheet();

  @override
  State<_RescheduleModalSheet> createState() => _RescheduleModalSheetState();
}

class _RescheduleModalSheetState extends State<_RescheduleModalSheet> {
  late DateTime _selectedDateTime;
  final TextEditingController _reasonCtrl = TextEditingController();
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedDateTime = DateTime.now().add(const Duration(days: 1));
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [primaryTeal, Color(0xFF0D5C54)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.update_rounded,
                      color: Colors.white, size: 26),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Request Reschedule',
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                      Text(
                        'Choose a new date & time',
                        style: GoogleFonts.poppins(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'New Appointment Time',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: textGray,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _selectedDateTime,
                        firstDate: DateTime.now(),
                        lastDate:
                            DateTime.now().add(const Duration(days: 30)),
                        builder: (ctx, child) => Theme(
                          data: Theme.of(ctx).copyWith(
                            colorScheme:
                                const ColorScheme.light(primary: primaryTeal),
                          ),
                          child: child!,
                        ),
                      );
                      if (date == null || !context.mounted) return;
                      final time = await showTimePicker(
                        context: context,
                        initialTime:
                            TimeOfDay.fromDateTime(_selectedDateTime),
                        builder: (ctx, child) => Theme(
                          data: Theme.of(ctx).copyWith(
                            colorScheme:
                                const ColorScheme.light(primary: primaryTeal),
                          ),
                          child: child!,
                        ),
                      );
                      if (time != null && mounted) {
                        setState(() {
                          _selectedDateTime = DateTime(date.year, date.month,
                              date.day, time.hour, time.minute);
                          _errorText = null;
                        });
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: primaryTeal.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: primaryTeal.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_month_rounded,
                              color: primaryTeal, size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  DateFormat('EEEE, MMMM d, yyyy')
                                      .format(_selectedDateTime),
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                    color: textDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  DateFormat('h:mm a')
                                      .format(_selectedDateTime),
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    color: primaryTeal,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.edit_calendar_rounded,
                              color: primaryTeal, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Reason (optional)',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: textGray,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _reasonCtrl,
                    maxLines: 3,
                    style: GoogleFonts.poppins(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Tell the barber why you want to reschedule...',
                      hintStyle: GoogleFonts.poppins(
                          color: textGray.withValues(alpha: 0.6), fontSize: 13),
                      contentPadding: const EdgeInsets.all(14),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                            color: Colors.grey.withValues(alpha: 0.3)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                            color: Colors.grey.withValues(alpha: 0.3)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: primaryTeal, width: 1.5),
                      ),
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _errorText!,
                      style: GoogleFonts.poppins(
                        color: Colors.red.shade700,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textGray,
                            side: BorderSide(
                                color: Colors.grey.withValues(alpha: 0.4)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: Text('Cancel',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600, fontSize: 15)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            if (!_selectedDateTime.isAfter(DateTime.now())) {
                              setState(() {
                                _errorText =
                                    "Pick a date and time in the future.";
                              });
                              return;
                            }

                            Navigator.pop(context, {
                              'dateTime': _selectedDateTime,
                              'reason': _reasonCtrl.text,
                            });
                          },
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: Text('Send Request',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryTeal,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
