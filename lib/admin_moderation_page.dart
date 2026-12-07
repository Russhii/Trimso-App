import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

class AdminModerationPage extends StatelessWidget {
  const AdminModerationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const AdminModerationQueueView(isEmbedded: false);
  }
}

class AdminModerationQueueView extends StatefulWidget {
  final bool isEmbedded;
  const AdminModerationQueueView({super.key, this.isEmbedded = false});

  @override
  State<AdminModerationQueueView> createState() => _AdminModerationQueueViewState();
}

class _AdminModerationQueueViewState extends State<AdminModerationQueueView> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _flaggedItems = [];
  bool _isLoading = true;
  bool _isProcessing = false;

  final Color primaryTeal = const Color(0xFF147D73);
  final Color backgroundLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);
  final Color accentRed = const Color(0xFFEF4444);
  final Color accentGreen = const Color(0xFF10B981);

  @override
  void initState() {
    super.initState();
    _fetchFlaggedContent();
  }

  Future<void> _fetchFlaggedContent() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final response = await _supabase
          .from('flagged_content')
          .select('''
            *,
            reviews (
              id,
              rating,
              comment,
              created_at,
              user_id,
              profiles (full_name),
              barber_shops (name)
            )
          ''')
          .order('created_at', ascending: false);

      final flaggedItems = List<Map<String, dynamic>>.from(response);

      // Fetch reporter profiles in memory to bypass the missing schema foreign key relationship
      final reporterIds = flaggedItems
          .map((item) => item['reporter_id'] as String?)
          .whereType<String>()
          .toSet()
          .toList();

      final Map<String, String> reporterNames = {};
      if (reporterIds.isNotEmpty) {
        final profilesRes = await _supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', reporterIds);
        
        for (final p in profilesRes) {
          final id = p['id'] as String?;
          final name = p['full_name'] as String?;
          if (id != null && name != null) {
            reporterNames[id] = name;
          }
        }
      }

      for (final item in flaggedItems) {
        final reporterId = item['reporter_id'] as String?;
        if (reporterId != null && reporterNames.containsKey(reporterId)) {
          item['profiles'] = {'full_name': reporterNames[reporterId]};
        } else {
          item['profiles'] = {'full_name': 'Anonymous'};
        }
      }

      if (mounted) {
        setState(() {
          _flaggedItems = flaggedItems;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("❌ Error fetching flagged content: $e");
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error fetching flagged reviews: $e"),
            backgroundColor: accentRed,
          ),
        );
      }
    }
  }

  Future<void> _approveReview(Map<String, dynamic> item) async {
    setState(() => _isProcessing = true);
    final reviewId = item['review_id'];
    final flagId = item['id'];

    try {
      // 1. Update reviews status to approved and show it
      await _supabase.from('reviews').update({
        'moderation_status': 'approved',
        'is_hidden': false,
      }).eq('id', reviewId);

      // 2. Delete the flag from flagged_content
      await _supabase.from('flagged_content').delete().eq('id', flagId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Review approved and flag dismissed successfully!"),
            backgroundColor: Colors.green,
          ),
        );
        _fetchFlaggedContent();
      }
    } catch (e) {
      debugPrint("❌ Error approving review: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to approve review: $e"),
            backgroundColor: accentRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _deleteReview(Map<String, dynamic> item) async {
    setState(() => _isProcessing = true);
    final reviewId = item['review_id'];

    try {
      // 1. Delete review (will cascade delete from flagged_content due to foreign key)
      await _supabase.from('reviews').delete().eq('id', reviewId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Review deleted permanently!"),
            backgroundColor: Colors.redAccent,
          ),
        );
        _fetchFlaggedContent();
      }
    } catch (e) {
      debugPrint("❌ Error deleting review: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to delete review: $e"),
            backgroundColor: accentRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showApproveConfirmation(Map<String, dynamic> item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          "Approve Review?",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: textDark),
        ),
        content: Text(
          "This will dismiss the flag and keep this review visible to all customers on the platform.",
          style: GoogleFonts.poppins(color: textGray, fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Cancel",
              style: GoogleFonts.poppins(color: textGray, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryTeal,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _approveReview(item);
            },
            child: Text(
              "Approve Review",
              style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirmation(Map<String, dynamic> item) {
    final reviewUser = item['reviews']?['profiles']?['full_name'] ?? 'Anonymous';
    final shopName = item['reviews']?['barber_shops']?['name'] ?? 'Salon';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: accentRed, size: 28),
            const SizedBox(width: 8),
            Text(
              "Delete Review?",
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: textDark),
            ),
          ],
        ),
        content: Text(
          "Are you sure you want to permanently delete $reviewUser's review on $shopName? This action is irreversible.",
          style: GoogleFonts.poppins(color: textGray, fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Cancel",
              style: GoogleFonts.poppins(color: textGray, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentRed,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _deleteReview(item);
            },
            child: Text(
              "Delete permanently",
              style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    final Widget coreBody = Stack(
      children: [
        _isLoading
            ? _buildShimmerSkeleton()
            : _flaggedItems.isEmpty
                ? _buildEmptyState()
                : RefreshIndicator(
                    onRefresh: _fetchFlaggedContent,
                    color: primaryTeal,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _flaggedItems.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final item = _flaggedItems[index];
                        return _buildFlaggedCard(item, size);
                      },
                    ),
                  ),
        if (_isProcessing)
          Container(
            color: Colors.black.withValues(alpha: 0.35),
            child: Center(
              child: SpinKitDoubleBounce(
                color: primaryTeal,
                size: 60.0,
              ),
            ),
          ),
      ],
    );

    if (widget.isEmbedded) {
      return Container(
        color: backgroundLight,
        child: coreBody,
      );
    }

    return Scaffold(
      backgroundColor: backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Moderation Queue",
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: primaryTeal),
            onPressed: _fetchFlaggedContent,
          ),
        ],
      ),
      body: coreBody,
    );
  }

  Widget _buildFlaggedCard(Map<String, dynamic> item, Size size) {
    final review = item['reviews'] ?? {};
    final reviewUser = review['profiles']?['full_name'] ?? 'Anonymous';
    final shopName = review['barber_shops']?['name'] ?? 'Unknown Salon';
    final comment = review['comment'] ?? '(No comment text)';
    final rating = (review['rating'] as num?)?.toDouble() ?? 0.0;
    
    final reporterName = item['profiles']?['full_name'] ?? 'Anonymous';
    final reason = item['reason'] ?? 'Unspecified';
    final reportedDate = DateTime.parse(item['created_at']);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Warning header detailing the report reason
            Container(
              color: accentRed.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.flag_rounded, color: accentRed, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: GoogleFonts.poppins(color: textDark, fontSize: 13),
                        children: [
                          TextSpan(
                            text: "Flagged as ",
                            style: GoogleFonts.poppins(color: textGray),
                          ),
                          TextSpan(
                            text: reason,
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, color: accentRed),
                          ),
                          TextSpan(
                            text: " by ",
                            style: GoogleFonts.poppins(color: textGray),
                          ),
                          TextSpan(
                            text: reporterName,
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Salon & Rating Line
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          shopName,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: textDark,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Text(
                              rating.toStringAsFixed(1),
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFF59E0B),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 16),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Review content
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade100),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Review by $reviewUser",
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                color: textDark,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          comment,
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            height: 1.45,
                            color: textDark.withValues(alpha: 0.9),
                            fontStyle: comment.startsWith('(') ? FontStyle.italic : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Date and Action Buttons (Responsive Layout to prevent overflow on mobile)
                  size.width < 480
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              "Reported ${DateFormat('MMM d, h:mm a').format(reportedDate)}",
                              style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: accentGreen.withValues(alpha: 0.4)),
                                      foregroundColor: accentGreen,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                    ),
                                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                                    label: Text(
                                      "Approve",
                                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 12),
                                    ),
                                    onPressed: () => _showApproveConfirmation(item),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: accentRed,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      elevation: 0,
                                    ),
                                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                                    label: Text(
                                      "Delete",
                                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 12),
                                    ),
                                    onPressed: () => _showDeleteConfirmation(item),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Reported ${DateFormat('MMM d, h:mm a').format(reportedDate)}",
                              style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                            ),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(color: accentGreen.withValues(alpha: 0.4)),
                                    foregroundColor: accentGreen,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  ),
                                  icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                                  label: Text(
                                    "Approve",
                                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  onPressed: () => _showApproveConfirmation(item),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: accentRed,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    elevation: 0,
                                  ),
                                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                  label: Text(
                                    "Delete",
                                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                  onPressed: () => _showDeleteConfirmation(item),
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
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.gavel_rounded,
            size: 80,
            color: textGray.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            "Clear Queue!",
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: textDark,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "No reviews currently flagged for moderation.",
            style: GoogleFonts.poppins(
              color: textGray,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmerSkeleton() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 3,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        return Container(
<<<<<<< HEAD
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(20)),
=======
          height: 220,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.shade100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
>>>>>>> ae3954f (Save local Trimso changes)
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
<<<<<<< HEAD
                    Container(
                        height: 16, width: 140, color: Colors.grey.shade200),
                    const SizedBox(height: 12),
                    Container(
                        height: 48,
                        width: double.infinity,
                        color: Colors.grey.shade100),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                            height: 12, width: 80, color: Colors.grey.shade200),
                        Row(
                          children: [
                            Container(
                                height: 32,
                                width: 70,
                                color: Colors.grey.shade200),
                            const SizedBox(width: 8),
                            Container(
                                height: 32,
                                width: 70,
                                color: Colors.grey.shade200),
=======
                    Container(height: 20, width: 140, color: Colors.grey.shade100),
                    const SizedBox(height: 16),
                    Container(height: 60, width: double.infinity, color: Colors.grey.shade50),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(height: 14, width: 100, color: Colors.grey.shade100),
                        Row(
                          children: [
                            Container(height: 36, width: 80, color: Colors.grey.shade100),
                            const SizedBox(width: 8),
                            Container(height: 36, width: 80, color: Colors.grey.shade100),
>>>>>>> ae3954f (Save local Trimso changes)
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
