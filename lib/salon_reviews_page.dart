import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'salon_repository.dart';

const Color primaryTeal = Color(0xFF147D73);
const Color accentOrange = Color(0xFFF59E0B);
const Color bgLight = Color(0xFFF8FAFC);
const Color textDark = Color(0xFF1E293B);
const Color textGray = Color(0xFF64748B);

class SalonReviewsPage extends StatefulWidget {
  final int salonId;
  final String salonName;

  const SalonReviewsPage({
    super.key,
    required this.salonId,
    required this.salonName,
  });

  @override
  State<SalonReviewsPage> createState() => _SalonReviewsPageState();
}

class _SalonReviewsPageState extends State<SalonReviewsPage> {
  List<Map<String, dynamic>> _reviews = [];
  bool _isLoading = true;
  double _averageRating = 0.0;

  @override
  void initState() {
    super.initState();
    _fetchReviews();
  }

  List<String> _blockedUserIds = [];

  Future<void> _fetchReviews() async {
    try {
      final currentUser = Supabase.instance.client.auth.currentUser;
      
      // 1. Fetch blocked user IDs for the current user
      if (currentUser != null) {
        try {
          final blockResponse = await Supabase.instance.client
              .from('blocked_users')
              .select('blocked_id')
              .eq('blocker_id', currentUser.id);
          _blockedUserIds = List<String>.from(
            (blockResponse as List).map((b) => b['blocked_id'].toString())
          );
        } catch (e) {
          debugPrint("Note: blocked_users table query failed (it might not exist yet): $e");
        }
      }

      // 2. Fetch the reviews
      final response = await Supabase.instance.client
          .from('reviews')
          .select('*, profiles(full_name)')
          .eq('salon_id', widget.salonId)
          .order('created_at', ascending: false);

      final data = List<Map<String, dynamic>>.from(response);

      // 3. Filter out reviews left by blocked users or flagged/hidden reviews (unless it's the currentUser's own review)
      final filteredData = data.where((review) {
        final reviewUserId = review['user_id']?.toString();
        
        // Blocked check
        if (_blockedUserIds.contains(reviewUserId)) return false;

        // Moderation check: Hide review if is_hidden = true or moderation_status is pending/flagged
        // EXCEPT if the review belongs to the current logged-in user (so they can see their own review status)
        final isOwnReview = currentUser != null && reviewUserId == currentUser.id;
        final isHidden = review['is_hidden'] == true || 
            review['moderation_status'] == 'pending' || 
            review['moderation_status'] == 'flagged';
        
        if (isHidden && !isOwnReview) {
          return false;
        }
        
        return true;
      }).toList();

      double total = 0;
      if (filteredData.isNotEmpty) {
        for (var r in filteredData) {
          total += (r['rating'] as num).toDouble();
        }
        _averageRating = total / filteredData.length;
      } else {
        _averageRating = 0.0;
      }

      if (mounted) {
        setState(() {
          _reviews = filteredData;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching reviews: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _reportReview(Map<String, dynamic> review) {
    final currentUser = Supabase.instance.client.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please log in to report content")),
      );
      return;
    }

    final List<String> reasons = [
      "Spam or Misleading",
      "Harassment or Abuse",
      "Inappropriate Content / Obscenity",
      "Hate Speech",
      "Other"
    ];
    String selectedReason = reasons[0];

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40.0, vertical: 12.0),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Report Review",
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold,
                    color: textDark,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "Select a reason for flagging this review:",
                  style: GoogleFonts.poppins(color: textGray, fontSize: 13),
                ),
                const SizedBox(height: 8),
                StatefulBuilder(
                  builder: (context, setInnerState) {
                    return DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: selectedReason,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: reasons.map((r) {
                        return DropdownMenuItem<String>(
                          value: r,
                          child: Text(
                            r, 
                            style: GoogleFonts.poppins(fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setInnerState(() {
                            selectedReason = val;
                          });
                        }
                      },
                    );
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        "Cancel",
                        style: GoogleFonts.poppins(color: textGray, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        try {
                          // 1. Insert into flagged_content
                          await Supabase.instance.client.from('flagged_content').insert({
                            'reporter_id': currentUser.id,
                            'review_id': review['id'],
                            'reason': selectedReason,
                          });

                          // 2. Hide review and mark pending
                          await Supabase.instance.client.from('reviews').update({
                            'is_hidden': true,
                            'moderation_status': 'pending',
                          }).eq('id', review['id']);

                          // Clear the local cache to force a fresh fetch of salon rating statistics
                          await SalonRepository.instance.clearCache();

                          if (mounted) {
                            _showFlaggedConfirmationDialog();
                          }
                        } catch (e) {
                          debugPrint("Report failed: $e");
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("Failed to flag review. Check if flagged_content table SQL is executed in Supabase."),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        }
                      },
                      child: Text(
                        "Flag",
                        style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showFlaggedConfirmationDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: primaryTeal.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: primaryTeal,
                  size: 48,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                "Review Flagged",
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                "Thank you. We have temporarily hidden this review and sent it to our moderation team. We investigate all flags within 24 hours.",
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  color: textGray,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryTeal,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _fetchReviews(); // Reload list to apply new filter immediately
                  },
                  child: Text(
                    "Got it",
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _blockUser(String blockedUserId, String blockedUserName) {
    final currentUser = Supabase.instance.client.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please log in to block users")),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          "Block User?",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold, color: textDark),
        ),
        content: Text(
          "Are you sure you want to block $blockedUserName? You will no longer see reviews or comments left by this user.",
          style: GoogleFonts.poppins(color: textGray, fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              "Cancel",
              style: GoogleFonts.poppins(color: textGray, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await Supabase.instance.client.from('blocked_users').insert({
                  'blocker_id': currentUser.id,
                  'blocked_id': blockedUserId,
                });

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("$blockedUserName has been blocked."),
                      backgroundColor: primaryTeal,
                    ),
                  );
                  _fetchReviews(); // Reload to apply filter
                }
              } catch (e) {
                debugPrint("Block failed: $e");
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Failed to block user. Check if blocked_users table SQL is executed in Supabase."),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: Text(
              "Block",
              style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddReviewSheet() {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please login to write a review")),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AddReviewSheet(
        salonId: widget.salonId,
        onReviewAdded: _fetchReviews,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Reviews",
          style: GoogleFonts.poppins(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryTeal))
          : Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _averageRating.toStringAsFixed(1),
                        style: GoogleFonts.poppins(
                          fontSize: 48,
                          fontWeight: FontWeight.w700,
                          color: primaryTeal,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: List.generate(5, (index) {
                              return Icon(
                                index < _averageRating.round()
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                color: accentOrange,
                                size: 24,
                              );
                            }),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Based on ${_reviews.length} ${_reviews.length == 1 ? 'review' : 'reviews'}",
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: textGray,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _reviews.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.rate_review_outlined,
                                size: 90,
                                color: textGray.withValues(alpha: 0.4),
                              ),
                              const SizedBox(height: 20),
                              Text(
                                "No reviews yet",
                                style: GoogleFonts.poppins(
                                  fontSize: 20,
                                  color: textGray,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "Be the first to share your experience!",
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  color: textGray.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                          itemCount: _reviews.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final review = _reviews[index];
                            final profile = review['profiles'] ?? {};
                            final name = (profile['full_name'] ?? 'Anonymous')
                                .toString();
                            final initial = name.trim().isNotEmpty
                                ? name.trim()[0].toUpperCase()
                                : 'U';
                            final date = DateTime.parse(review['created_at']);
                            final rating = review['rating'] as num;
                            
                            final currentUser = Supabase.instance.client.auth.currentUser;
                            final isOwnReview = currentUser != null && review['user_id'] == currentUser.id;

                            return Container(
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 22,
                                        backgroundColor:
                                            primaryTeal.withValues(alpha: 0.12),
                                        child: Text(
                                          initial,
                                          style: GoogleFonts.poppins(
                                            color: primaryTeal,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: GoogleFonts.poppins(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: textDark,
                                              ),
                                            ),
                                            Text(
                                              DateFormat('MMM d, yyyy')
                                                  .format(date),
                                              style: GoogleFonts.poppins(
                                                fontSize: 13,
                                                color: textGray,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: accentOrange.withValues(
                                              alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          children: [
                                            Text(
                                              rating.toStringAsFixed(1),
                                              style: GoogleFonts.poppins(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: accentOrange,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Icon(Icons.star_rounded,
                                                color: accentOrange, size: 18),
                                          ],
                                        ),
                                      ),
                                      if (!isOwnReview && currentUser != null)
                                        PopupMenuButton<String>(
                                          icon: const Icon(Icons.more_vert_rounded, color: textGray, size: 20),
                                          onSelected: (value) {
                                            if (value == 'report') {
                                              _reportReview(review);
                                            } else if (value == 'block') {
                                              _blockUser(review['user_id']?.toString() ?? '', name);
                                            }
                                          },
                                          itemBuilder: (context) => [
                                            const PopupMenuItem(
                                              value: 'report',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.flag_outlined, color: Colors.red, size: 20),
                                                  SizedBox(width: 8),
                                                  Text("Report Review"),
                                                ],
                                              ),
                                            ),
                                            const PopupMenuItem(
                                              value: 'block',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.block_outlined, color: Colors.red, size: 20),
                                                  SizedBox(width: 8),
                                                  Text("Block User"),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                  if (review['comment'] != null &&
                                      review['comment']
                                          .toString()
                                          .isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    Text(
                                      review['comment'].toString(),
                                      style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        height: 1.5,
                                        color: textDark,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddReviewSheet,
        backgroundColor: primaryTeal,
        child: const Icon(Icons.rate_review_rounded, color: Colors.white),
      ),
    );
  }
}

class _AddReviewSheet extends StatefulWidget {
  final int salonId;
  final VoidCallback onReviewAdded;

  const _AddReviewSheet({
    required this.salonId,
    required this.onReviewAdded,
  });

  @override
  State<_AddReviewSheet> createState() => _AddReviewSheetState();
}

class _AddReviewSheetState extends State<_AddReviewSheet> {
  int _selectedRating = 0;
  final TextEditingController _commentCtrl = TextEditingController();
  bool _isSubmitting = false;
  bool _isLoadingExisting = true;
  int? _existingReviewId;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _fetchExistingReview();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchExistingReview() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoadingExisting = false);
      return;
    }

    try {
      final response = await Supabase.instance.client
          .from('reviews')
          .select()
          .eq('salon_id', widget.salonId)
          .eq('user_id', user.id)
          .maybeSingle();

      if (response != null && mounted) {
        setState(() {
          _existingReviewId = response['id'];
          _selectedRating = (response['rating'] as num).toInt();
          _commentCtrl.text = response['comment']?.toString() ?? '';
          _isEditing = true;
          _isLoadingExisting = false;
        });
      } else {
        if (mounted) setState(() => _isLoadingExisting = false);
      }
    } catch (e) {
      debugPrint("Error fetching existing review: $e");
      if (mounted) setState(() => _isLoadingExisting = false);
    }
  }

  Future<void> _submitReview() async {
    if (_selectedRating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a star rating")),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final user = Supabase.instance.client.auth.currentUser!;

    try {
      if (_isEditing && _existingReviewId != null) {
        await Supabase.instance.client.from('reviews').update({
          'rating': _selectedRating,
          'comment': _commentCtrl.text.trim(),
        }).eq('id', _existingReviewId!);
      } else {
        await Supabase.instance.client.from('reviews').insert({
          'salon_id': widget.salonId,
          'user_id': user.id,
          'rating': _selectedRating,
          'comment': _commentCtrl.text.trim(),
        });
      }

      if (mounted) {
        Navigator.pop(context);
        widget.onReviewAdded();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditing ? "Review updated!" : "Review submitted!"),
            backgroundColor: primaryTeal,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        if (e.toString().contains("unique_user_salon_review")) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text("You have already reviewed this salon.")),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Error: $e")),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Container(
            padding: EdgeInsets.fromLTRB(
              20, 
              16, 
              20, 
              24 + MediaQuery.of(context).viewInsets.bottom
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: _isLoadingExisting
                ? const SizedBox(
                    height: 200,
                    child: Center(
                      child: CircularProgressIndicator(color: primaryTeal),
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 50,
                            height: 5,
                            decoration: BoxDecoration(
                              color: Colors.grey[300],
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          _isEditing ? "Edit your review" : "Rate your experience",
                          style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: textDark,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (index) {
                            return IconButton(
                              onPressed: () =>
                                  setState(() => _selectedRating = index + 1),
                              icon: Icon(
                                index < _selectedRating
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                color: accentOrange,
                                size: 40,
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 24),
                        TextField(
                          controller: _commentCtrl,
                          maxLines: 4,
                          style: GoogleFonts.poppins(fontSize: 15, color: textDark),
                          decoration: InputDecoration(
                            hintText: "Share your experience (optional)",
                            hintStyle: GoogleFonts.poppins(color: textGray, fontSize: 15),
                            filled: true,
                            fillColor: Colors.grey[100],
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.all(16),
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : _submitReview,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryTeal,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16)),
                              elevation: 0,
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    height: 24,
                                    width: 24,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : Text(
                                    _isEditing ? "Update Review" : "Submit Review",
                                    style: GoogleFonts.poppins(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
