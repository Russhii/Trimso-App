import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

class OwnerModerationTrackerPage extends StatefulWidget {
  const OwnerModerationTrackerPage({super.key});

  @override
  State<OwnerModerationTrackerPage> createState() => _OwnerModerationTrackerPageState();
}

class _OwnerModerationTrackerPageState extends State<OwnerModerationTrackerPage> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _trackerItems = [];
  bool _isLoading = true;

  final Color primaryTeal = const Color(0xFF147D73);
  final Color accentOrange = const Color(0xFFF59E0B);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  @override
  void initState() {
    super.initState();
    _fetchOwnerFlags();
  }

  Future<void> _fetchOwnerFlags() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final currentUser = _supabase.auth.currentUser;
      if (currentUser == null) {
        if (mounted) {
          setState(() => _isLoading = false);
        }
        return;
      }

      // Fetch flagged reviews the owner has permission to read (secured by RLS policies)
      final response = await _supabase
          .from('flagged_content')
          .select('''
            *,
            reviews (
              id,
              rating,
              comment,
              created_at,
              moderation_status,
              is_hidden,
              profiles (full_name),
              barber_shops (
                name,
                owner_id
              )
            )
          ''')
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _trackerItems = List<Map<String, dynamic>>.from(response)
              .where((item) => item['reviews'] != null)
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("❌ Error fetching owner tracker logs: $e");
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error fetching flag statuses: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Flagged Reviews Tracker",
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: primaryTeal),
            onPressed: _fetchOwnerFlags,
          ),
        ],
      ),
      body: _isLoading
          ? _buildShimmerSkeleton()
          : _trackerItems.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _fetchOwnerFlags,
                  color: primaryTeal,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildInfoBanner(),
                      const SizedBox(height: 16),
                      ..._trackerItems.map((item) => _buildTrackerCard(item)),
                    ],
                  ),
                ),
    );
  }

  Widget _buildInfoBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: primaryTeal.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryTeal.withValues(alpha: 0.15)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: primaryTeal, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Moderation Underway",
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: primaryTeal,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "To maintain platform integrity, all reported reviews are immediately hidden from other customers while our moderation team investigates the flags. We resolve all flags within 24 hours.",
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    height: 1.5,
                    color: textDark.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackerCard(Map<String, dynamic> item) {
    final review = item['reviews'] ?? {};
    final reviewAuthor = review['profiles']?['full_name'] ?? 'Anonymous';
    final shopName = review['barber_shops']?['name'] ?? 'Salon';
    final comment = review['comment'] ?? '(No comment text)';
    final rating = (review['rating'] as num?)?.toDouble() ?? 0.0;
    
    final reason = item['reason'] ?? 'Unspecified';
    final reportedDate = DateTime.parse(item['created_at']);
    final modStatus = review['moderation_status'] ?? 'pending';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header showing status
            Container(
              color: accentOrange.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.flag_rounded, color: accentOrange, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        reason,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: accentOrange,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      modStatus.toUpperCase(),
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          shopName,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: textDark,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Text(
                            rating.toStringAsFixed(1),
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.amber.shade700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.star_rounded, color: Colors.amber.shade700, size: 16),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Review content
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: bgLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade100),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Review by $reviewAuthor",
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                            color: textDark,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          comment,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            height: 1.4,
                            color: textDark.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Date
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Flagged on ${DateFormat('MMM d, yyyy').format(reportedDate)}",
                        style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                      ),
                      Text(
                        "Under Review",
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accentOrange,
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
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: primaryTeal.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.check_circle_outline_rounded,
                size: 64,
                color: primaryTeal,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              "All Reviews Clean!",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: textDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "You have not flagged any reviews, or all your flagged reviews have been successfully processed and resolved by our moderation team.",
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: textGray,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
        ),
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
          height: 190,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.shade100),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 38,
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
=======
                    Container(height: 18, width: 150, color: Colors.grey.shade100),
                    const SizedBox(height: 12),
                    Container(height: 48, width: double.infinity, color: Colors.grey.shade50),
>>>>>>> ae3954f (Save local Trimso changes)
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
<<<<<<< HEAD
                        Container(
                            height: 12, width: 110, color: Colors.grey.shade200),
                        Container(
                            height: 12, width: 60, color: Colors.grey.shade200),
=======
                        Container(height: 12, width: 120, color: Colors.grey.shade100),
                        Container(height: 12, width: 70, color: Colors.grey.shade100),
>>>>>>> ae3954f (Save local Trimso changes)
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
