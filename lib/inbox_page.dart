import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'message_detail_page.dart';

class InboxPage extends StatefulWidget {
  const InboxPage({super.key});

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  late Future<List<Map<String, dynamic>>> _messagesFuture;
  RealtimeChannel? _channel;

  final Color primaryTeal = const Color(0xFF147D73);
  final Color accentOrange = const Color(0xFFF59E0B);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  @override
  void initState() {
    super.initState();
    _messagesFuture = _fetchMessages();
    _subscribeToMessages();
  }

  @override
  void dispose() {
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  void _subscribeToMessages() {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    _channel = Supabase.instance.client
        .channel('inbox_messages_realtime')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'inbox_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            if (mounted) {
              setState(() {
                _messagesFuture = _fetchMessages();
              });
            }
          },
        )
        .subscribe((status, error) {
      if (error != null) {
        debugPrint('Subscription error: $error');
      }
    });
  }

  Future<List<Map<String, dynamic>>> _fetchMessages() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('No user ID found for fetching messages');
      return [];
    }

    try {
      final response = await Supabase.instance.client
          .from('inbox_messages')
          .select('*, barber_shops(name)')
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error fetching messages: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading messages: $e')),
        );
      }
      return [];
    }
  }

  Future<void> _markAsRead(int id) async {
    try {
      await Supabase.instance.client
          .from('inbox_messages')
          .update({'is_read': true}).eq('id', id);

      setState(() {
        _messagesFuture = _fetchMessages();
      });
    } catch (e) {
      debugPrint('Error marking read: $e');
    }
  }

  Future<void> _markAllAsRead() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await Supabase.instance.client
          .from('inbox_messages')
          .update({'is_read': true}).eq('user_id', userId);

      setState(() {
        _messagesFuture = _fetchMessages();
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text("All messages marked as read"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error marking all read: $e');
    }
  }

  String _formatTimeAgo(String timestamp) {
    final date = DateTime.parse(timestamp).toLocal();
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inMinutes < 60) {
      return "${difference.inMinutes} min ago";
    } else if (difference.inHours < 24) {
      return "${difference.inHours} hours ago";
    } else if (difference.inDays == 1) {
      return "Yesterday";
    } else {
      return "${difference.inDays} days ago";
    }
  }

  IconData _getIconForType(String? type) {
    switch (type) {
      case 'booking_accepted':
      case 'reschedule_accepted':
        return Icons.check_circle;
      case 'booking_rejected':
      case 'booking_cancelled':
      case 'reschedule_rejected':
        return Icons.cancel;
      case 'reschedule_request':
        return Icons.schedule;
      default:
        return Icons.notifications_active;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          "Inbox",
          style: GoogleFonts.poppins(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              Icons.mark_email_read_outlined,
              color: primaryTeal,
            ),
            tooltip: "Mark all as read",
            onPressed: _markAllAsRead,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _messagesFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(color: primaryTeal),
              );
            }

            if (snapshot.hasError) {
              return Center(
                child: Text(
                  "Error loading messages",
                  style: GoogleFonts.poppins(
                    color: Colors.redAccent,
                    fontSize: 16,
                  ),
                ),
              );
            }

            final messages = snapshot.data ?? [];

            if (messages.isEmpty) {
              return RefreshIndicator(
                color: primaryTeal,
                onRefresh: () async {
                  setState(() {
                    _messagesFuture = _fetchMessages();
                  });
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    height: MediaQuery.of(context).size.height * 0.7,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.inbox_outlined,
                            size: 90,
                            color: textGray.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            "No messages yet",
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              color: textGray,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "When you receive notifications,\nthey will appear here.",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: textGray.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            return RefreshIndicator(
              color: primaryTeal,
              onRefresh: () async {
                setState(() {
                  _messagesFuture = _fetchMessages();
                });
              },
              child: ListView.builder(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final msg = messages[index];
                  final salonData =
                      msg['barber_shops'] as Map<String, dynamic>? ?? {};
                  final salonName = salonData['name'] ?? 'System';
                  final isRead = msg['is_read'] as bool;
                  final timeAgo = _formatTimeAgo(msg['created_at']);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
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
                      border: isRead
                          ? null
                          : Border.all(
                              color: primaryTeal.withValues(alpha: 0.3),
                              width: 1.2),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          if (!isRead) {
                            _markAsRead(msg['id']);
                          }
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MessageDetailPage(
                                messageId: msg['id'],
                                bookingId: msg['booking_id'],
                                title: msg["title"],
                                salon: salonName,
                                message: msg["message"],
                                time: timeAgo,
                                type: msg['type'],
                                isRead: true,
                              ),
                            ),
                          ).then((_) {
                            if (mounted) {
                              setState(() {
                                _messagesFuture = _fetchMessages();
                              });
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 26,
                                backgroundColor: isRead
                                    ? textGray.withValues(alpha: 0.12)
                                    : primaryTeal.withValues(alpha: 0.15),
                                child: Icon(
                                  isRead
                                      ? Icons.check_circle_outline
                                      : _getIconForType(msg['type']),
                                  color: isRead ? textGray : primaryTeal,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      msg["title"] ?? "Notification",
                                      style: GoogleFonts.poppins(
                                        fontSize: 16,
                                        fontWeight: isRead
                                            ? FontWeight.w600
                                            : FontWeight.w700,
                                        color: textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      salonName,
                                      style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        color: primaryTeal,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      msg["message"] ?? "",
                                      style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        color: textGray,
                                        height: 1.4,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    timeAgo,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: textGray,
                                    ),
                                  ),
                                  if (!isRead) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: primaryTeal,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
