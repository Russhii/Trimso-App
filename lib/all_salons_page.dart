import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'platform_charge_service.dart';
import 'salon_details_page.dart';
import 'salon_repository.dart';

class AllSalonsPage extends StatefulWidget {
  const AllSalonsPage({super.key});

  @override
  State<AllSalonsPage> createState() => _AllSalonsPageState();
}

class _AllSalonsPageState extends State<AllSalonsPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  late Future<List<Map<String, dynamic>>> _salonsFuture;
  Timer? _debounce;
  String _activeQuery = '';

  static const Color primaryTeal = Color(0xFF147D73);
  static const Color bgLight = Color(0xFFF8FAFC);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);

  @override
  void initState() {
    super.initState();
    _salonsFuture = _fetchSalons('');
    _searchCtrl.addListener(_onSearchChanged);
  }

  void _onSearchChanged() {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final q = _searchCtrl.text.trim();
      if (mounted && q != _activeQuery) {
        _activeQuery = q;
        setState(() {
          _salonsFuture = _fetchSalons(q);
        });
      }
    });
  }

  Future<List<Map<String, dynamic>>> _fetchSalons(String query) async {
    if (query.trim().isEmpty) {
      return SalonRepository.instance.fetchSalons(search: '', limit: 50);
    }
    return SalonRepository.instance.searchSalons(search: query.trim());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: textDark, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "All Salons",
          style: GoogleFonts.poppins(
            color: textDark,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchCtrl,
                style: GoogleFonts.poppins(fontSize: 14, color: textDark),
                decoration: InputDecoration(
                  hintText: 'Search salons by name or city...',
                  hintStyle: GoogleFonts.poppins(color: textGray, fontSize: 14),
                  prefixIcon:
                      const Icon(Icons.search_rounded, color: primaryTeal),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: textGray, size: 20),
                          onPressed: () {
                            _searchCtrl.clear();
                            _activeQuery = '';
                            setState(() {
                              _salonsFuture = _fetchSalons('');
                            });
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _salonsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      "Error loading salons: ${snapshot.error}",
                      style: GoogleFonts.poppins(color: textGray),
                    ),
                  );
                }

                final salons = snapshot.data ?? [];

                if (salons.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.storefront_outlined,
                            size: 64, color: textGray.withValues(alpha: 0.5)),
                        const SizedBox(height: 16),
                        Text(
                          "No salons found.",
                          style: GoogleFonts.poppins(
                              color: textGray, fontSize: 16),
                        ),
                      ],
                    ),
                  );
                }

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: RefreshIndicator(
                      color: primaryTeal,
                      onRefresh: () async {
                        await SalonRepository.instance.clearCache();
                        setState(() {
                          _salonsFuture = _fetchSalons(_activeQuery);
                        });
                      },
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                        itemCount: salons.length,
                        separatorBuilder: (ctx, i) =>
                            const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final salon = salons[index];
                          String displayImage = '';
                          if (salon['image_urls'] is List &&
                              (salon['image_urls'] as List).isNotEmpty) {
                            displayImage =
                                (salon['image_urls'] as List)[0].toString();
                          }

                          return _ModernSalonCard(
                            salon: salon,
                            imageUrl: displayImage,
                          );
                        },
                      ),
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
}

class _ModernSalonCard extends StatelessWidget {
  final Map<String, dynamic> salon;
  final String imageUrl;

  const _ModernSalonCard({
    required this.salon,
    required this.imageUrl,
  });

