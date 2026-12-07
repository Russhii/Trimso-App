import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

const Color primaryTeal = Color(0xFF147D73);
const Color accentOrange = Color(0xFFF59E0B);
const Color bgLight = Color(0xFFF8FAFC);
const Color textDark = Color(0xFF1E293B);
const Color textGray = Color(0xFF64748B);

class MessageDetailPage extends StatefulWidget {
  final int messageId;
  final int? bookingId;
  final String title;
  final String salon;
  final String message;
  final String time;
  final String? type;
  final bool isRead;

  const MessageDetailPage({
    super.key,
    required this.messageId,
    this.bookingId,
    required this.title,
    required this.salon,
    required this.message,
    required this.time,
    this.type,
    this.isRead = true,
  });

  @override
  State<MessageDetailPage> createState() => _MessageDetailPageState();
}

class _MessageDetailPageState extends State<MessageDetailPage> {
  bool _isProcessing = false;
  bool _isLoadingBooking = false;
  Map<String, dynamic>? _bookingDetails;

  @override
  void initState() {
    super.initState();
    if (widget.bookingId != null &&
        (widget.type == 'reschedule_request' ||
            widget.type == 'booking_new' ||
            widget.type == 'booking_request' ||
            widget.type == 'addon_request')) {
      _loadBookingDetails();
    }
  }

