import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'barber_shop_details_page.dart';
import 'owner_home_page.dart';

class BarberDashboardPage extends StatefulWidget {
  const BarberDashboardPage({super.key});

  @override
  State<BarberDashboardPage> createState() => _BarberDashboardPageState();
}

class _BarberDashboardPageState extends State<BarberDashboardPage> {
  static const Color accentOrange = Color(0xFF147D73);
  static const Color bgLight = Color(0xFFF8FAFC);
  static const Color cardBg = Colors.white;
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);
  static const Color borderLight = Color(0xFFE2E8F0);

  Map<String, dynamic>? _shopData;
  List<Map<String, dynamic>> _allShops = [];
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _staff = [];
  List<Map<String, dynamic>> _bookings = [];
  bool _isShopOpen = true;
  bool _isLoading = true;

  double _totalRevenue = 0.0;
  int _todayBookingsCount = 0;
  int _totalBookingsCount = 0;

  bool _isOfferActive = false;
  DateTime? _offerValidUntil;

  final TextEditingController _offerNameCtrl = TextEditingController();
  final TextEditingController _offerPercentCtrl = TextEditingController();
  final TextEditingController _offerDescCtrl = TextEditingController();
  final TextEditingController _offerCodeCtrl = TextEditingController();
  final TextEditingController _offerTncCtrl = TextEditingController();
  final TextEditingController _offerMinAmountCtrl = TextEditingController();

  final TextEditingController _recruitmentCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadShopData();
  }

  String _getFirstImage(dynamic imageUrls) {
    if (imageUrls != null && imageUrls is List && imageUrls.isNotEmpty) {
      return imageUrls[0].toString();
    }
    return '';
  }

  Future<void> _loadShopData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final shopsResponse = await Supabase.instance.client
          .from('barber_shops')
          .select()
          .eq('owner_id', userId)
          .order('created_at');

      final List<Map<String, dynamic>> shops =
          List<Map<String, dynamic>>.from(shopsResponse);

      if (shops.isEmpty) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final int? currentShopId = _shopData?['id'];
      final Map<String, dynamic> shopResponse = currentShopId != null
          ? shops.firstWhere((s) => s['id'] == currentShopId,
              orElse: () => shops.first)
          : shops.first;

      _allShops = shops;

      final servicesResponse = await Supabase.instance.client
          .from('services')
          .select()
          .eq('salon_id', shopResponse['id']);

      final staffResponse = await Supabase.instance.client
          .from('staff')
          .select()
          .eq('salon_id', shopResponse['id']);

      if (mounted) {
        setState(() {
          _shopData = shopResponse;
          _services = List<Map<String, dynamic>>.from(servicesResponse);
          _staff = List<Map<String, dynamic>>.from(staffResponse);
          _isShopOpen = shopResponse['is_open'] ?? true;

          _isOfferActive = shopResponse['offer_is_active'] ?? false;
          _offerNameCtrl.text = shopResponse['offer_name'] ?? '';
          _offerPercentCtrl.text =
              shopResponse['offer_percentage']?.toString() ?? '';
          _offerDescCtrl.text = shopResponse['offer_description'] ?? '';
          _offerCodeCtrl.text = shopResponse['offer_coupon_code'] ?? '';
          _offerTncCtrl.text = shopResponse['offer_t_and_c'] ?? '';

          final minAmt = shopResponse['offer_min_amount'];
          if (minAmt != null) {
            _offerMinAmountCtrl.text = (minAmt as num).toInt() == minAmt
                ? minAmt.toInt().toString()
                : minAmt.toString();
          } else {
            _offerMinAmountCtrl.text = '';
          }

          if (shopResponse['offer_valid_until'] != null) {
            _offerValidUntil =
                DateTime.parse(shopResponse['offer_valid_until']).toLocal();
          } else {
            _offerValidUntil = null;
          }

          _recruitmentCtrl.text = shopResponse['recruitment_message'] ?? '';
          _isLoading = false;
        });
        _loadBookings();
        _loadRevenueStats(shopResponse['id']);
      }
    } catch (e) {
      debugPrint("Error loading shop data: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadRevenueStats(int shopId) async {
    try {
      final response = await Supabase.instance.client
          .from('bookings')
<<<<<<< HEAD
          .select('price, amount_payable_to_salon, addons, status, booking_date')
=======
          .select('price, addons, status, booking_date')
>>>>>>> ae3954f (Save local Trimso changes)
          .eq('salon_id', shopId);

      final list = List<Map<String, dynamic>>.from(response);
      double total = 0.0;
      int todayCount = 0;
      final today = DateTime.now();

      for (var b in list) {
        final bDate = DateTime.tryParse(b['booking_date'] ?? '')?.toLocal();
        if (bDate != null &&
            bDate.year == today.year &&
            bDate.month == today.month &&
            bDate.day == today.day) {
          todayCount++;
        }
        if (b['status'] == 'completed') {
<<<<<<< HEAD
          total += ((b['amount_payable_to_salon'] ?? b['price']) as num?)?.toDouble() ?? 0.0;
=======
          total += (b['price'] as num?)?.toDouble() ?? 0.0;
>>>>>>> ae3954f (Save local Trimso changes)
          final addons = b['addons'] as List<dynamic>? ?? [];
          for (var addon in addons) {
            if (addon['status'] == 'accepted') {
              total += (addon['price'] as num?)?.toDouble() ?? 0.0;
            }
          }
        }
      }

      if (mounted) {
        setState(() {
          _totalRevenue = total;
          _todayBookingsCount = todayCount;
          _totalBookingsCount = list.length;
        });
      }
    } catch (e) {
      debugPrint('Revenue stats error: $e');
    }
  }

  Future<void> _loadBookings() async {
    if (_shopData == null) return;
    try {
      final response = await Supabase.instance.client
          .from('bookings')
          .select('*, profiles(full_name)')
          .eq('salon_id', _shopData!['id'])
          .order('booking_date', ascending: false)
          .limit(50);
      if (mounted) {
        setState(() {
          _bookings = List<Map<String, dynamic>>.from(response);
        });
      }
    } catch (e) {
      debugPrint('Error loading bookings: $e');
    }
  }

  Future<void> _toggleShopStatus(bool value) async {
    if (_shopData == null) return;
    await Supabase.instance.client
        .from('barber_shops')
        .update({'is_open': value}).eq('id', _shopData!['id']);
    setState(() => _isShopOpen = value);
  }

  void _generateCouponCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    final code = String.fromCharCodes(Iterable.generate(
      6,
      (_) => chars.codeUnitAt(random.nextInt(chars.length)),
    ));
    setState(() {
      _offerCodeCtrl.text = 'SAVE$code';
    });
  }

  Future<void> _pickExpiryDate() async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate:
          _offerValidUntil ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: accentOrange),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate != null) {
      final TimeOfDay? pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );

      if (pickedTime != null) {
        setState(() {
          _offerValidUntil = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
      }
    }
  }

  Future<void> _updateOffer() async {
    if (_shopData == null) return;

    final String name = _offerNameCtrl.text.trim();
    final String percentStr = _offerPercentCtrl.text.trim();
    final String desc = _offerDescCtrl.text.trim();
    final String code = _offerCodeCtrl.text.trim();
    final String tnc = _offerTncCtrl.text.trim();
    final String minAmtStr = _offerMinAmountCtrl.text.trim();

    int? percent;
    if (percentStr.isNotEmpty) {
      percent = int.tryParse(percentStr);
    }

    double? minAmount;
    if (minAmtStr.isNotEmpty) {
      minAmount = double.tryParse(minAmtStr);
    }

    if (_isOfferActive) {
      if (name.isEmpty) {
        _showError("Offer Name is required to activate an offer.");
        return;
      }
      if (percent == null || percent <= 0 || percent > 100) {
        _showError("Please enter a valid percentage (1-100).");
        return;
      }
      if (code.isEmpty) {
        _showError("Coupon code is required. Tap 'Generate' to create one.");
        return;
      }
      if (_offerValidUntil == null) {
        _showError("Please set an expiry date for the offer.");
        return;
      }
      if (_offerValidUntil!.isBefore(DateTime.now())) {
        _showError("Expiry date must be in the future.");
        return;
      }
    }

    try {
      await Supabase.instance.client.from('barber_shops').update({
        'offer_is_active': _isOfferActive,
        'offer_name': name.isEmpty ? null : name,
        'offer_percentage': percent,
        'offer_description': desc.isEmpty ? null : desc,
        'offer_coupon_code': code.isEmpty ? null : code.toUpperCase(),
        'offer_t_and_c': tnc.isEmpty ? null : tnc,
        'offer_min_amount': minAmount ?? 0.0,
        'offer_valid_until': _offerValidUntil?.toUtc().toIso8601String(),
      }).eq('id', _shopData!['id']);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Special Offer updated successfully!"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint("Error updating offer: $e");
      _showError("Failed to update offer. Please try again.");
    }
  }

  void _showShopSelector() {
    if (_allShops.isEmpty) return;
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
                    ..._allShops.map((shop) {
                      final isSelected = shop['id'] == _shopData?['id'];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        leading: CircleAvatar(
                          backgroundColor: isSelected
                              ? accentOrange.withValues(alpha: 0.15)
                              : borderLight,
                          child: Text(
                            (shop['name'] as String).isNotEmpty
                                ? shop['name'][0].toUpperCase()
                                : 'S',
                            style: TextStyle(
                              color: isSelected ? accentOrange : textGray,
                            ),
                          ),
                        ),
                        title: Text(
                          shop['name'] ?? 'Shop',
                          style: GoogleFonts.poppins(
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.w500,
                            color: isSelected ? accentOrange : textDark,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          if (!isSelected) {
                            setState(() {
                              _shopData = shop;
                            });
                            _loadShopData();
                          }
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
                        ).then((_) => _loadShopData());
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

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  Future<void> _updateRecruitment() async {
    if (_shopData == null) return;
    await Supabase.instance.client
        .from('barber_shops')
        .update({'recruitment_message': _recruitmentCtrl.text.trim()}).eq(
            'id', _shopData!['id']);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Recruitment message updated!"),
          backgroundColor: accentOrange,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: GestureDetector(
          onTap: _showShopSelector,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _shopData?['name'] ?? "Dashboard",
                  style: GoogleFonts.poppins(
                    color: textDark,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_allShops.length > 1) ...[
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    color: accentOrange, size: 24),
              ],
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_rounded, color: accentOrange),
            onPressed: () {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const OwnerHomePage()),
                (route) => false,
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: textGray),
            onPressed: () {
              final int? shopId = _shopData?['id'];
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BarberShopDetailsPage(shopId: shopId),
                ),
              ).then((_) => _loadShopData());
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: SpinKitPulsingGrid(color: accentOrange, size: 50.0))
          : _shopData == null
              ? _buildNoShopView()
              : RefreshIndicator(
                  color: accentOrange,
                  onRefresh: _loadShopData,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildShopHeaderCard(),
                        const SizedBox(height: 16),
                        _buildRevenueStatsRow(),
                        const SizedBox(height: 16),
                        _buildStatusCard(),
                        const SizedBox(height: 24),
                        _buildStructuredOfferCard(),
                        const SizedBox(height: 16),
                        _buildQuickInputCard(
                          title: "We're Hiring!",
                          hint: "e.g. Looking for experienced colourist",
                          controller: _recruitmentCtrl,
                          icon: Icons.work_outline_rounded,
                          onSave: _updateRecruitment,
                        ),
                        const SizedBox(height: 32),
                        _buildServicesSection(),
                        const SizedBox(height: 32),
                        _buildStaffSection(),
                        const SizedBox(height: 32),
                        _buildBookingHistorySection(),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildNoShopView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: accentOrange.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.storefront_rounded,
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
              "Create your barber shop profile to start managing bookings, services & team",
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
                elevation: 0,
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const BarberShopDetailsPage()),
              ).then((_) => _loadShopData()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShopHeaderCard() {
    final String imageUrl = _getFirstImage(_shopData!['image_urls']);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: SizedBox(
              height: 160,
              width: double.infinity,
              child: imageUrl.isNotEmpty
                  ? Image.network(imageUrl, fit: BoxFit.cover)
                  : Container(
                      color: borderLight,
                      child: Icon(Icons.storefront_rounded,
                          size: 60, color: textGray.withValues(alpha: 0.6)),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        _shopData!['name'] ?? 'Your Salon',
                        style: GoogleFonts.poppins(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _isShopOpen
                            ? Colors.green.withValues(alpha: 0.12)
                            : Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Text(
                        _isShopOpen ? "OPEN NOW" : "CLOSED",
                        style: GoogleFonts.poppins(
                          color:
                              _isShopOpen ? Colors.green.shade700 : Colors.red,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        size: 18, color: textGray),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _shopData!['address'] ?? "Location not set",
                        style: GoogleFonts.poppins(
                          color: textGray,
                          fontSize: 14,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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

  Widget _buildRevenueStatsRow() {
    return Row(
      children: [
        Expanded(
          child: _buildStatChip(
            label: "Today's Bookings",
            value: "$_todayBookingsCount",
            icon: Icons.calendar_today_rounded,
            color: Colors.blue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatChip(
            label: "Total Revenue",
            value: "₹${_totalRevenue.toStringAsFixed(0)}",
            icon: Icons.currency_rupee_rounded,
            color: accentOrange,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatChip(
            label: "All Bookings",
            value: "$_totalBookingsCount",
            icon: Icons.receipt_long_rounded,
            color: Colors.purple,
          ),
        ),
      ],
    );
  }

  Widget _buildStatChip({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: GoogleFonts.poppins(fontSize: 11, color: textGray),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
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
                "Accepting Bookings",
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _isShopOpen ? "Shop is visible & bookable" : "Shop is hidden",
                style: GoogleFonts.poppins(fontSize: 13, color: textGray),
              ),
            ],
          ),
          Switch.adaptive(
            value: _isShopOpen,
            activeColor: accentOrange,
            inactiveTrackColor: Colors.grey.shade300,
            onChanged: _toggleShopStatus,
          ),
        ],
      ),
    );
  }

  Widget _buildStructuredOfferCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: _isOfferActive
                ? accentOrange.withValues(alpha: 0.5)
                : borderLight,
            width: 1.5),
        boxShadow: [
          BoxShadow(
            color: accentOrange.withValues(alpha: 0.05),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accentOrange.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.local_offer_rounded,
                        color: accentOrange, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    "Special Offer",
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: textDark,
                    ),
                  ),
                ],
              ),
              Switch.adaptive(
                value: _isOfferActive,
                activeColor: accentOrange,
                inactiveTrackColor: Colors.grey.shade300,
                onChanged: (val) {
                  setState(() => _isOfferActive = val);
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: _buildInputField(
                  controller: _offerNameCtrl,
                  label: "Offer Name *",
                  hint: "e.g. Festive Combo",
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 1,
                child: _buildInputField(
                  controller: _offerPercentCtrl,
                  label: "% Off *",
                  hint: "e.g. 20",
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _buildInputField(
                  controller: _offerCodeCtrl,
                  label: "Coupon Code *",
                  hint: "e.g. SAVE20",
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: _generateCouponCode,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: Text("Generate",
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accentOrange,
                    side: const BorderSide(color: accentOrange),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Valid Until *",
                style: GoogleFonts.poppins(
                    fontSize: 13, fontWeight: FontWeight.w600, color: textGray),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: _pickExpiryDate,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: bgLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderLight),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_month_rounded,
                          color: textGray, size: 20),
                      const SizedBox(width: 12),
                      Text(
                        _offerValidUntil == null
                            ? "Select Expiry Date & Time"
                            : DateFormat('MMM d, yyyy - h:mm a')
                                .format(_offerValidUntil!),
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: _offerValidUntil == null ? textGray : textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildInputField(
            controller: _offerDescCtrl,
            label: "Description (Optional)",
            hint: "e.g. Valid on Haircut + Beard trim",
            maxLines: 2,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: _buildInputField(
                  controller: _offerTncCtrl,
                  label: "Terms & Conditions",
                  hint: "e.g. One per user.",
                  maxLines: 2,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _buildInputField(
                  controller: _offerMinAmountCtrl,
                  label: "Min Spend (₹)",
                  hint: "e.g. 500",
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _updateOffer,
              child: Text(
                "Save & Update Offer",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
              fontSize: 13, fontWeight: FontWeight.w600, color: textGray),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: bgLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderLight),
          ),
          child: TextField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: keyboardType,
            style: GoogleFonts.poppins(fontSize: 14, color: textDark),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: GoogleFonts.poppins(
                  color: textGray.withValues(alpha: 0.6), fontSize: 13),
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickInputCard({
    required String title,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    required VoidCallback onSave,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: textDark,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: bgLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderLight),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    style: GoogleFonts.poppins(fontSize: 15, color: textDark),
                    decoration: InputDecoration(
                      hintText: hint,
                      hintStyle: GoogleFonts.poppins(color: textGray),
                      prefixIcon: Icon(icon, color: accentOrange, size: 22),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.check_circle_rounded,
                      color: accentOrange, size: 28),
                  onPressed: onSave,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServicesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Services",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            GestureDetector(
              onTap: () => _showServiceDialog(),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentOrange.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_rounded,
                    color: accentOrange, size: 24),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_services.isEmpty)
          _buildEmptyState("No services added yet", Icons.content_cut_rounded)
        else
          ..._services.map((service) => _buildServiceItem(service)),
      ],
    );
  }

  void _showServiceDialog({Map<String, dynamic>? serviceToEdit}) {
    final bool isEdit = serviceToEdit != null;

    final nameCtrl =
        TextEditingController(text: isEdit ? serviceToEdit['name'] : '');
    final priceCtrl = TextEditingController(
        text: isEdit ? serviceToEdit['price'].toString() : '');

    List<int> selectedStaffIds =
        isEdit ? List<int>.from(serviceToEdit['staff_ids'] ?? []) : [];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (context, setState) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            isEdit ? "Edit Service" : "Add New Service",
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700, color: textDark),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: "Service Name",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: "Price (₹)",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  "Assign Staff (Select multiple)",
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: textGray),
                ),
                const SizedBox(height: 8),
                _staff.isEmpty
                    ? Text("No staff added yet.",
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: Colors.red))
                    : Wrap(
                        spacing: 8.0,
                        runSpacing: 4.0,
                        children: _staff.map((member) {
                          final int memberId = member['id'] as int;
                          final bool isSelected =
                              selectedStaffIds.contains(memberId);

                          return FilterChip(
                            label: Text(
                              member['name'] ?? 'Unknown',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: isSelected ? Colors.white : textDark,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: accentOrange,
                            checkmarkColor: Colors.white,
                            backgroundColor: bgLight,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(
                                  color:
                                      isSelected ? accentOrange : borderLight),
                            ),
                            onSelected: (bool selected) {
                              setState(() {
                                if (selected) {
                                  selectedStaffIds.add(memberId);
                                } else {
                                  selectedStaffIds.remove(memberId);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                const SizedBox(height: 8),
                Text(
                  "Leave all unselected to assign to 'Anyone'",
                  style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: textGray,
                      fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel", style: TextStyle(color: textGray)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentOrange,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty ||
                    priceCtrl.text.trim().isEmpty) {
                  return;
                }

                final serviceData = {
                  'salon_id': _shopData!['id'],
                  'name': nameCtrl.text.trim(),
                  'price': double.tryParse(priceCtrl.text) ?? 0,
                  'staff_ids': selectedStaffIds,
                };

                try {
                  if (isEdit) {
                    await Supabase.instance.client
                        .from('services')
                        .update(serviceData)
                        .eq('id', serviceToEdit['id']);
                  } else {
                    await Supabase.instance.client
                        .from('services')
                        .insert(serviceData);
                  }

                  Navigator.pop(ctx);
                  _loadShopData();
                } catch (e) {
                  debugPrint("Service save error: $e");
                }
              },
              child: Text(isEdit ? "Update" : "Add Service",
                  style: const TextStyle(color: Colors.white)),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildServiceItem(Map<String, dynamic> service) {
    List<dynamic> staffIds = service['staff_ids'] ?? [];
    String assignedNames = "Anyone";

    if (staffIds.isNotEmpty) {
      final assignedStaff =
          _staff.where((s) => staffIds.contains(s['id'])).toList();
      if (assignedStaff.isNotEmpty) {
        assignedNames = assignedStaff.map((s) => s['name']).join(', ');
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderLight),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accentOrange.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.content_cut_rounded,
                color: accentOrange, size: 22),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service['name'] ?? 'Unnamed Service',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.people_outline_rounded,
                        size: 14, color: accentOrange),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        assignedNames,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: textGray,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text(
            "₹${service['price']?.toStringAsFixed(0) ?? '—'}",
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: accentOrange,
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.edit_outlined,
                    color: Colors.blueAccent, size: 22),
                onPressed: () => _showServiceDialog(serviceToEdit: service),
              ),
              IconButton(
                icon: Icon(Icons.delete_outline_rounded,
                    color: Colors.red.shade400, size: 22),
                onPressed: () => _deleteService(service['id']),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStaffSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Team Members",
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            GestureDetector(
              onTap: () => _showStaffDialog(),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentOrange.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.add_rounded,
                    color: accentOrange, size: 24),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_staff.isEmpty)
          _buildEmptyState("No staff added yet", Icons.people_alt_rounded)
        else
          ..._staff.map((member) => _buildStaffItem(member)),
      ],
    );
  }

  Widget _buildStaffItem(Map<String, dynamic> member) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderLight),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: accentOrange.withValues(alpha: 0.15),
            child: Text(
              (member['name'] as String?)?.substring(0, 1).toUpperCase() ?? '?',
              style: GoogleFonts.poppins(
                color: accentOrange,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member['name'] ?? 'Unknown',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: textDark,
                  ),
                ),
                if (member['specialty']?.isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Text(
                    member['specialty'],
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: textGray,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.edit_outlined,
                    color: Colors.blueAccent, size: 22),
                onPressed: () => _showStaffDialog(staffToEdit: member),
              ),
              IconButton(
                icon: Icon(Icons.delete_outline_rounded,
                    color: Colors.red.shade400, size: 22),
                onPressed: () => _deleteStaff(member['id']),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Icon(icon, size: 48, color: textGray.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(
              message,
              style: GoogleFonts.poppins(
                color: textGray,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showStaffDialog({Map<String, dynamic>? staffToEdit}) {
    final bool isEdit = staffToEdit != null;

    final nameCtrl =
        TextEditingController(text: isEdit ? staffToEdit['name'] : '');
    final phoneCtrl =
        TextEditingController(text: isEdit ? (staffToEdit['phone'] ?? '') : '');
    final specialtyCtrl = TextEditingController(
        text: isEdit ? (staffToEdit['specialty'] ?? '') : '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isEdit ? "Edit Team Member" : "Add Team Member",
          style:
              GoogleFonts.poppins(fontWeight: FontWeight.w700, color: textDark),
        ),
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
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: "Phone (optional)",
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
            child: const Text("Cancel", style: TextStyle(color: textGray)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentOrange,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;

              final staffData = {
                'salon_id': _shopData!['id'],
                'name': nameCtrl.text.trim(),
                'phone': phoneCtrl.text.trim().isEmpty
                    ? null
                    : phoneCtrl.text.trim(),
                'specialty': specialtyCtrl.text.trim().isEmpty
                    ? null
                    : specialtyCtrl.text.trim(),
              };

              try {
                if (isEdit) {
                  await Supabase.instance.client
                      .from('staff')
                      .update(staffData)
                      .eq('id', staffToEdit['id']);
                } else {
                  await Supabase.instance.client
                      .from('staff')
                      .insert(staffData);
                }

                Navigator.pop(ctx);
                _loadShopData();
              } catch (e) {
                debugPrint("Staff save error: $e");
              }
            },
            child: Text(isEdit ? "Update" : "Add Member",
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteService(int id) async {
    await Supabase.instance.client.from('services').delete().eq('id', id);
    _loadShopData();
  }

  Future<void> _deleteStaff(int id) async {
    await Supabase.instance.client.from('staff').delete().eq('id', id);
    _loadShopData();
  }

  Widget _buildBookingHistorySection() {
    final preview = _bookings.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Booking History',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
            if (_bookings.isNotEmpty)
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BookingHistoryPage(
                      salonId: _shopData!['id'],
                      salonName: _shopData!['name'] ?? 'Salon',
                    ),
                  ),
                ),
                icon: const Icon(Icons.open_in_new_rounded,
                    size: 16, color: accentOrange),
                label: Text(
                  'View All',
                  style: GoogleFonts.poppins(
                    color: accentOrange,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (_bookings.isEmpty)
          _buildEmptyState('No bookings yet', Icons.calendar_today_rounded)
        else
          ...preview.map((b) => _buildBookingCard(b)),
        if (_bookings.length > 5)
          Center(
            child: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BookingHistoryPage(
                    salonId: _shopData!['id'],
                    salonName: _shopData!['name'] ?? 'Salon',
                  ),
                ),
              ),
              child: Text(
                'See all ${_bookings.length} bookings →',
                style: GoogleFonts.poppins(
                  color: accentOrange,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBookingCard(Map<String, dynamic> booking) {
    final customerName =
        (booking['profiles'] as Map?)?['full_name'] ?? 'Unknown Customer';
    final rawDate = booking['booking_date'];
    DateTime? dt;
    if (rawDate != null) dt = DateTime.tryParse(rawDate.toString())?.toLocal();

    final dateStr = dt != null ? DateFormat('EEE, MMM d').format(dt) : '—';
    final timeStr = dt != null ? DateFormat('h:mm a').format(dt) : '—';
    final service = booking['service_name'] ?? 'Service';
<<<<<<< HEAD
    final salonPayable = (booking['amount_payable_to_salon'] ?? booking['price']) as num?;
    final serviceAmount = booking['service_amount'] as num?;
    final couponDiscount = (booking['coupon_discount'] as num?)?.toDouble() ?? 0.0;
    final platformCharge = (booking['platform_booking_charge'] as num?)?.toDouble();
=======
    final price = booking['price'];
>>>>>>> ae3954f (Save local Trimso changes)
    final status = (booking['status'] ?? 'pending').toString().toLowerCase();

    Color statusColor;
    Color statusBg;
    IconData statusIcon;
    switch (status) {
      case 'confirmed':
      case 'accepted':
        statusColor = Colors.green.shade700;
        statusBg = Colors.green.withValues(alpha: 0.1);
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'cancelled':
      case 'rejected':
        statusColor = Colors.red.shade600;
        statusBg = Colors.red.withValues(alpha: 0.1);
        statusIcon = Icons.cancel_rounded;
        break;
      case 'completed':
        statusColor = const Color(0xFF147D73);
        statusBg = const Color(0xFF147D73).withValues(alpha: 0.1);
        statusIcon = Icons.done_all_rounded;
        break;
      default:
        statusColor = Colors.orange.shade700;
        statusBg = Colors.orange.withValues(alpha: 0.1);
        statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: accentOrange.withValues(alpha: 0.12),
            child: Text(
              customerName.isNotEmpty ? customerName[0].toUpperCase() : '?',
              style: GoogleFonts.poppins(
                color: accentOrange,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customerName,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: textDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  service,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: textGray,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.calendar_today_rounded,
                        size: 13, color: textGray),
                    const SizedBox(width: 4),
                    Text(
                      dateStr,
                      style: GoogleFonts.poppins(fontSize: 12, color: textGray),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.access_time_rounded,
                        size: 13, color: textGray),
                    const SizedBox(width: 4),
                    Text(
                      timeStr,
                      style: GoogleFonts.poppins(fontSize: 12, color: textGray),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
<<<<<<< HEAD
              if (salonPayable != null)
                Text(
                  '₹${salonPayable.toStringAsFixed(0)}',
=======
              if (price != null)
                Text(
                  '₹${(price as num).toStringAsFixed(0)}',
>>>>>>> ae3954f (Save local Trimso changes)
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: textDark,
                  ),
                ),
<<<<<<< HEAD
              if (serviceAmount != null || couponDiscount > 0 || platformCharge != null)
                Text(
                  [
                    if (serviceAmount != null) 'Svc ₹${serviceAmount.toStringAsFixed(0)}',
                    if (couponDiscount > 0) '-₹${couponDiscount.toStringAsFixed(0)}',
                    if (platformCharge != null) 'Plat ₹${platformCharge.toStringAsFixed(0)}',
                  ].join(' • '),
                  style: GoogleFonts.poppins(fontSize: 10, color: textGray),
                ),
=======
>>>>>>> ae3954f (Save local Trimso changes)
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 12, color: statusColor),
                    const SizedBox(width: 4),
                    Text(
                      status[0].toUpperCase() + status.substring(1),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _offerNameCtrl.dispose();
    _offerPercentCtrl.dispose();
    _offerDescCtrl.dispose();
    _offerCodeCtrl.dispose();
    _offerTncCtrl.dispose();
    _offerMinAmountCtrl.dispose();
    _recruitmentCtrl.dispose();
    super.dispose();
  }
}

class BookingHistoryPage extends StatefulWidget {
  final int salonId;
  final String salonName;
  const BookingHistoryPage(
      {super.key, required this.salonId, required this.salonName});

  @override
  State<BookingHistoryPage> createState() => _BookingHistoryPageState();
}

class _BookingHistoryPageState extends State<BookingHistoryPage>
    with SingleTickerProviderStateMixin {
  static const Color primaryTeal = Color(0xFF147D73);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);
  static const Color bgLight = Color(0xFFF8FAFC);

  late TabController _tabController;
  List<Map<String, dynamic>> _all = [];
  bool _isLoading = true;

  final List<String> _tabs = [
    'All',
    'Pending',
    'Confirmed',
    'Completed',
    'Cancelled'
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _fetchAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    setState(() => _isLoading = true);
    try {
      final response = await Supabase.instance.client
          .from('bookings')
          .select('*, profiles(full_name)')
          .eq('salon_id', widget.salonId)
          .order('booking_date', ascending: false);
      if (mounted) {
        setState(() {
          _all = List<Map<String, dynamic>>.from(response);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> _filtered(String tab) {
    if (tab == 'All') return _all;
    final t = tab.toLowerCase();
    return _all
        .where((b) => (b['status'] ?? '').toString().toLowerCase() == t)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: const BackButton(color: textDark),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Booking History',
              style: GoogleFonts.poppins(
                  color: textDark, fontWeight: FontWeight.w700, fontSize: 18),
            ),
            Text(
              widget.salonName,
              style: GoogleFonts.poppins(color: textGray, fontSize: 12),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: primaryTeal,
          unselectedLabelColor: textGray,
          indicatorColor: primaryTeal,
          indicatorWeight: 3,
          labelStyle:
              GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
          unselectedLabelStyle: GoogleFonts.poppins(fontSize: 13),
          tabAlignment: TabAlignment.start,
          tabs: _tabs.map((t) => Tab(text: t)).toList(),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0))
          : RefreshIndicator(
              color: primaryTeal,
              onRefresh: _fetchAll,
              child: TabBarView(
                controller: _tabController,
                children:
                    _tabs.map((tab) => _buildList(_filtered(tab))).toList(),
              ),
            ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_busy_rounded,
                size: 64, color: textGray.withValues(alpha: 0.4)),
            const SizedBox(height: 16),
            Text(
              'No bookings found',
              style: GoogleFonts.poppins(color: textGray, fontSize: 16),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _buildDetailCard(items[index]),
    );
  }

  Widget _buildDetailCard(Map<String, dynamic> booking) {
    final customerName =
        (booking['profiles'] as Map?)?['full_name'] ?? 'Unknown Customer';
    final rawDate = booking['booking_date'];
    DateTime? dt;
    if (rawDate != null) dt = DateTime.tryParse(rawDate.toString())?.toLocal();

    final dateStr =
        dt != null ? DateFormat('EEEE, MMMM d, yyyy').format(dt) : '—';
    final timeStr = dt != null ? DateFormat('h:mm a').format(dt) : '—';
    final service = booking['service_name'] ?? 'Service';
<<<<<<< HEAD
    final salonPayable = (booking['amount_payable_to_salon'] ?? booking['price']) as num?;
    final serviceAmount = booking['service_amount'] as num?;
    final couponDiscount = (booking['coupon_discount'] as num?)?.toDouble() ?? 0.0;
    final platformCharge = (booking['platform_booking_charge'] as num?)?.toDouble();
=======
    final price = booking['price'];
>>>>>>> ae3954f (Save local Trimso changes)
    final status = (booking['status'] ?? 'pending').toString().toLowerCase();
    final paymentStatus = (booking['payment_status'] ?? '—').toString();

    Color statusColor;
    Color statusBg;
    IconData statusIcon;
    switch (status) {
      case 'confirmed':
      case 'accepted':
        statusColor = Colors.green.shade700;
        statusBg = Colors.green.withValues(alpha: 0.1);
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'cancelled':
      case 'rejected':
        statusColor = Colors.red.shade600;
        statusBg = Colors.red.withValues(alpha: 0.1);
        statusIcon = Icons.cancel_rounded;
        break;
      case 'completed':
        statusColor = primaryTeal;
        statusBg = primaryTeal.withValues(alpha: 0.1);
        statusIcon = Icons.done_all_rounded;
        break;
      default:
        statusColor = Colors.orange.shade700;
        statusBg = Colors.orange.withValues(alpha: 0.1);
        statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: primaryTeal.withValues(alpha: 0.12),
                  child: Text(
                    customerName.isNotEmpty
                        ? customerName[0].toUpperCase()
                        : '?',
                    style: GoogleFonts.poppins(
                      color: primaryTeal,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customerName,
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: textDark,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        service,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: textGray,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 13, color: statusColor),
                      const SizedBox(width: 4),
                      Text(
                        status[0].toUpperCase() + status.substring(1),
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
<<<<<<< HEAD
            child: Column(
              children: [
                Row(
                  children: [
                    _infoChip(Icons.calendar_today_rounded, dateStr),
                    const SizedBox(width: 12),
                    _infoChip(Icons.access_time_rounded, timeStr),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (salonPayable != null)
                          Text(
                            'Collect: ₹${salonPayable.toStringAsFixed(0)}',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: primaryTeal,
                            ),
                          ),
                        Text(
                          paymentStatus == 'paid'
                              ? 'Platform Paid'
                              : 'Pay at Salon ($paymentStatus)',
                          style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                        ),
                      ],
                    ),
                  ],
                ),
                if (serviceAmount != null || platformCharge != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        if (serviceAmount != null)
                          Text(
                            'Service: ₹${serviceAmount.toStringAsFixed(0)}',
                            style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                          ),
                        if (couponDiscount > 0)
                          Text(
                            'Coupon: -₹${couponDiscount.toStringAsFixed(0)}',
                            style: GoogleFonts.poppins(fontSize: 11, color: Colors.green.shade700),
                          ),
                        if (salonPayable != null)
                          Text(
                            'Salon Payable: ₹${salonPayable.toStringAsFixed(0)}',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: textDark,
                            ),
                          ),
                        if (platformCharge != null)
                          Text(
                            'Platform Charge: ₹${platformCharge.toStringAsFixed(0)}',
                            style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                          ),
                      ],
                    ),
                  ),
                ],
=======
            child: Row(
              children: [
                _infoChip(Icons.calendar_today_rounded, dateStr),
                const SizedBox(width: 12),
                _infoChip(Icons.access_time_rounded, timeStr),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (price != null)
                      Text(
                        '₹${(price as num).toStringAsFixed(0)}',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: textDark,
                        ),
                      ),
                    Text(
                      paymentStatus,
                      style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                    ),
                  ],
                ),
>>>>>>> ae3954f (Save local Trimso changes)
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: textGray),
        const SizedBox(width: 4),
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 12, color: textGray),
        ),
      ],
    );
  }
}
