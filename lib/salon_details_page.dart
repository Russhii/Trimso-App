import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import 'payment_service.dart';
import 'platform_charge_service.dart';
import 'salon_reviews_page.dart';
import 'terms_and_conditions_page.dart';

class SalonDetailsPage extends StatefulWidget {
  final Map<String, dynamic> salon;

  const SalonDetailsPage({super.key, required this.salon});

  @override
  State<SalonDetailsPage> createState() => _SalonDetailsPageState();
}

class _SalonDetailsPageState extends State<SalonDetailsPage> {
  final Color primaryTeal = const Color(0xFF147D73);
  final Color accentOrange = const Color(0xFFF59E0B);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  final PageController _imagePageController = PageController();
  int _currentImageIndex = 0;

  List<Map<String, dynamic>> _reviews = [];
  bool _isLoadingReviews = true;
  late int _reviewCount;
  late double _averageRating;

  @override
  void initState() {
    super.initState();
    _reviewCount = (widget.salon['total_reviews'] as num?)?.toInt() ?? 0;
    _averageRating = (widget.salon['rating'] as num?)?.toDouble() ?? 0.0;
    _fetchReviewsPreview();
  }

  @override
  void dispose() {
    _imagePageController.dispose();
    super.dispose();
  }

  bool _isOfferValid(Map<String, dynamic> salonData) {
    if (salonData['offer_is_active'] != true) return false;

    if (salonData['offer_valid_until'] != null) {
      try {
        final expiry = DateTime.parse(salonData['offer_valid_until']).toLocal();
        if (expiry.isBefore(DateTime.now())) {
          return false;
        }
      } catch (e) {
        debugPrint("Error parsing offer date: $e");
      }
    }
    return true;
  }