  Future<void> _loadBookingDetails() async {
    if (widget.bookingId == null) return;
    setState(() => _isLoadingBooking = true);
    try {
      final res = await Supabase.instance.client
          .from('bookings')
          .select('*')
          .eq('id', widget.bookingId!)
          .maybeSingle();

      if (res != null && res['user_id'] != null) {
        try {
          final profileRes = await Supabase.instance.client
              .from('profiles')
              .select('*')
              .eq('id', res['user_id'])
              .maybeSingle();
          if (profileRes != null) {
            res['profiles'] = profileRes;
          }
        } catch (pe) {
          debugPrint("Error loading profile details: $pe");
        }
      }

      if (mounted) {
        setState(() {
          _bookingDetails = res;
          _isLoadingBooking = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading booking details in MessageDetailPage: $e");
      if (mounted) {
        setState(() => _isLoadingBooking = false);
      }
    }
  }

  Future<void> _acceptAddon() async {
    if (widget.bookingId == null || _bookingDetails == null) return;
    setState(() => _isProcessing = true);
    try {
      final List<dynamic> addons = List.from(_bookingDetails!['addons'] ?? []);
      bool updated = false;
      for (var a in addons) {
        if (a is Map && a['status'] == 'pending') {
          a['status'] = 'accepted';
          updated = true;
        }
      }

      if (updated) {
        await Supabase.instance.client
            .from('bookings')
            .update({'addons': addons})
            .eq('id', widget.bookingId!);

        final customerId = _bookingDetails!['user_id'];
        final salonId = _bookingDetails!['salon_id'];

        if (customerId != null) {
          try {
            await Supabase.instance.client.from('inbox_messages').insert({
              'user_id': customerId,
              'salon_id': salonId,
              'booking_id': widget.bookingId,
              'title': 'Add-on Service Approved',
              'message':
                  'Your add-on service request at ${widget.salon} has been approved!',
              'type': 'addon_accepted',
              'is_read': false,
            });

            await Supabase.instance.client.functions
                .invoke('send-push-notification', body: {
              'user_id': customerId,
              'title': 'Add-on Service Approved',
              'body':
                  'Your add-on service request at ${widget.salon} has been approved!',
              'type': 'addon_accepted',
              'booking_id': widget.bookingId,
            });
          } catch (e) {
            debugPrint("Notification error: $e");
          }
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Add-on service approved"),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _rejectAddon() async {
    if (widget.bookingId == null || _bookingDetails == null) return;
    setState(() => _isProcessing = true);
    try {
      final List<dynamic> addons = List.from(_bookingDetails!['addons'] ?? []);
      bool updated = false;
      for (var a in addons) {
        if (a is Map && a['status'] == 'pending') {
          a['status'] = 'rejected';
          updated = true;
        }
      }

      if (updated) {
        await Supabase.instance.client
            .from('bookings')
            .update({'addons': addons})
            .eq('id', widget.bookingId!);

        final customerId = _bookingDetails!['user_id'];
        final salonId = _bookingDetails!['salon_id'];

        if (customerId != null) {
          try {
            await Supabase.instance.client.from('inbox_messages').insert({
              'user_id': customerId,
              'salon_id': salonId,
              'booking_id': widget.bookingId,
              'title': 'Add-on Service Declined',
              'message':
                  'Your add-on service request at ${widget.salon} was declined.',
              'type': 'addon_rejected',
              'is_read': false,
            });

            await Supabase.instance.client.functions
                .invoke('send-push-notification', body: {
              'user_id': customerId,
              'title': 'Add-on Service Declined',
              'body':
                  'Your add-on service request at ${widget.salon} was declined.',
              'type': 'addon_rejected',
              'booking_id': widget.bookingId,
            });
          } catch (e) {
            debugPrint("Notification error: $e");
          }
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Add-on service declined"),
            backgroundColor: Colors.orange,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _acceptBooking() async {
    if (widget.bookingId == null) return;
    setState(() => _isProcessing = true);
    try {
      final bookingRes = await Supabase.instance.client
          .from('bookings')
          .select('salon_id, user_id, barber_shops(name)')
          .eq('id', widget.bookingId!)
          .single();

      final customerId = bookingRes['user_id'];
      final salonId = bookingRes['salon_id'];
      final salonName = bookingRes['barber_shops']?['name'] ?? widget.salon;

      await Supabase.instance.client
          .from('bookings')
          .update({'status': 'accepted'})
          .eq('id', widget.bookingId!);

      if (customerId != null) {
        try {
          await Supabase.instance.client.from('inbox_messages').insert({
            'user_id': customerId,
            'salon_id': salonId,
            'booking_id': widget.bookingId,
            'title': 'Appointment Accepted',
            'message': 'Your appointment at $salonName is confirmed.',
            'type': 'booking_accepted',
            'is_read': false,
          });

          await Supabase.instance.client.functions
              .invoke('send-push-notification', body: {
            'user_id': customerId,
            'title': 'Appointment Accepted',
            'body': 'Your appointment at $salonName is confirmed.',
            'type': 'booking_accepted',
            'booking_id': widget.bookingId,
          });
        } catch (e) {
          debugPrint("Push/inbox error: $e");
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Booking accepted"),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _rejectBooking() async {
    if (widget.bookingId == null) return;
    setState(() => _isProcessing = true);
    try {
      final bookingRes = await Supabase.instance.client
          .from('bookings')
          .select('salon_id, user_id, barber_shops(name)')
          .eq('id', widget.bookingId!)
          .single();

      final customerId = bookingRes['user_id'];
      final salonId = bookingRes['salon_id'];
      final salonName = bookingRes['barber_shops']?['name'] ?? widget.salon;

      await Supabase.instance.client.from('bookings').update({
        'status': 'rejected',
        'reschedule_requested': false,
        'reschedule_date': null,
        'reschedule_reason': null,
      }).eq('id', widget.bookingId!);

      if (customerId != null) {
        try {
          await Supabase.instance.client.from('inbox_messages').insert({
            'user_id': customerId,
            'salon_id': salonId,
            'booking_id': widget.bookingId,
            'title': 'Appointment Rejected',
            'message':
                'Unfortunately your booking at $salonName was not accepted.',
            'type': 'booking_rejected',
            'is_read': false,
          });

          await Supabase.instance.client.functions
              .invoke('send-push-notification', body: {
            'user_id': customerId,
            'title': 'Appointment Rejected',
            'body': 'Your booking at $salonName was declined.',
            'type': 'booking_rejected',
            'booking_id': widget.bookingId,
          });
        } catch (e) {
          debugPrint("Push/inbox error: $e");
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Booking declined"),
            backgroundColor: Colors.orange,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _acceptReschedule() async {
    if (widget.bookingId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Error: Booking ID is missing for this message."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final bookingRes = await Supabase.instance.client
          .from('bookings')
          .select('reschedule_date, salon_id, user_id')
          .eq('id', widget.bookingId!)
          .single();

      final String? rawNewDate = bookingRes['reschedule_date'];

      await Supabase.instance.client.rpc(
        'accept_reschedule',
        params: {'p_booking_id': widget.bookingId},
      );

      try {
        final currentUserId = Supabase.instance.client.auth.currentUser?.id;
        final isCustomer = currentUserId == bookingRes['user_id'];

        String targetId = '';
        if (isCustomer) {
          final salonRes = await Supabase.instance.client
              .from('barber_shops')
              .select('owner_id')
              .eq('id', bookingRes['salon_id'])
              .single();
          targetId = salonRes['owner_id'];
        } else {
          targetId = bookingRes['user_id'];
        }

        final String newTimeText = rawNewDate != null
            ? DateFormat('MMM dd, hh:mm a')
                .format(DateTime.parse(rawNewDate).toLocal())
            : 'new time';

        await Supabase.instance.client.from('inbox_messages').insert({
          'user_id': targetId,
          'salon_id': bookingRes['salon_id'],
          'booking_id': widget.bookingId,
          'title': 'Reschedule Accepted',
          'message':
              'Your reschedule request has been approved. New time: $newTimeText',
          'type': 'reschedule_accepted',
          'is_read': false,
        });

        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': targetId,
          'title': 'Reschedule Accepted',
          'body': 'Your reschedule request is approved. New time: $newTimeText',
          'type': 'reschedule_accepted',
          'booking_id': widget.bookingId,
        });
      } catch (notifErr) {
        debugPrint("Reschedule notification error: $notifErr");
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Reschedule accepted"),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        String errorMsg = e.message;
        if (e.message.contains('SLOT_CONFLICT') || e.code == 'SLOT_CONFLICT') {
          errorMsg =
              "Cannot accept: Barber is already booked for this requested time slot.";
        } else if (e.message.contains('NO_PENDING_RESCHEDULE') ||
            e.code == 'NO_PENDING_RESCHEDULE') {
          errorMsg = "This request is no longer pending.";
        } else if (e.message.contains('FORBIDDEN') || e.code == 'FORBIDDEN') {
          errorMsg = "Only the shop owner can accept this.";
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _rejectReschedule() async {
    if (widget.bookingId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Error: Booking ID is missing for this message."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final bookingRes = await Supabase.instance.client
          .from('bookings')
          .select('salon_id, user_id')
          .eq('id', widget.bookingId!)
          .single();

      await Supabase.instance.client.rpc(
        'reject_reschedule',
        params: {'p_booking_id': widget.bookingId},
      );

      try {
        final currentUserId = Supabase.instance.client.auth.currentUser?.id;
        final isCustomer = currentUserId == bookingRes['user_id'];

        String targetId = '';
        if (isCustomer) {
          final salonRes = await Supabase.instance.client
              .from('barber_shops')
              .select('owner_id')
              .eq('id', bookingRes['salon_id'])
              .single();
          targetId = salonRes['owner_id'];
        } else {
          targetId = bookingRes['user_id'];
        }

        await Supabase.instance.client.from('inbox_messages').insert({
          'user_id': targetId,
          'salon_id': bookingRes['salon_id'],
          'booking_id': widget.bookingId,
          'title': 'Reschedule Declined',
          'message':
              'The reschedule request for the booking has been declined.',
          'type': 'reschedule_rejected',
          'is_read': false,
        });

        await Supabase.instance.client.functions
            .invoke('send-push-notification', body: {
          'user_id': targetId,
          'title': 'Reschedule Declined',
          'body': 'Your reschedule request was declined.',
          'type': 'reschedule_rejected',
          'booking_id': widget.bookingId,
        });
      } catch (notifErr) {
        debugPrint("Reject reschedule notification error: $notifErr");
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Reschedule declined"),
            backgroundColor: Colors.orange,
          ),
        );
        Navigator.pop(context);
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isActionableType = widget.type == 'reschedule_request' ||
        widget.type == 'booking_new' ||
        widget.type == 'booking_request' ||
        widget.type == 'addon_request';

    final bool isPendingReschedule =
        _bookingDetails?['reschedule_requested'] == true;
    final bool isPendingBooking =
        _bookingDetails?['status'] == 'pending';
    final List<dynamic> addons = _bookingDetails?['addons'] is List
        ? List.from(_bookingDetails!['addons'])
        : [];
    final bool hasPendingAddon =
        addons.any((a) => a is Map && a['status'] == 'pending');

    final bool canTakeAction =
        isPendingReschedule || isPendingBooking || hasPendingAddon;

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Message",
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: primaryTeal.withValues(alpha: 0.12),
                          child: Icon(
                            isActionableType
                                ? Icons.schedule_rounded
                                : Icons.notifications_active_rounded,
                            color: primaryTeal,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: GoogleFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: textDark,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                "From: ${widget.salon}",
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  color: primaryTeal,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.time,
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: textGray,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        widget.message,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          height: 1.5,
                          color: textDark,
                        ),
                      ),
                    ),
                    if (isActionableType && _isLoadingBooking) ...[
                      const SizedBox(height: 20),
                      const Center(
                        child: CircularProgressIndicator(color: primaryTeal),
                      ),
                    ],
                    if (isActionableType && _bookingDetails != null) ...[
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: primaryTeal.withValues(alpha: 0.3)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Booking Details",
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: primaryTeal,
                              ),
                            ),
                            const Divider(height: 20),
                            if (_bookingDetails!['profiles'] != null) ...[
                              Text(
                                "Customer: ${_bookingDetails!['profiles']['full_name'] ?? _bookingDetails!['profiles']['email'] ?? 'Guest'}",
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: textDark,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              "Service: ${_bookingDetails!['service_name'] ?? '—'}",
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color: textDark,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (_bookingDetails!['price'] != null)
                              Text(
                                "Amount: ₹${_bookingDetails!['price']}",
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: accentOrange,
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              "Date & Time: ${DateFormat('MMM dd, yyyy • hh:mm a').format(DateTime.parse(_bookingDetails!['booking_date']).toLocal())}",
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: textDark,
                                decoration: isPendingReschedule
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            if (isPendingReschedule &&
                                _bookingDetails!['reschedule_date'] != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                "Requested New Time: ${DateFormat('MMM dd, yyyy • hh:mm a').format(DateTime.parse(_bookingDetails!['reschedule_date']).toLocal())}",
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: primaryTeal,
                                ),
                              ),
                            ],
                            if (_bookingDetails!['reschedule_reason'] != null &&
                                (_bookingDetails!['reschedule_reason']
                                        as String)
                                    .trim()
                                    .isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                "Reason: \"${_bookingDetails!['reschedule_reason']}\"",
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontStyle: FontStyle.italic,
                                  color: textDark,
                                ),
                              ),
                            ],
                            if (addons.isNotEmpty) ...[
                              const Divider(height: 20),
                              Text(
                                "Add-on Services:",
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: primaryTeal,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ...addons.map((a) {
                                if (a is! Map) return const SizedBox.shrink();
                                final status = (a['status'] ?? 'pending').toString();
                                final isPending = status == 'pending';
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        "• ${a['name']} (+₹${a['price']})",
                                        style: GoogleFonts.poppins(
                                          fontSize: 13,
                                          fontWeight: isPending
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          color: textDark,
                                        ),
                                      ),
                                      Text(
                                        status.toUpperCase(),
                                        style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: isPending
                                              ? accentOrange
                                              : (status == 'accepted'
                                                  ? Colors.green
                                                  : Colors.red),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (!canTakeAction)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Text(
                            "Status: ${(_bookingDetails!['status'] ?? 'processed').toString().toUpperCase()}",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textGray,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            if (isActionableType && canTakeAction)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: OutlinedButton(
                          onPressed: _isProcessing
                              ? null
                              : (hasPendingAddon
                                  ? _rejectAddon
                                  : (isPendingReschedule
                                      ? _rejectReschedule
                                      : _rejectBooking)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade700,
                            side: BorderSide(color: Colors.red.shade200),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              "Decline",
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isProcessing
                              ? null
                              : (hasPendingAddon
                                  ? _acceptAddon
                                  : (isPendingReschedule
                                      ? _acceptReschedule
                                      : _acceptBooking)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryTeal,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isProcessing
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    "Accept",
                                    style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
