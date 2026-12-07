import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'message_detail_page.dart';

class OwnerInboxPage extends StatefulWidget {
  const OwnerInboxPage({super.key});

  @override
  State<OwnerInboxPage> createState() => _OwnerInboxPageState();
}

class _OwnerInboxPageState extends State<OwnerInboxPage> {
  late Future<List<Map<String, dynamic>>> _messagesFuture;
  RealtimeChannel? _channel;

  static const Color primaryTeal = Color(0xFF147D73);
  static const Color accentOrange = Color(0xFFF59E0B);
  static const Color bgLight = Color(0xFFF8FAFC);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);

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
        .channel('owner_inbox_realtime')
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
        .subscribe();
  }

  Future<List<Map<String, dynamic>>> _fetchMessages() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final response = await Supabase.instance.client
          .from('inbox_messages')
          .select('*, barber_shops(name)')
          .eq('user_id', userId)
          .order('created_at', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error fetching owner messages: $e');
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

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: Text(
          "Shop Inbox",
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _messagesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0));
          }
          if (snapshot.hasError) {
            return Center(child: Text("Error: ${snapshot.error}"));
          }

          final messages = snapshot.data ?? [];

          if (messages.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.mark_as_unread_outlined,
                      size: 80, color: textGray.withValues(alpha: 0.3)),
                  const SizedBox(height: 16),
                  Text(
                    "No notifications yet",
                    style: GoogleFonts.poppins(fontSize: 16, color: textGray),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => setState(() {
              _messagesFuture = _fetchMessages();
            }),
            color: primaryTeal,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isRead = msg['is_read'] as bool;
                    final shopName = msg['barber_shops']?['name'] ?? 'Shop';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () {
                          if (!isRead) _markAsRead(msg['id']);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MessageDetailPage(
                                messageId: msg['id'],
                                bookingId: msg['booking_id'],
                                title: msg["title"],
                                salon: shopName,
                                message: msg["message"],
                                time: _formatTimeAgo(msg['created_at']),
                                type: msg['type'],
                                isRead: true,
                              ),
                            ),
                          ).then((_) => setState(() {
                                _messagesFuture = _fetchMessages();
                              }));
                        },
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4))
                            ],
                            border: Border.all(
                                color: isRead
                                    ? Colors.transparent
                                    : primaryTeal.withValues(alpha: 0.2)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isRead
                                      ? bgLight
                                      : primaryTeal.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  msg['type'] == 'booking_new'
                                      ? Icons.new_releases
                                      : Icons.notifications_active_outlined,
                                  color: isRead ? textGray : primaryTeal,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(msg['title'],
                                        style: GoogleFonts.poppins(
                                            fontWeight: FontWeight.bold,
                                            color: textDark,
                                            fontSize: 15)),
                                    const SizedBox(height: 2),
                                    Text(msg['message'],
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.poppins(
                                            fontSize: 13, color: textGray)),
                                    const SizedBox(height: 4),
                                    Text(
                                      _formatTimeAgo(msg['created_at']),
                                      style: TextStyle(
                                          fontSize: 11,
                                          color:
                                              textGray.withValues(alpha: 0.7)),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isRead)
                                Container(
                                    width: 10,
                                    height: 10,
                                    decoration: const BoxDecoration(
                                        color: primaryTeal,
                                        shape: BoxShape.circle)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