  Future<void> _fetchReviewsPreview() async {
    try {
      final currentUser = Supabase.instance.client.auth.currentUser;
      List<String> blockedUserIds = [];

      if (currentUser != null) {
        try {
          final blockResponse = await Supabase.instance.client
              .from('blocked_users')
              .select('blocked_id')
              .eq('blocker_id', currentUser.id);
          blockedUserIds = List<String>.from(
            (blockResponse as List).map((b) => b['blocked_id'].toString())
          );
        } catch (e) {
          debugPrint("Note: blocked_users table query failed in details preview: $e");
        }
      }

      final response = await Supabase.instance.client
          .from('reviews')
          .select('*, profiles(full_name)')
          .eq('salon_id', widget.salon['id'])
          .order('created_at', ascending: false);

      final data = List<Map<String, dynamic>>.from(response);

      // Filter out reviews left by blocked users or flagged/hidden reviews (unless it's the currentUser's own review)
      final filteredData = data.where((review) {
        final reviewUserId = review['user_id']?.toString();
        
        // Blocked check
        if (blockedUserIds.contains(reviewUserId)) return false;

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
      }).take(3).toList();

      if (mounted) {
        final visibleReviews = data.where((review) {
          final reviewUserId = review['user_id']?.toString();
          final isOwnReview =
              currentUser != null && reviewUserId == currentUser.id;
          final isHidden = review['is_hidden'] == true ||
              review['moderation_status'] == 'pending' ||
              review['moderation_status'] == 'flagged';
          return !(isHidden && !isOwnReview) &&
              !blockedUserIds.contains(reviewUserId);
        }).toList();

        double avg = _averageRating;
        if (visibleReviews.isNotEmpty) {
          final total = visibleReviews.fold<double>(
              0.0, (sum, r) => sum + ((r['rating'] as num?)?.toDouble() ?? 0.0));
          avg = total / visibleReviews.length;
        }

        setState(() {
          _reviews = filteredData;
          if (visibleReviews.isNotEmpty ||
              widget.salon['total_reviews'] == null) {
            _reviewCount = visibleReviews.length;
            _averageRating = avg;
          }
          _isLoadingReviews = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading reviews: $e");
      if (mounted) setState(() => _isLoadingReviews = false);
    }
  }

  Future<void> _launchNavigation() async {
    final lat = widget.salon['latitude'];
    final lng = widget.salon['longitude'];

    if (lat == null || lng == null) {
      final address = widget.salon['address'] ?? '';
      if (address.isNotEmpty) {
        final Uri queryUrl = Uri.parse(
            "https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}");
        await launchUrl(queryUrl, mode: LaunchMode.externalApplication);
      }
      return;
    }

    final Uri googleMapsUrl = Uri.parse("google.navigation:q=$lat,$lng&mode=d");
    if (await canLaunchUrl(googleMapsUrl)) {
      await launchUrl(googleMapsUrl);
    } else {
      final webUrl = Uri.parse(
          "https://www.google.com/maps/search/?api=1&query=$lat,$lng");
      await launchUrl(webUrl, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _callShop() async {
    String? rawPhone = widget.salon['shop_phone'] as String?;
    if (rawPhone == null || rawPhone.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Phone number not available"),
            backgroundColor: Colors.red),
      );
      return;
    }
    final cleanPhone = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final Uri telUri = Uri(scheme: 'tel', path: cleanPhone);
    if (await canLaunchUrl(telUri)) {
      await launchUrl(telUri, mode: LaunchMode.externalApplication);
    }
  }

  void _goToReviewsPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SalonReviewsPage(
          salonId: widget.salon['id'],
          salonName: widget.salon['name'] ?? 'Salon',
        ),
      ),
    ).then((_) => _fetchReviewsPreview());
  }

  void _shareSalon() async {
    final name = widget.salon['name'] ?? 'Salon';
    final address = widget.salon['address'] ?? 'No address';
    final rating = widget.salon['rating']?.toString() ?? 'N/A';

    final shareText = 'Check out $name!\n'
        '⭐ $rating • $address\n\n'
        'Book your appointment now on Trimso:\n'
        'https://play.google.com/store/apps/details?id=com.app.trimso\n\n'
        'See you at the salon! ✂️';

    await Share.share(
      shareText,
      subject: 'Check out $name – Great grooming awaits!',
    );
  }

  void _showBookingSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _BookingBottomSheet(salon: widget.salon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<dynamic> images = widget.salon['image_urls'] ?? [];
    final bool isOfferActive = _isOfferValid(widget.salon);

    int reviewCount = _reviewCount;
    double rating = _averageRating;

    if (widget.salon['reviews'] != null &&
        widget.salon['reviews'] is List &&
        (widget.salon['reviews'] as List).isNotEmpty) {
      final currentUser = Supabase.instance.client.auth.currentUser;
      final reviewsList = (widget.salon['reviews'] as List).where((r) {
        final reviewUserId = r['user_id']?.toString();
        final isOwnReview =
            currentUser != null && reviewUserId == currentUser.id;
        final isHidden = r['is_hidden'] == true ||
            r['moderation_status'] == 'pending' ||
            r['moderation_status'] == 'flagged';

        if (isHidden && !isOwnReview) {
          return false;
        }
        return true;
      }).toList();

      reviewCount = reviewsList.length;

      if (reviewCount > 0) {
        double totalRating = 0;
        for (var r in reviewsList) {
          totalRating += (r['rating'] as num?)?.toDouble() ?? 0.0;
        }
        rating = totalRating / reviewCount;
      }
    }

    final bool isOpen = widget.salon['is_open'] == true;
    final String description = (widget.salon['description'] ?? '')
        .toString()
        .trim();
    final String openingHours = (widget.salon['opening_hours'] ?? '')
        .toString()
        .trim();
    final String facilities = (widget.salon['facilities'] ?? '')
        .toString()
        .trim();

    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300.0,
            pinned: true,
            backgroundColor: Colors.white,
            elevation: 0,
            leading: Container(
              margin: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.black),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            actions: [
              Container(
                margin: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
                child: IconButton(
                  icon: const Icon(Icons.share, color: Colors.black),
                  onPressed: _shareSalon,
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                children: [
                  if (images.isNotEmpty)
                    PageView.builder(
                      controller: _imagePageController,
                      onPageChanged: (index) =>
                          setState(() => _currentImageIndex = index),
                      itemCount: images.length,
                      itemBuilder: (context, index) {
                        return CachedNetworkImage(
                          imageUrl: images[index].toString(),
                          memCacheWidth: 900,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(
                            color: const Color(0xFFF1F5F9),
                            child: Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: primaryTeal.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                          errorWidget: (_, __, ___) => Container(
                              color: Colors.grey[200],
                              child: const Icon(Icons.broken_image, size: 50)),
                        );
                      },
                    )
                  else
                    Container(
                        color: Colors.grey[200],
                        child: const Icon(Icons.store,
                            size: 60, color: Colors.grey)),
                  if (images.length > 1)
                    Positioned(
                      bottom: 30,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          images.length,
                          (index) => AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            height: 8,
                            width: _currentImageIndex == index ? 24 : 8,
                            decoration: BoxDecoration(
                                color: _currentImageIndex == index
                                    ? Colors.white
                                    : Colors.white54,
                                borderRadius: BorderRadius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(widget.salon['name'] ?? 'Unknown Salon',
                            style: GoogleFonts.poppins(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: textDark)),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isOpen
                              ? Colors.green.withValues(alpha: 0.1)
                              : Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          isOpen ? "Open Now" : "Closed",
                          style: GoogleFonts.poppins(
                            color: isOpen
                                ? Colors.green.shade700
                                : Colors.red.shade700,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.star, color: accentOrange, size: 18),
                      const SizedBox(width: 4),
                      Text(rating.toStringAsFixed(1),
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold, color: textDark)),
                      const SizedBox(width: 4),
                      Text("($reviewCount)",
                          style: GoogleFonts.poppins(
                              color: textGray, fontSize: 13)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            "•  ${widget.salon['address'] ?? 'No Address'}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                                color: textGray, fontSize: 13)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildActionButton(Icons.directions, "Directions", true,
                          _launchNavigation),
                      _buildActionButton(Icons.call, "Call", false, _callShop),
                      _buildActionButton(Icons.star_outline, "Reviews", false,
                          _goToReviewsPage),
                      _buildActionButton(
                          Icons.share, "Share", false, _shareSalon),
                    ],
                  ),
                  if (isOfferActive) ...[
                    const Divider(height: 40),
                    Row(
                      children: [
                        Icon(Icons.local_offer, color: accentOrange),
                        const SizedBox(width: 8),
                        Text("Offers",
                            style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: textDark)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: accentOrange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: accentOrange.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                widget.salon['offer_name'] ?? 'Special Offer',
                                style: GoogleFonts.poppins(
                                    color: textDark,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                    color: accentOrange,
                                    borderRadius: BorderRadius.circular(8)),
                                child: Text(
                                  "${widget.salon['offer_percentage']}% OFF",
                                  style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12),
                                ),
                              )
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (widget.salon['offer_description'] != null)
                            Text(widget.salon['offer_description'],
                                style: GoogleFonts.poppins(
                                    color: textDark, fontSize: 13)),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Text("Code: ",
                                  style: GoogleFonts.poppins(
                                      color: textGray, fontSize: 13)),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                    border: Border.all(
                                        color: textGray.withValues(alpha: 0.5)),
                                    borderRadius: BorderRadius.circular(4)),
                                child: Text(
                                  widget.salon['offer_coupon_code'] ?? '',
                                  style: GoogleFonts.poppins(
                                      color: textDark,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1,
                                      fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                          if (widget.salon['offer_min_amount'] != null &&
                              (widget.salon['offer_min_amount'] as num) > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 6.0),
                              child: Text(
                                  "Min. spend ₹${(widget.salon['offer_min_amount'] as num).toStringAsFixed(0)}",
                                  style: GoogleFonts.poppins(
                                      color: textGray, fontSize: 12)),
                            )
                        ],
                      ),
                    ),
                  ] else if (widget.salon['today_offer'] != null &&
                      widget.salon['today_offer']
                          .toString()
                          .trim()
                          .isNotEmpty) ...[
                    const Divider(height: 40),
                    Row(
                      children: [
                        Icon(Icons.local_offer, color: accentOrange),
                        const SizedBox(width: 8),
                        Text("Offers",
                            style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: textDark)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: accentOrange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: accentOrange.withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        widget.salon['today_offer'].toString(),
                        style: GoogleFonts.poppins(
                            color: textDark,
                            fontWeight: FontWeight.w600,
                            fontSize: 15),
                      ),
                    ),
                  ],
                  const Divider(height: 40),
                  Text("About",
                      style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textDark)),
                  const SizedBox(height: 8),
                  Text(
                      description.isNotEmpty
                          ? description
                          : "Experience world-class grooming services at ${widget.salon['name']}. We offer haircuts, shaving, spa treatments and more.",
                      style: GoogleFonts.poppins(color: textGray, height: 1.5)),
                  if (openingHours.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: primaryTeal.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.schedule_rounded,
                              size: 16, color: primaryTeal),
                          const SizedBox(width: 8),
                          Text(
                            "Hours: $openingHours",
                            style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: textDark),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (facilities.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: facilities
                          .split(',')
                          .map((f) => f.trim())
                          .where((f) => f.isNotEmpty)
                          .map((f) => Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: bgLight,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: const Color(0xFFE2E8F0)),
                                ),
                                child: Text(
                                  f,
                                  style: GoogleFonts.poppins(
                                      fontSize: 12, color: textDark),
                                ),
                              ))
                          .toList(),
                    ),
                  ],
                  const Divider(height: 40),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Reviews",
                          style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: textDark)),
                      TextButton(
                          onPressed: _goToReviewsPage,
                          child: Text("See All",
                              style: GoogleFonts.poppins(
                                  color: primaryTeal,
                                  fontWeight: FontWeight.w600))),
                    ],
                  ),
                  if (_isLoadingReviews)
                    Center(child: CircularProgressIndicator(color: primaryTeal))
                  else if (_reviews.isEmpty)
                    const Center(child: Text("No reviews yet"))
                  else
                    Column(
                      children: _reviews.map((review) {
                        final profile = review['profiles'] ?? {};
                        return _buildReviewItem(
                            profile['full_name'] ?? 'Anonymous',
                            review['rating'],
                            review['comment']);
                      }).toList(),
                    ),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        decoration: const BoxDecoration(color: Colors.white, boxShadow: [
          BoxShadow(
              color: Colors.black12, blurRadius: 10, offset: Offset(0, -4))
        ]),
        child: SafeArea(
          top: false,
          child: ElevatedButton(
            onPressed: () => _showBookingSheet(context),
            style: ElevatedButton.styleFrom(
                backgroundColor: primaryTeal,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16))),
            child: Text("Book Appointment",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontSize: 16)),
          ),
        ),
      ),
    );
  }

  Widget _buildReviewItem(String name, int rating, String? comment) {
    final String initial =
        name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey[100]!)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                  radius: 16,
                  backgroundColor: primaryTeal.withValues(alpha: 0.1),
                  child: Text(initial,
                      style: TextStyle(
                          color: primaryTeal, fontWeight: FontWeight.bold))),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(name,
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600, color: textDark))),
              Text("$rating ⭐",
                  style: TextStyle(
                      color: accentOrange, fontWeight: FontWeight.bold)),
            ],
          ),
          if (comment != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(comment,
                    style: TextStyle(fontSize: 13, color: textGray))),
        ],
      ),
    );
  }

  Widget _buildActionButton(
      IconData icon, String label, bool isPrimary, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: isPrimary
                    ? primaryTeal.withValues(alpha: 0.1)
                    : Colors.grey[50],
                shape: BoxShape.circle),
            child: Icon(icon, color: isPrimary ? primaryTeal : textDark),
          ),
          const SizedBox(height: 8),
          Text(label,
              style: GoogleFonts.poppins(
                  fontSize: 12, color: textDark, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _BookingBottomSheet extends StatefulWidget {
  final Map<String, dynamic> salon;
  const _BookingBottomSheet({required this.salon});

  @override
  State<_BookingBottomSheet> createState() => _BookingBottomSheetState();
}

class _BookingBottomSheetState extends State<_BookingBottomSheet> {
  final Color primaryTeal = const Color(0xFF147D73);
  final Color accentOrange = const Color(0xFFF59E0B);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  late final PaymentService _paymentService;

  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _staff = [];

  final Set<Map<String, dynamic>> _selectedServices = {};
  Map<String, dynamic>? _selectedStaff;

  DateTime _selectedDate = DateTime.now();
  DateTime? _selectedSlot;

  int _totalDurationMinutes = 0;
  DateTime? _estimatedEndTime;
  List<Map<String, dynamic>> _existingBookings = [];

  int _selectedPeriod = 0;

  int _startHour = 9;
  int _endHour = 20;

  bool _isLoadingServices = true;
  bool _isLoadingStaff = true;
  bool _isLoadingSlots = false;
  int _slotRequestToken = 0;

  RealtimeChannel? _bookingsChannel;
  bool _isProcessingPayment = false;
  String? _checkoutIdempotencyKey;

  String _unisexCategory = 'men';
  String _selectedPaymentMethod = 'razorpay';

  final TextEditingController _couponCtrl = TextEditingController();
  double _appliedDiscount = 0.0;
  String? _appliedCouponCode;
  bool _isApplyingCoupon = false;
  double _offerMinAmount = 0.0;
  double _offerPercentage = 0.0;
  PlatformChargeInfo _platformChargeInfo = const PlatformChargeInfo(
    bookingCharge: PlatformChargeService.fallbackDefaultCharge,
  );

  static const List<String> _menKeywords = [
    'haircut',
    'hair cut',
    'fade',
    'beard',
    'shave',
    'trim',
    'hairspa',
    'hair spa',
    'grooming',
    'styling',
    'wax',
    'face',
    'facial',
    'massage'
  ];
  static const List<String> _womenKeywords = [
    'haircut',
    'hair cut',
    'hairspa',
    'hair spa',
    'manicure',
    'pedicure',
    'facial',
    'waxing',
    'threading',
    'color',
    'highlights',
    'keratin',
    'makeup',
    'cleanup',
    'bleach'
  ];

  bool get _isUnisex =>
      (widget.salon['target_gender'] ?? '').toString().toLowerCase() ==
      'unisex';

  List<Map<String, dynamic>> _filteredServices() {
    if (!_isUnisex) return _services;
    final keywords = _unisexCategory == 'men' ? _menKeywords : _womenKeywords;
    final filtered = _services.where((s) {
      final name = (s['name'] ?? '').toString().toLowerCase();
      return keywords.any((k) => name.contains(k));
    }).toList();
    return filtered.isEmpty ? _services : filtered;
  }

  @override
  void initState() {
    super.initState();
    _parseOpeningHours();

    if (DateTime.now().hour >= _endHour ||
        (DateTime.now().hour == _endHour - 1 && DateTime.now().minute > 30)) {
      _selectedDate = DateTime.now().add(const Duration(days: 1));
    }

    _paymentService = PaymentService(
      onSuccess: _handlePaymentSuccess,
      onError: _handlePaymentError,
      onExternalWallet: _handleExternalWallet,
    );

    Future.wait([
      _fetchServices(),
      _fetchStaff(),
      _fetchTakenSlots(),
      _fetchPlatformCharge(),
    ]);

    _bookingsChannel = Supabase.instance.client
        .channel('public:bookings_salon_${widget.salon['id']}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'bookings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'salon_id',
            value: widget.salon['id'],
          ),
          callback: (payload) {
            if (mounted) {
              _fetchTakenSlots();
            }
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    if (_bookingsChannel != null) {
      Supabase.instance.client.removeChannel(_bookingsChannel!);
    }
    _paymentService.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  bool _isOfferValid(Map<String, dynamic> salonData) {
    if (salonData['offer_is_active'] != true) return false;
    if (salonData['offer_valid_until'] != null) {
      try {
        final expiry = DateTime.parse(salonData['offer_valid_until']).toLocal();
        if (expiry.isBefore(DateTime.now())) return false;
      } catch (e) {
        debugPrint("Error parsing offer date: $e");
      }
    }
    return true;
  }

  void _toggleService(Map<String, dynamic> service) {
    setState(() {
      if (_selectedServices.contains(service)) {
        _selectedServices.remove(service);
      } else {
        _selectedServices.add(service);
      }

      _totalDurationMinutes = _selectedServices.fold(0, (sum, s) {
        return sum + ((s['duration_minutes'] as num?)?.toInt() ?? 30);
      });

      if (_selectedSlot != null &&
          !_canBookAt(_selectedSlot!, _totalDurationMinutes)) {
        _selectedSlot = null;
        _estimatedEndTime = null;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  "Selected time is no longer available for the total duration. Please pick another time.")),
        );
      } else if (_selectedSlot != null) {
        _estimatedEndTime =
            _selectedSlot!.add(Duration(minutes: _totalDurationMinutes));
      }

      if (_appliedCouponCode != null) {
        double newSubtotal = _selectedServices.fold(
            0, (sum, s) => sum + (s['price'] as num).toDouble());
        if (newSubtotal < _offerMinAmount) {
          _appliedCouponCode = null;
          _appliedDiscount = 0.0;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text("Coupon removed: Minimum spend not met."),
              backgroundColor: Colors.orange));
        } else {
          _appliedDiscount = newSubtotal * (_offerPercentage / 100);
        }
      }
    });
  }

  Future<void> _applyCouponCode() async {
    final code = _couponCtrl.text.trim().toUpperCase();
    if (code.isEmpty) return;

    setState(() => _isApplyingCoupon = true);

    try {
      final response = await Supabase.instance.client
          .from('barber_shops')
          .select(
              'offer_is_active, offer_coupon_code, offer_percentage, offer_min_amount, offer_valid_until')
          .eq('id', widget.salon['id'])
          .maybeSingle();

      if (!mounted) return;

      if (response == null || !_isOfferValid(response)) {
        _showError("No active offers currently.");
        setState(() => _isApplyingCoupon = false);
        return;
      }

      final actualCode =
          response['offer_coupon_code']?.toString().trim().toUpperCase();
      if (code != actualCode) {
        _showError("Invalid coupon code.");
        setState(() => _isApplyingCoupon = false);
        return;
      }

      double currentSubtotal = _selectedServices.fold(
          0, (sum, s) => sum + (s['price'] as num).toDouble());
      final double minAmount =
          (response['offer_min_amount'] as num?)?.toDouble() ?? 0.0;

      if (currentSubtotal < minAmount) {
        _showError(
            "Minimum spend of ₹${minAmount.toStringAsFixed(0)} required.");
        setState(() => _isApplyingCoupon = false);
        return;
      }

      final double percent =
          (response['offer_percentage'] as num?)?.toDouble() ?? 0.0;
      final calculatedDiscount = currentSubtotal * (percent / 100);

      setState(() {
        _offerMinAmount = minAmount;
        _offerPercentage = percent;
        _appliedDiscount = calculatedDiscount;
        _appliedCouponCode = code;
      });

      FocusScope.of(context).unfocus();

      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("Coupon applied successfully!",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      debugPrint("COUPON DATABASE ERROR: $e");
      _showError("Error applying coupon: DB columns might be missing.");
    }

    setState(() => _isApplyingCoupon = false);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message, style: const TextStyle(color: Colors.white)),
      backgroundColor: Colors.red,
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _parseOpeningHours() {
    String? hoursStr = widget.salon['opening_hours']?.toString();
    if (hoursStr != null && hoursStr.isNotEmpty) {
      try {
        List<String> parts =
            hoursStr.split(RegExp(r'\s*-\s*|to', caseSensitive: false));
        if (parts.length >= 2) {
          _startHour = _convertTimeStringToHour(parts[0]);
          _endHour = _convertTimeStringToHour(parts[1]);
          if (_endHour <= _startHour) {
            _endHour = 23;
          }
        }
      } catch (e) {
        debugPrint("Failed to parse opening_hours: $e, using defaults.");
      }
    }
  }

  int _convertTimeStringToHour(String timeStr) {
    timeStr = timeStr.trim().toLowerCase();
    bool isPM = timeStr.contains('pm');
    bool isAM = timeStr.contains('am');
    String cleanTime = timeStr.replaceAll(RegExp(r'[^0-9:]'), '');
    if (cleanTime.isEmpty) return 9;

    List<String> timeParts = cleanTime.split(':');
    int hour = int.tryParse(timeParts[0]) ?? 9;

    if (isPM && hour < 12) hour += 12;
    if (isAM && hour == 12) hour = 0;
    return hour;
  }

  bool _isBarberBusyAt(dynamic staffId, DateTime slotStart, DateTime slotEnd) {
    for (var b in _existingBookings) {
      final status = (b['status'] ?? '').toString().toLowerCase();
      if (b['booking_date'] == null || status == 'cancelled' || status == 'rejected') {
        continue;
      }

      final dynamic rawBookingStaffId = b['staff_id'];

      // A booking with staff_id == null should only block when the shop has NO staff registered
      if (rawBookingStaffId == null && _staff.isNotEmpty) {
        continue;
      }

      // If booking is specifically assigned to another barber, it doesn't block this barber
      if (rawBookingStaffId != null &&
          staffId != null &&
          rawBookingStaffId.toString() != staffId.toString()) {
        continue;
      }

      DateTime existingStart = DateTime.parse(b['booking_date']).toLocal();
      DateTime existingEnd = b['end_time'] != null
          ? DateTime.parse(b['end_time']).toLocal()
          : existingStart.add(const Duration(minutes: 30));

      if (slotStart.isBefore(existingEnd) && slotEnd.isAfter(existingStart)) {
        return true;
      }
    }
    return false;
  }

  int _getOccupiedBarberCountAt(DateTime slotStart) {
    final int duration = _totalDurationMinutes > 0 ? _totalDurationMinutes : 30;
    final slotEnd = slotStart.add(Duration(minutes: duration));

    if (_staff.isEmpty) {
      for (var b in _existingBookings) {
        final status = (b['status'] ?? '').toString().toLowerCase();
        if (b['booking_date'] == null || status == 'cancelled' || status == 'rejected') {
          continue;
        }
        DateTime existingStart = DateTime.parse(b['booking_date']).toLocal();
        DateTime existingEnd = b['end_time'] != null
            ? DateTime.parse(b['end_time']).toLocal()
            : existingStart.add(const Duration(minutes: 30));
        if (slotStart.isBefore(existingEnd) && slotEnd.isAfter(existingStart)) {
          return 1;
        }
      }
      return 0;
    }

    int occupiedCount = 0;
    for (var staffMember in _staff) {
      if (_isBarberBusyAt(staffMember['id'], slotStart, slotEnd)) {
        occupiedCount++;
      }
    }
    return occupiedCount;
  }

  bool _canBookAt(DateTime proposedStart, int totalDuration) {
    if (totalDuration == 0) return false;

    DateTime proposedEnd = proposedStart.add(Duration(minutes: totalDuration));
    DateTime shopClosingTime = DateTime(proposedStart.year, proposedStart.month,
        proposedStart.day, _endHour, 0);
    DateTime shopOpeningTime = DateTime(proposedStart.year, proposedStart.month,
        proposedStart.day, _startHour, 0);

    if (proposedStart.isBefore(shopOpeningTime)) return false;
    if (proposedEnd.isAfter(shopClosingTime)) return false;

    if (_selectedStaff != null) {
      return !_isBarberBusyAt(_selectedStaff!['id'], proposedStart, proposedEnd);
    } else {
      if (_staff.isEmpty) {
        for (var b in _existingBookings) {
          final status = (b['status'] ?? '').toString().toLowerCase();
          if (b['booking_date'] == null || status == 'cancelled' || status == 'rejected') {
            continue;
          }
          DateTime existingStart = DateTime.parse(b['booking_date']).toLocal();
          DateTime existingEnd = b['end_time'] != null
              ? DateTime.parse(b['end_time']).toLocal()
              : existingStart.add(const Duration(minutes: 30));

          if (proposedStart.isBefore(existingEnd) &&
              proposedEnd.isAfter(existingStart)) {
            return false;
          }
        }
        return true;
      }

      int freeBarberCount = 0;
      for (var staffMember in _staff) {
        if (!_isBarberBusyAt(staffMember['id'], proposedStart, proposedEnd)) {
          freeBarberCount++;
        }
      }

      return freeBarberCount > 0;
    }
  }

  Map<String, dynamic>? _findAvailableBarberForSlot(
      DateTime start, DateTime end) {
    if (_staff.isEmpty) return null;
    for (var staffMember in _staff) {
      if (!_isBarberBusyAt(staffMember['id'], start, end)) {
        return staffMember;
      }
    }
    return null;
  }

  Future<void> _fetchServices() async {
    try {
      final response = await Supabase.instance.client
          .from('services')
          .select()
          .eq('salon_id', widget.salon['id']);
      if (mounted) {
        setState(() {
          _services = List<Map<String, dynamic>>.from(response);
          _isLoadingServices = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingServices = false);
    }
  }

  Future<void> _fetchStaff() async {
    try {
      final response = await Supabase.instance.client
          .from('staff')
          .select()
          .eq('salon_id', widget.salon['id']);
      if (mounted) {
        setState(() {
          _staff = List<Map<String, dynamic>>.from(response);
          _isLoadingStaff = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingStaff = false);
    }
  }

  Future<void> _fetchTakenSlots() async {
    final requestToken = ++_slotRequestToken;
    setState(() {
      _isLoadingSlots = true;
      _selectedSlot = null;
      _estimatedEndTime = null;
    });

    _autoSelectPeriod();

    final startOfDay =
        DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    final endOfDay = DateTime(
        _selectedDate.year, _selectedDate.month, _selectedDate.day, 23, 59, 59);

    try {
      final response = await Supabase.instance.client
          .from('bookings')
          .select('booking_date, end_time, staff_id, status')
          .eq('salon_id', widget.salon['id'])
          .neq('status', 'cancelled')
          .gte('booking_date', startOfDay.toUtc().toIso8601String())
          .lte('booking_date', endOfDay.toUtc().toIso8601String());

      if (mounted && requestToken == _slotRequestToken) {
        final bookings = List<Map<String, dynamic>>.from(response);

        setState(() {
          _existingBookings = bookings;
          _isLoadingSlots = false;
        });
      }
    } catch (e) {
      debugPrint("Slot fetch error: $e");
      if (mounted && requestToken == _slotRequestToken) {
        setState(() => _isLoadingSlots = false);
      }
    }
  }

  void _autoSelectPeriod() {
    final now = DateTime.now();
    final isToday = _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
    if (!isToday) {
      setState(() => _selectedPeriod = 0);
      return;
    }
    if (now.hour >= 16) {
      setState(() => _selectedPeriod = 2);
    } else if (now.hour >= 12) {
      setState(() => _selectedPeriod = 1);
    } else {
      setState(() => _selectedPeriod = 0);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
                primary: primaryTeal,
                onPrimary: Colors.white,
                onSurface: textDark),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      _fetchTakenSlots();
    }
  }

  String _buildBookingServiceSummary({Map<String, dynamic>? assignedStaff}) {
    final List<String> serviceNames = _selectedServices
        .map((service) => service['name'] as String)
        .toList();
    String summary = serviceNames.join(', ');
    if (_appliedCouponCode != null) {
      summary += ' [Code: $_appliedCouponCode]';
    }
    if (assignedStaff != null) {
      summary += ' (with ${assignedStaff["name"]})';
    }
    return summary;
  }

  Future<void> _fetchPlatformCharge() async {
    final info = await PlatformChargeService.instance
        .fetchPlatformChargeForSalon(widget.salon['id']);
    if (mounted) {
      setState(() => _platformChargeInfo = info);
    }
  }

  BookingPriceBreakdown _calculateBreakdown() {
    double totalPrice = 0;
    for (var service in _selectedServices) {
      totalPrice += (service['price'] as num).toDouble();
    }
    return PlatformChargeService.calculateBookingBreakdown(
      serviceAmount: totalPrice,
      appliedDiscount: _appliedDiscount,
      platformBookingCharge: _platformChargeInfo.bookingCharge,
      platformChargeCity: _platformChargeInfo.cityName,
      platformChargeConfigId: _platformChargeInfo.configId,
    );
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) {
    debugPrint(
        "Payment Successful: paymentId=${response.paymentId}, orderId=${response.orderId}, signature=${response.signature}");

    _verifyPaymentAndBook(
      paymentId: response.paymentId ?? '',
      orderId: response.orderId ?? '',
      signature: response.signature ?? '',
    );
  }

  Future<void> _verifyPaymentAndBook({
    required String paymentId,
    required String orderId,
    required String signature,
  }) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || !mounted) return;

    final idempotencyKey = _checkoutIdempotencyKey ??= const Uuid().v4();
    final String finalServiceName =
        _buildBookingServiceSummary(assignedStaff: _selectedStaff);
    final breakdown = _calculateBreakdown();

    try {
      final result = await _paymentService.verifyPaymentAndBook(
        paymentId: paymentId,
        orderId: orderId,
        signature: signature,
        idempotencyKey: idempotencyKey,
        userId: user.id,
        salonId: widget.salon['id'],
        serviceName: finalServiceName,
        price: breakdown.amountPayableToSalon,
        serviceAmount: breakdown.serviceAmount,
        couponDiscount: breakdown.couponDiscount,
        amountPayableToSalon: breakdown.amountPayableToSalon,
        platformBookingCharge: breakdown.platformBookingCharge,
        totalBookingAmount: breakdown.totalBookingAmount,
        platformChargeCity: breakdown.platformChargeCity,
        platformChargeConfigId: breakdown.platformChargeConfigId,
        bookingDate: _selectedSlot!,
        endTime: _estimatedEndTime!,
        staffId: _selectedStaff?['id'],
      );

      if (!mounted) return;

      await _sendBookingNotification(
        bookingId: result.bookingId,
        userId: user,
        finalServiceName: finalServiceName,
        paymentStatus: 'paid',
      );

      if (mounted) {
        setState(() {
          _isProcessingPayment = false;
          _checkoutIdempotencyKey = null;
        });
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Payment & Booking Successful!'),
            backgroundColor: primaryTeal,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } on PaymentException catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessingPayment = false;
        _checkoutIdempotencyKey = null;
      });
      if (e.isSlotConflict) {
        _fetchTakenSlots();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: e.isSlotConflict ? Colors.orange : Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessingPayment = false;
        _checkoutIdempotencyKey = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payment verification error: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    setState(() {
      _isProcessingPayment = false;
      _checkoutIdempotencyKey = null;
    });
    final message = (response.message?.isNotEmpty == true)
        ? response.message!
        : 'Payment was cancelled or failed. Please try again.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Payment Failed: $message"),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    if (!mounted) return;
    setState(() => _isProcessingPayment = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text("External Wallet Selected: ${response.walletName}")),
    );
  }

  void _processCheckout(BookingPriceBreakdown breakdown) {
    if (_selectedServices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please select a service")));
      return;
    }
    if (_selectedSlot == null || _estimatedEndTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Please select an available time slot")));
      return;
    }

    _checkoutIdempotencyKey = const Uuid().v4();

    if (breakdown.platformBookingCharge <= 0) {
      setState(() => _isProcessingPayment = true);
      _finalizeBookingInSupabase(
        paymentStatus: 'paid',
        paymentId: 'FREE_BOOKING',
      );
    } else {
      _initiateRazorpay(breakdown);
    }
  }

  Future<void> _initiateRazorpay(BookingPriceBreakdown breakdown) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("Please login to book")));
      return;
    }
    if (!_paymentService.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              "Online payment is temporarily unavailable. Please try again later."),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isProcessingPayment = true);

    final idempotencyKey = _checkoutIdempotencyKey ??= const Uuid().v4();
    final serviceSummary =
        _buildBookingServiceSummary(assignedStaff: _selectedStaff);
    final serviceIds = _selectedServices
        .map((s) => s['id'])
        .where((id) => id != null)
        .toList();

    final notes = <String, String>{
      'idempotency_key': idempotencyKey,
      'user_id': user.id,
      'salon_id': widget.salon['id'].toString(),
      'service_name': serviceSummary.length > 250
          ? serviceSummary.substring(0, 250)
          : serviceSummary,
      'booking_date': _selectedSlot!.toUtc().toIso8601String(),
      'end_time': _estimatedEndTime!.toUtc().toIso8601String(),
      if (_selectedStaff?['id'] != null)
        'staff_id': _selectedStaff!['id'].toString(),
    };

    try {
      final order = await _paymentService.createOrder(
        platformChargeRupees: breakdown.platformBookingCharge,
        salonId: widget.salon['id'],
        serviceIds: serviceIds,
        couponCode: _appliedCouponCode,
        notes: notes,
      );

      if (!mounted) return;

      if (order.freeBooking) {
        await _finalizeBookingInSupabase(
          paymentStatus: 'paid',
          paymentId: 'FREE_BOOKING',
        );
        return;
      }

      _paymentService.openCheckout(
        order: order,
        merchantName: (widget.salon['name'] ?? 'Salon Booking').toString(),
        description:
            'Platform booking charge (${_selectedServices.length} service(s))',
        userPhone: user.phone,
        userEmail: user.email,
        notes: notes,
      );
    } on PaymentException catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessingPayment = false;
        _checkoutIdempotencyKey = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessingPayment = false;
        _checkoutIdempotencyKey = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error initiating payment: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _finalizeBookingInSupabase(
      {String paymentStatus = 'pending', String? paymentId}) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (!mounted || user == null) return;

    final idempotencyKey = _checkoutIdempotencyKey ??= const Uuid().v4();

    final List<String> serviceNames = [];
    for (var service in _selectedServices) {
      serviceNames.add(service['name'] as String);
    }
    String finalServiceName = serviceNames.join(', ');
    if (_appliedCouponCode != null) {
      finalServiceName += ' [Code: $_appliedCouponCode]';
    }
    Map<String, dynamic>? assignedStaff = _selectedStaff;
    if (assignedStaff == null && _staff.isNotEmpty) {
      assignedStaff =
          _findAvailableBarberForSlot(_selectedSlot!, _estimatedEndTime!);
    }

    if (assignedStaff != null) {
      finalServiceName += ' (with ${assignedStaff["name"]})';
    }

    final breakdown = _calculateBreakdown();

    try {
      final result = await Supabase.instance.client.rpc(
        'create_booking_safe',
        params: {
          'p_idempotency_key': idempotencyKey,
          'p_user_id': user.id,
          'p_salon_id': widget.salon['id'],
          'p_service_name': finalServiceName,
          'p_price': breakdown.amountPayableToSalon,
          'p_service_amount': breakdown.serviceAmount,
          'p_coupon_discount': breakdown.couponDiscount,
          'p_amount_payable_to_salon': breakdown.amountPayableToSalon,
          'p_platform_booking_charge': breakdown.platformBookingCharge,
          'p_total_booking_amount': breakdown.totalBookingAmount,
          'p_platform_charge_city': breakdown.platformChargeCity,
          'p_platform_charge_config_id': breakdown.platformChargeConfigId,
          'p_booking_date': _selectedSlot!.toUtc().toIso8601String(),
          'p_end_time': _estimatedEndTime!.toUtc().toIso8601String(),
          'p_payment_id': paymentId,
          'p_payment_status': paymentStatus,
          'p_staff_id': assignedStaff?['id'],
        },
      );

      if (!mounted) return;

      final data = Map<String, dynamic>.from(result as Map);
      final int bookingId = (data['booking_id'] as num).toInt();

      await _sendBookingNotification(
        bookingId: bookingId,
        userId: user,
        finalServiceName: finalServiceName,
        paymentStatus: paymentStatus,
      );

      if (mounted) {
        setState(() {
          _isProcessingPayment = false;
          _checkoutIdempotencyKey = null;
        });
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(paymentStatus == 'paid'
                ? 'Payment & Booking Successful!'
                : 'Booking Confirmed! Pay at salon.'),
            backgroundColor: primaryTeal,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessingPayment = false;
        _checkoutIdempotencyKey = null;
      });
      final isConflict =
          e.message.contains('SLOT_CONFLICT') || e.code == '23P01';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isConflict
              ? 'This slot was just booked. Please pick another time.'
              : 'Booking error: ${e.message}'),
          backgroundColor: isConflict ? Colors.orange : Colors.red,
        ),
      );
      if (isConflict) {
        _fetchTakenSlots();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessingPayment = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _sendBookingNotification({
    required int bookingId,
    required dynamic userId,
    required String finalServiceName,
    required String paymentStatus,
  }) async {
    try {
      final ownerId = widget.salon['owner_id'];
      if (ownerId == null) return;

      final paymentText =
          paymentStatus == 'paid' ? 'Paid booking' : 'Pay-at-salon booking';
      final titleText =
          paymentStatus == 'paid' ? 'New Paid Booking' : 'New Pending Booking';

      await Supabase.instance.client.from('inbox_messages').insert({
        'user_id': ownerId,
        'salon_id': widget.salon['id'],
        'booking_id': bookingId,
        'title': titleText,
        'message': '$paymentText: $finalServiceName on '
            '${DateFormat('MMM d, h:mm a').format(_selectedSlot!)}',
        'type': 'booking_new',
        'is_read': false,
      });

      final profileRes = await Supabase.instance.client
          .from('profiles')
          .select('full_name')
          .eq('id', userId.id)
          .maybeSingle();
      final customerName =
          profileRes?['full_name'] ?? userId.email ?? 'A customer';

      await Supabase.instance.client.functions
          .invoke('send-push-notification', body: {
        'user_id': ownerId,
        'title': titleText,
        'body': 'New booking for $finalServiceName from $customerName',
        'type': 'booking_new',
        'booking_id': bookingId,
      });
    } catch (e) {
      debugPrint('Notification error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final breakdown = _calculateBreakdown();
    final double subtotal = breakdown.serviceAmount;
    final double effectiveDiscount = breakdown.couponDiscount;

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: BoxDecoration(
        color: bgLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2))),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("1. Select Services",
                            style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: textDark)),
                        const SizedBox(height: 12),
                        if (_isUnisex) ...[
                          Container(
                            decoration: BoxDecoration(
                                color: Colors.grey[100],
                                borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.all(4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => setState(() {
                                      _unisexCategory = 'men';
                                      _selectedServices.clear();
                                      _totalDurationMinutes = 0;
                                      _selectedSlot = null;
                                    }),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _unisexCategory == 'men'
                                            ? textDark
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text('Men',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.poppins(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: _unisexCategory == 'men'
                                                  ? Colors.white
                                                  : textGray)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => setState(() {
                                      _unisexCategory = 'women';
                                      _selectedServices.clear();
                                      _totalDurationMinutes = 0;
                                      _selectedSlot = null;
                                    }),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _unisexCategory == 'women'
                                            ? const Color(0xFFD63384)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text('Women',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.poppins(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: _unisexCategory == 'women'
                                                  ? Colors.white
                                                  : textGray)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        _isLoadingServices
                            ? Center(
                                child: CircularProgressIndicator(
                                    color: primaryTeal))
                            : _services.isEmpty
                                ? Center(
                                    child: Text("No services available",
                                        style: TextStyle(color: textGray)))
                                : ListView.separated(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: _filteredServices().length,
                                    separatorBuilder: (c, i) =>
                                        const Divider(height: 24),
                                    itemBuilder: (context, index) {
                                      final service =
                                          _filteredServices()[index];
                                      final isSelected =
                                          _selectedServices.contains(service);
                                      final duration =
                                          (service['duration_minutes'] as num?)
                                                  ?.toInt() ??
                                              30;
                                      return Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Icon(Icons.content_cut,
                                                  color: primaryTeal, size: 16),
                                              const SizedBox(height: 4),
                                              Text(service['name'],
                                                  style: GoogleFonts.poppins(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 14,
                                                      color: textDark)),
                                              Row(
                                                children: [
                                                  Text(
                                                      "₹${service['price']} • ",
                                                      style:
                                                          GoogleFonts.poppins(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w500,
                                                              color: textGray,
                                                              fontSize: 13)),
                                                  Icon(Icons.timer_outlined,
                                                      size: 14,
                                                      color: textGray),
                                                  const SizedBox(width: 2),
                                                  Text("$duration mins",
                                                      style:
                                                          GoogleFonts.poppins(
                                                              color: textGray,
                                                              fontSize: 12)),
                                                ],
                                              ),
                                            ],
                                          ),
                                          GestureDetector(
                                            onTap: () =>
                                                _toggleService(service),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 20,
                                                      vertical: 8),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? primaryTeal.withValues(
                                                        alpha: 0.1)
                                                    : Colors.white,
                                                border: Border.all(
                                                    color: isSelected
                                                        ? primaryTeal
                                                        : Colors.grey[300]!),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                  isSelected ? "ADDED" : "ADD",
                                                  style: GoogleFonts.poppins(
                                                      color: isSelected
                                                          ? primaryTeal
                                                          : textDark,
                                                      fontWeight:
                                                          FontWeight.bold)),
                                            ),
                                          )
                                        ],
                                      );
                                    },
                                  ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!_isLoadingStaff && _staff.length > 1)
                    _buildSectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("2. Select Staff",
                              style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: textDark)),
                          const SizedBox(height: 12),
                          GestureDetector(
                            onTap: () => setState(() => _selectedStaff = null),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: _selectedStaff == null
                                    ? primaryTeal.withValues(alpha: 0.08)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _selectedStaff == null
                                      ? primaryTeal
                                      : Colors.grey[200]!,
                                  width: _selectedStaff == null ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor:
                                        primaryTeal.withValues(alpha: 0.1),
                                    child: Icon(Icons.shuffle_rounded,
                                        color: primaryTeal, size: 18),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text("Any Available",
                                            style: GoogleFonts.poppins(
                                                fontWeight: FontWeight.w600,
                                                color: textDark)),
                                        Text("Let us assign the best available",
                                            style: GoogleFonts.poppins(
                                                fontSize: 12, color: textGray)),
                                      ],
                                    ),
                                  ),
                                  if (_selectedStaff == null)
                                    Icon(Icons.check_circle_rounded,
                                        color: primaryTeal, size: 20),
                                ],
                              ),
                            ),
                          ),
                          ..._staff.map((member) {
                            final isSelected = _selectedStaff == member;
                            return GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedStaff = member),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? primaryTeal.withValues(alpha: 0.08)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isSelected
                                        ? primaryTeal
                                        : Colors.grey[200]!,
                                    width: isSelected ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor:
                                          primaryTeal.withValues(alpha: 0.12),
                                      backgroundImage: member['photo_url'] !=
                                              null
                                          ? CachedNetworkImageProvider(
                                              member['photo_url'])
                                          : null,
                                      child: member['photo_url'] == null
                                          ? Text(
                                              (member['name'] as String? ??
                                                      'S')[0]
                                                  .toUpperCase(),
                                              style: TextStyle(
                                                  color: primaryTeal,
                                                  fontWeight: FontWeight.bold),
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(member['name'] ?? 'Staff',
                                              style: GoogleFonts.poppins(
                                                  fontWeight: FontWeight.w600,
                                                  color: textDark)),
                                          if (member['specialization'] != null)
                                            Text(member['specialization'],
                                                style: GoogleFonts.poppins(
                                                    fontSize: 12,
                                                    color: textGray)),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      Icon(Icons.check_circle_rounded,
                                          color: primaryTeal, size: 20),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  if (!_isLoadingStaff && _staff.length > 1)
                    const SizedBox(height: 16),
                  _buildSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                                "${!_isLoadingStaff && _staff.length > 1 ? '3' : '2'}. Date & Time",
                                style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: textDark)),
                            TextButton.icon(
                              onPressed: _pickDate,
                              icon: Icon(Icons.calendar_today,
                                  size: 14, color: primaryTeal),
                              label: Text(
                                  DateFormat('EEE, MMM d')
                                      .format(_selectedDate),
                                  style: GoogleFonts.poppins(
                                      color: primaryTeal,
                                      fontWeight: FontWeight.w600)),
                            )
                          ],
                        ),
                        if (_totalDurationMinutes > 0)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 12, top: 4),
                            decoration: BoxDecoration(
                                color: primaryTeal.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.timer,
                                        color: primaryTeal, size: 18),
                                    const SizedBox(width: 8),
                                    Text("Time Required:",
                                        style: GoogleFonts.poppins(
                                            color: textDark,
                                            fontWeight: FontWeight.w600)),
                                  ],
                                ),
                                Text("$_totalDurationMinutes mins",
                                    style: GoogleFonts.poppins(
                                        color: primaryTeal,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        _isLoadingSlots
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 32),
                                child:
                                    Center(child: CircularProgressIndicator()),
                              )
                            : _buildPeriodSmartGrid(),
                        if (_selectedSlot != null && _estimatedEndTime != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 14.0),
                            child: Row(
                              children: [
                                Icon(Icons.check_circle,
                                    color: primaryTeal, size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    "Your appointment will finish at ${DateFormat('h:mm a').format(_estimatedEndTime!)}",
                                    style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        color: primaryTeal,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_isOfferValid(widget.salon)) ...[
                    _buildSectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.local_offer_outlined,
                                  color: primaryTeal, size: 20),
                              const SizedBox(width: 8),
                              Text("Offers & Coupons",
                                  style: GoogleFonts.poppins(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: textDark)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (_appliedCouponCode == null)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: accentOrange.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: accentOrange.withValues(alpha: 0.2)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "${widget.salon['offer_name'] ?? 'Special Offer'} (${(widget.salon['offer_percentage'] ?? 0)}% OFF)",
                                          style: GoogleFonts.poppins(
                                              fontWeight: FontWeight.bold,
                                              color: textDark,
                                              fontSize: 14),
                                        ),
                                        if (widget.salon['offer_description'] !=
                                            null)
                                          Text(
                                            widget.salon['offer_description'],
                                            style: GoogleFonts.poppins(
                                                fontSize: 11, color: textGray),
                                          ),
                                        const SizedBox(height: 4),
                                        Text(
                                          "Code: ${widget.salon['offer_coupon_code']}",
                                          style: GoogleFonts.poppins(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: primaryTeal),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    height: 36,
                                    child: ElevatedButton(
                                      onPressed: _isApplyingCoupon
                                          ? null
                                          : () {
                                              _couponCtrl.text = widget.salon[
                                                      'offer_coupon_code'] ??
                                                  '';
                                              _applyCouponCode();
                                            },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: primaryTeal,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 16),
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(8)),
                                        elevation: 0,
                                      ),
                                      child: _isApplyingCoupon
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                  color: Colors.white,
                                                  strokeWidth: 2))
                                          : Text("APPLY",
                                              style: GoogleFonts.poppins(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold)),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Colors.green.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.check_circle,
                                      color: Colors.green),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text("'$_appliedCouponCode' applied",
                                            style: GoogleFonts.poppins(
                                                fontWeight: FontWeight.bold,
                                                color: Colors.green.shade700)),
                                        Text(
                                            "${widget.salon['offer_name'] ?? 'Discount'} active!",
                                            style: GoogleFonts.poppins(
                                                fontSize: 12,
                                                color: Colors.green.shade700)),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close,
                                        color: Colors.red, size: 20),
                                    onPressed: () {
                                      setState(() {
                                        _appliedCouponCode = null;
                                        _appliedDiscount = 0.0;
                                        _couponCtrl.clear();
                                      });
                                    },
                                  )
                                ],
                              ),
                            )
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (subtotal > 0)
                    _buildSectionCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Booking Summary",
                              style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: textDark)),
                          const SizedBox(height: 12),
                          ..._selectedServices.map((s) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        s['name']?.toString() ?? 'Service',
                                        style: GoogleFonts.poppins(
                                            color: textGray, fontSize: 13),
                                      ),
                                    ),
                                    Text(
                                      "₹${((s['price'] as num?)?.toDouble() ?? 0).toStringAsFixed(0)}",
                                      style: GoogleFonts.poppins(
                                          color: textDark,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                              )),
                          const Divider(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Service Amount",
                                  style: GoogleFonts.poppins(
                                      color: textGray, fontSize: 14)),
                              Text("₹${subtotal.toStringAsFixed(2)}",
                                  style: GoogleFonts.poppins(
                                      color: textDark,
                                      fontWeight: FontWeight.w500))
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (effectiveDiscount > 0) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: Colors.green.withValues(alpha: 0.1)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                            "${widget.salon['offer_name'] ?? 'Coupon Discount'} (${_offerPercentage.toStringAsFixed(0)}%)",
                                            style: GoogleFonts.poppins(
                                                color: Colors.green.shade700,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13)),
                                      ),
                                      Text(
                                          "-₹${effectiveDiscount.toStringAsFixed(2)}",
                                          style: GoogleFonts.poppins(
                                              color: Colors.green.shade700,
                                              fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                  if (widget.salon['offer_description'] != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4.0),
                                      child: Text(
                                        widget.salon['offer_description'],
                                        style: GoogleFonts.poppins(
                                            fontSize: 11,
                                            color: Colors.green.shade600,
                                            fontStyle: FontStyle.italic),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Amount Payable to Salon",
                                  style: GoogleFonts.poppins(
                                      color: textDark,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600)),
                              Text(
                                  "₹${breakdown.amountPayableToSalon.toStringAsFixed(2)}",
                                  style: GoogleFonts.poppins(
                                      color: textDark,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  breakdown.platformChargeCity != null &&
                                          breakdown.platformChargeCity!
                                              .isNotEmpty
                                      ? "Platform Booking Charge (${breakdown.platformChargeCity})"
                                      : "Platform Booking Charge",
                                  style: GoogleFonts.poppins(
                                      color: textGray, fontSize: 14),
                                ),
                              ),
                              Text(
                                  "₹${breakdown.platformBookingCharge.toStringAsFixed(2)}",
                                  style: GoogleFonts.poppins(
                                      color: textDark,
                                      fontWeight: FontWeight.w500))
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Pay Now (Platform Fee)",
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      color: primaryTeal)),
                              Text(
                                  "₹${breakdown.platformBookingCharge.toStringAsFixed(2)}",
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 17,
                                      color: primaryTeal)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Pay at Salon (After Service)",
                                  style: GoogleFonts.poppins(
                                      color: textGray, fontSize: 13)),
                              Text(
                                  "₹${breakdown.amountPayableToSalon.toStringAsFixed(2)}",
                                  style: GoogleFonts.poppins(
                                      color: textDark,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                            ],
                          ),
                          const Divider(height: 20, thickness: 1),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Combined Booking Value",
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: textDark)),
                              Text(
                                  "₹${breakdown.totalBookingAmount.toStringAsFixed(2)}",
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: textDark)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: primaryTeal.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              "You pay ₹${breakdown.platformBookingCharge.toStringAsFixed(0)} now to lock your slot, and ₹${breakdown.amountPayableToSalon.toStringAsFixed(0)} directly at the salon.",
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: primaryTeal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Text("Payment Options",
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textDark)),
                  const SizedBox(height: 12),
                  _buildPaymentTile(
                    id: 'razorpay',
                    title: 'Pay Online (UPI / Card / NetBanking)',
                    icon: Icons.credit_card_rounded,
                    isPreferred: true,
                  ),
                  const SizedBox(height: 16),
                  _buildSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.gavel_rounded,
                                color: primaryTeal, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text("Before You Pay – Please Read",
                                  style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: textDark)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "You are paying a Trimso platform fee of ₹${breakdown.platformBookingCharge.toStringAsFixed(2)} for booking facilitation. Applicable GST, if any, is shown separately before payment.",
                          style: GoogleFonts.poppins(
                              fontSize: 12.2,
                              fontWeight: FontWeight.w500,
                              color: textDark,
                              height: 1.5),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "• This fee is charged by Trimso and is separate from the salon's service charges.\n"
                          "• Payment for salon services must be made directly to the salon.\n"
                          "• Your appointment is subject to salon availability and confirmation.\n"
                          "• The Trimso platform fee is generally non-refundable after successful booking confirmation, except for an unconfirmed booking, duplicate payment, salon cancellation, or where required by law.\n"
                          "• The salon is independently responsible for service quality, pricing, hygiene and applicable taxes on its services.\n"
                          "• Trimso facilitates appointment booking and does not directly provide salon services.\n"
                          "• Rescheduling is allowed 1 time per booking when more than 5 hours remain before your appointment.",
                          style: GoogleFonts.poppins(
                              fontSize: 11.8, color: textGray, height: 1.5),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          "By proceeding, you confirm that you have checked your appointment details and agree to the Booking Terms & Conditions and Privacy Policy.",
                          style: GoogleFonts.poppins(
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              color: textDark,
                              height: 1.45),
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const TermsAndConditionsPage(),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  "Read Full Terms & Conditions",
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: primaryTeal,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(Icons.open_in_new_rounded,
                                    size: 14, color: primaryTeal),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
          _buildBottomPayBar(breakdown),
        ],
      ),
    );
  }

  Widget _buildSectionCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }

  List<DateTime> _periodSlots(int startH, int endH) {
    final List<DateTime> slots = [];
    DateTime cur = DateTime(
        _selectedDate.year, _selectedDate.month, _selectedDate.day, startH, 0);
    final DateTime end = DateTime(
        _selectedDate.year, _selectedDate.month, _selectedDate.day, endH, 0);
    while (cur.isBefore(end)) {
      slots.add(cur);
      cur = cur.add(const Duration(minutes: 30));
    }
    return slots;
  }

  int _maxCapacity() {
    if (_selectedStaff != null) return 1;
    return _staff.isEmpty ? 1 : _staff.length;
  }

  Widget _buildPeriodSmartGrid() {
    const Color amberBg = Color(0xFFFAEEDA);
    const Color amberText = Color(0xFFB45309);

    final periods = [
      {'label': 'Morning', 'icon': '🌅', 'start': 9, 'end': 12},
      {'label': 'Afternoon', 'icon': '☀️', 'start': 12, 'end': 16},
      {'label': 'Evening', 'icon': '🌆', 'start': 16, 'end': 20},
    ];

    final currentPeriod = periods[_selectedPeriod];
    final slots = _periodSlots(
      currentPeriod['start'] as int,
      currentPeriod['end'] as int,
    );

    final openingStart = DateTime(_selectedDate.year, _selectedDate.month,
        _selectedDate.day, _startHour, 0);
    final openingEnd = DateTime(_selectedDate.year, _selectedDate.month,
        _selectedDate.day, _endHour, 0);

    final filteredSlots = slots.where((s) {
      return !s.isBefore(openingStart) && s.isBefore(openingEnd);
    }).toList();

    final int maxCap = _maxCapacity();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(
          children: List.generate(periods.length, (i) {
            final isActive = _selectedPeriod == i;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _selectedPeriod = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: EdgeInsets.only(
                    right: i < periods.length - 1 ? 8 : 0,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: isActive ? primaryTeal : Colors.transparent,
                    borderRadius: BorderRadius.circular(50),
                    border: Border.all(
                      color: isActive ? primaryTeal : Colors.grey[300]!,
                      width: 1.2,
                    ),
                  ),
                  child: Text(
                    '${periods[i]['icon']}  ${periods[i]['label']}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? Colors.white : textGray,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 14),
        if (_totalDurationMinutes == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Select a service to see available slots.',
              style: GoogleFonts.poppins(color: textGray, fontSize: 13),
            ),
          )
        else if (filteredSlots.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No slots available in this period.',
              style: GoogleFonts.poppins(color: textGray, fontSize: 13),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 2.4,
            ),
            itemCount: filteredSlots.length,
            itemBuilder: (context, index) {
              final slot = filteredSlots[index];
              final bool isStaffSelected = _selectedStaff != null;
              final staffId = _selectedStaff?['id'];

              final bool isBusyForSelectedStaff = isStaffSelected
                  ? _isBarberBusyAt(
                      staffId,
                      slot,
                      slot.add(Duration(
                          minutes: _totalDurationMinutes > 0
                              ? _totalDurationMinutes
                              : 30)))
                  : false;

              final count = _getOccupiedBarberCountAt(slot);
              final isFullyBooked = isStaffSelected
                  ? isBusyForSelectedStaff
                  : (count >= maxCap);
              final isBusy = !isStaffSelected &&
                  !isFullyBooked &&
                  count == maxCap - 1 &&
                  maxCap > 1;
              final isPast = slot.isBefore(DateTime.now());
              final cantBook = isPast ||
                  isFullyBooked ||
                  !_canBookAt(slot, _totalDurationMinutes);
              final isSelected = _selectedSlot == slot;

              Color bgColor;
              Color borderColor;
              Color timeColor;
              Color statusColor;
              String statusText;
              double opacity = 1.0;

              if (isSelected) {
                bgColor = primaryTeal;
                borderColor = primaryTeal;
                timeColor = Colors.white;
                statusColor = Colors.white.withValues(alpha: 0.85);
                statusText = 'Selected';
              } else if (isFullyBooked || isPast) {
                bgColor = Colors.grey[100]!;
                borderColor = Colors.grey[200]!;
                timeColor = Colors.grey[400]!;
                statusColor = Colors.grey[400]!;
                statusText = isPast ? 'Past' : 'Fully Booked';
                opacity = 0.5;
              } else if (isBusy) {
                bgColor = amberBg;
                borderColor = const Color(0xFFF59E0B).withValues(alpha: 0.4);
                timeColor = amberText;
                statusColor = amberText;
                statusText = '${maxCap - count} left';
              } else {
                bgColor = Colors.white;
                borderColor = Colors.grey[200]!;
                timeColor = textDark;
                statusColor = Colors.green[600]!;
                statusText = 'Available';
              }

              return Opacity(
                opacity: opacity,
                child: GestureDetector(
                  onTap: cantBook
                      ? null
                      : () {
                          setState(() {
                            if (_selectedSlot == slot) {
                              _selectedSlot = null;
                              _estimatedEndTime = null;
                            } else {
                              _selectedSlot = slot;
                              _estimatedEndTime = slot.add(
                                  Duration(minutes: _totalDurationMinutes));
                            }
                          });
                        },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? primaryTeal : borderColor,
                        width: isSelected ? 2 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: primaryTeal.withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              )
                            ]
                          : [],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('h:mm a').format(slot),
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: timeColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusText,
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            color: statusColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildPaymentTile(
      {required String id,
      required String title,
      required IconData icon,
      bool isPreferred = false}) {
    final isSelected = _selectedPaymentMethod == id;
    return GestureDetector(
      onTap: () => setState(() => _selectedPaymentMethod = id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: isSelected
              ? Border.all(color: primaryTeal, width: 1.5)
              : Border.all(color: Colors.transparent),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4)),
          ],
        ),
        child: Row(
          children: [
            Icon(icon, color: textDark, size: 28),
            const SizedBox(width: 16),
            Expanded(
                child: Text(title,
                    style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: textDark))),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: isSelected ? primaryTeal : Colors.grey[300]!,
                    width: 2),
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, color: primaryTeal)))
                  : null,
            )
          ],
        ),
      ),
    );
  }

  Widget _buildBottomPayBar(BookingPriceBreakdown breakdown) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 20,
              offset: const Offset(0, -5))
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.payment_rounded, size: 14, color: textGray),
                      const SizedBox(width: 4),
                      Text("PAY USING",
                          style: GoogleFonts.poppins(
                              fontSize: 10,
                              color: textGray,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    "Online Payment",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: textDark),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: _isProcessingPayment
                  ? null
                  : () => _processCheckout(breakdown),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryTeal,
                padding: const EdgeInsets.symmetric(
                    horizontal: 18, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
              child: _isProcessingPayment
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        "Pay ₹${breakdown.platformBookingCharge.toStringAsFixed(0)} Now",
                        style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