  @override
  Widget build(BuildContext context) {
    final isOpen = salon['is_open'] == true;

    final double rating = (salon['rating'] as num?)?.toDouble() ?? 0.0;
    final int reviewCount = (salon['total_reviews'] as num?)?.toInt() ?? 0;
    final String reviewLabel = reviewCount == 1
        ? ' (1 review)'
        : reviewCount > 1
            ? ' ($reviewCount reviews)'
            : ' (No reviews)';

    final String cityOrArea = PlatformChargeService.extractCityFromAddress(
            salon['address']?.toString() ?? '') ??
        'Nearby';

    final String tier = () {
      final t = salon['promotion_tier']?.toString() ?? 'none';
      if (t == 'none') return 'none';
      final exp = salon['promotion_expires_at'];
      if (exp == null) return 'none';
      try {
        final expiresAt = DateTime.parse(exp.toString());
        if (expiresAt.isBefore(DateTime.now())) return 'none';
      } catch (_) {
        return 'none';
      }
      return t;
    }();

    final bool isElite = tier == 'elite';
    final bool isPremium = tier == 'premium';
    final bool isBasic = tier == 'basic';

    final Widget cardBody = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: (!isElite && !isPremium)
            ? Border.all(color: const Color(0xFFE2E8F0), width: 1)
            : null,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: 100,
                        height: 104,
                        memCacheWidth: 300,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          width: 100,
                          height: 104,
                          color: const Color(0xFFF1F5F9),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          width: 100,
                          height: 104,
                          color: const Color(0xFFF1F5F9),
                          child: const Icon(Icons.image_not_supported_outlined,
                              color: Colors.grey),
                        ),
                      )
                    : Container(
                        width: 100,
                        height: 104,
                        color: const Color(0xFFF1F5F9),
                        child: const Icon(Icons.storefront_rounded,
                            color: Colors.grey),
                      ),
                if (isElite)
                  _badge(
                    icon: Icons.workspace_premium_rounded,
                    label: "Elite Partner",
                    gradient: const [Color(0xFFD97706), Color(0xFFFBBF24)],
                  )
                else if (isPremium)
                  _badge(
                    icon: Icons.star_rounded,
                    label: "Spotlight",
                    color: const Color(0xFFF59E0B),
                  )
                else if (isBasic)
                  _badge(
                    icon: Icons.verified_rounded,
                    label: "Featured",
                    color: const Color(0xFF147D73),
                  )
                else if (rating >= 4.5 && reviewCount > 0)
                  _badge(
                    label: "Popular",
                    gradient: const [Color(0xFFF59E0B), Color(0xFFD97706)],
                  ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  salon['name']?.toString() ?? 'Unknown Salon',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1E293B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.star_rounded,
                        color: Color(0xFFF59E0B), size: 17),
                    const SizedBox(width: 4),
                    Text(
                      rating.toStringAsFixed(1),
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Text(
                      reviewLabel,
                      style: GoogleFonts.poppins(
                          color: const Color(0xFF64748B), fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        color: Color(0xFF64748B), size: 14),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        cityOrArea,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            color: const Color(0xFF64748B), fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isOpen
                            ? Colors.green.withValues(alpha: 0.1)
                            : Colors.red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        isOpen ? "Open Now" : "Closed",
                        style: GoogleFonts.poppins(
                          color: isOpen
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: isOpen
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF147D73), Color(0xFF0F5E56)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF147D73)
                                    .withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              )
                            ],
                          ),
                          child: Text(
                            "Book",
                            style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5),
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            "Closed",
                            style: GoogleFonts.poppins(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5),
                          ),
                        ),
                )
              ],
            ),
          ),
        ],
      ),
    );

    final Widget cardContainer = isElite
        ? Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFD97706),
                  Color(0xFFFBBF24),
                  Color(0xFFF59E0B),
                  Color(0xFFD97706)
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFD97706).withValues(alpha: 0.2),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                )
              ],
            ),
            child: cardBody,
          )
        : isPremium
            ? Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFF59E0B),
                      Color(0xFFEF4444),
                      Color(0xFFF59E0B)
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    )
                  ],
                ),
                child: cardBody,
              )
            : Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    )
                  ],
                ),
                child: cardBody,
              );

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
              builder: (context) => SalonDetailsPage(salon: salon)),
        );
      },
      child: cardContainer,
    );
  }

  Widget _badge({
    IconData? icon,
    required String label,
    Color? color,
    List<Color>? gradient,
  }) {
    return Positioned(
      top: 6,
      left: 6,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: gradient == null ? color : null,
          gradient: gradient != null ? LinearGradient(colors: gradient) : null,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
                color: Color(0x3F000000),
                blurRadius: 4,
                offset: Offset(0, 1.5))
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, color: Colors.white, size: 10),
              const SizedBox(width: 2),
            ],
            Text(
              label,
              style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
