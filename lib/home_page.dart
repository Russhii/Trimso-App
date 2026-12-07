import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:geolocator/geolocator.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'profile_page.dart';
import 'inbox_page.dart';
import 'my_bookings_page.dart';
import 'all_salons_page.dart';
import 'salon_details_page.dart';
import 'salon_repository.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;
  late final PageController _pageController;
  bool _isLoadingGPS = false;
  bool _isDisposed = false;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  Timer? _debounce;

  final Color primaryTeal = const Color(0xFF147D73);
  final Color accentOrange = const Color(0xFFF59E0B);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  String? _userGender;

  final MapController _mapController = MapController();
  LatLng _currentLocation = const LatLng(19.0760, 72.8777);
  List<Marker> _shopMarkers = [];

  late Future<List<Map<String, dynamic>>> _salonsFuture;
  List<Map<String, dynamic>> _cachedSalons = [];
  bool _isOffline = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _searchController.addListener(_onSearchChanged);

    _salonsFuture = SalonRepository.instance
        .fetchSalons(gender: _userGender, search: '')
        .then((list) {
      _cachedSalons = list;
      return list;
    });
    _initData();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _debounce?.cancel();
    _mapController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    final currentText = _searchController.text.trim();
    setState(() {}); // updates clear icon immediately
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted && currentText != _searchQuery) {
        setState(() {
          _searchQuery = currentText;
        });
        _fetchSalons(_searchQuery);
      }
    });
  }

  Future<void> _initData() async {
    await WidgetsBinding.instance.endOfFrame;
    // Seed map immediately with last known location if available (non-blocking)
    try {
      final lastPos = await Geolocator.getLastKnownPosition();
      if (lastPos != null && mounted && !_isDisposed) {
        setState(() {
          _currentLocation = LatLng(lastPos.latitude, lastPos.longitude);
        });
        _mapController.move(_currentLocation, 14.0);
      }
    } catch (_) {}

    // Fetch gender + salons/markers in parallel with GPS lock so feed renders fast
    await Future.wait([
      _fetchUserGender().then((_) => Future.wait([
            _fetchSalons(_searchQuery),
            _fetchShopMarkers(),
          ])),
      _getCurrentLocation(),
    ]);
  }

  Future<void> _refresh() async {
    await Future.wait([
      _fetchUserGender().then((_) => Future.wait([
            _fetchSalons(_searchQuery),
            _fetchShopMarkers(),
          ])),
      _getCurrentLocation(),
    ]);
  }

  Future<void> _fetchUserGender() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      final response = await Supabase.instance.client
          .from('profiles')
          .select('gender')
          .eq('id', user.id)
          .maybeSingle();

      if (response != null && response['gender'] != null && mounted) {
        final String gender = (response['gender'] as String).trim();
        setState(() {
          _userGender = gender.toLowerCase() == 'male'
              ? 'Male'
              : gender.toLowerCase() == 'female'
                  ? 'Female'
                  : null;
        });
      }
    } catch (e) {
      debugPrint("Error fetching gender: $e");
    }
  }

  String _getFirstImage(dynamic imageUrls) {
    if (imageUrls is List && imageUrls.isNotEmpty) {
      return imageUrls[0].toString();
    }
    return '';
  }

  Future<void> _fetchSalons(String search) async {
    final repo = SalonRepository.instance;

    final Future<List<Map<String, dynamic>>> future = search.trim().isNotEmpty
        ? repo.searchSalons(gender: _userGender, search: search)
        : repo.fetchSalons(gender: _userGender, search: '', limit: 20);

    if (mounted) {
      setState(() {
        _salonsFuture = future.then((list) {
          if (mounted) {
            setState(() {
              _cachedSalons = list;
              _isOffline = false;
            });
          }
          return list;
        }).catchError((e) {
          debugPrint('Salons fetch error: $e');
          if (mounted) setState(() => _isOffline = true);
          return _cachedSalons;
        });
      });
    }
  }

  Future<void> _fetchShopMarkers() async {
    try {
      final data = await SalonRepository.instance
          .fetchSalons(gender: _userGender, search: '', limit: 100);

      final markers = data
          .where((s) => s['latitude'] != null && s['longitude'] != null)
          .map((shop) => Marker(
                point: LatLng(
                    double.tryParse(shop['latitude'].toString()) ?? 0.0,
                    double.tryParse(shop['longitude'].toString()) ?? 0.0),
                width: 44,
                height: 44,
                child: GestureDetector(
                  onTap: () => _navigateToDetails(shop),
                  child: Container(
                    decoration: BoxDecoration(
                      color: primaryTeal,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.storefront_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ))
          .toList();

      if (mounted) {
        setState(() => _shopMarkers = markers);
      }
    } catch (e) {
      debugPrint("Markers fetch error: $e");
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      if (mounted) setState(() => _isLoadingGPS = true);

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        final Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 8),
          ),
        );

        if (mounted && !_isDisposed) {
          setState(() {
            _currentLocation = LatLng(position.latitude, position.longitude);
          });
          _mapController.move(_currentLocation, 14.5);
        }
      }
    } catch (e) {
      debugPrint("Location Error: $e");
    } finally {
      if (mounted && !_isDisposed) setState(() => _isLoadingGPS = false);
    }
  }

  double _calculateDistance(dynamic latData, dynamic lngData) {
    if (latData == null || lngData == null) return 0.0;

    final double? shopLat = double.tryParse(latData.toString());
    final double? shopLng = double.tryParse(lngData.toString());

    if (shopLat == null || shopLng == null) return 0.0;

    final distanceInMeters =
        const Distance().distance(_currentLocation, LatLng(shopLat, shopLng));
    return distanceInMeters / 1000.0;
  }

  void _navigateToDetails(Map<String, dynamic> shop) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SalonDetailsPage(salon: shop)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _buildHomeUI(),
          const MyBookingsPage(),
          const InboxPage(),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildHomeUI() {
    return RefreshIndicator(
      onRefresh: () async {
        await SalonRepository.instance.clearCache();
        await _refresh();
      },
      color: primaryTeal,
      backgroundColor: Colors.white,
      displacement: 80,
      strokeWidth: 3,
      child: Stack(
        children: [
          SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: MediaQuery.of(context).padding.top + 78),
                if (_isOffline)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    padding: const EdgeInsets.symmetric(
                        vertical: 8, horizontal: 14),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade700,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.wifi_off_rounded,
                            color: Colors.white, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'You\'re offline – showing cached results',
                            style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                _buildMapCard(),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildSectionHeader(
                    "Top Rated Salons",
                    onSeeAll: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AllSalonsPage()),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildSalonList(),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xFFE2E8F0),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    textAlignVertical: TextAlignVertical.center,
                    style: GoogleFonts.poppins(fontSize: 14, color: textDark),
                    decoration: InputDecoration(
                      hintText: "Search barber, salon or area...",
                      hintStyle:
                          GoogleFonts.poppins(color: textGray, fontSize: 14),
                      prefixIcon: Icon(Icons.search_rounded,
                          color: primaryTeal, size: 22),
                      prefixIconConstraints: const BoxConstraints(minWidth: 50),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.close_rounded,
                                  color: textGray, size: 20),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = "");
                                _fetchSalons("");
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 15),
                      isDense: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapCard() {
    const double radius = 28.0;

    return Container(
      height: 360,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: primaryTeal.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _currentLocation,
                initialZoom: 14,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.app.trimso',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentLocation,
                      width: 48,
                      height: 48,
                      child: Container(
                        decoration: BoxDecoration(
                          color: primaryTeal.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Icon(
                            Icons.my_location_rounded,
                            color: primaryTeal,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                    ..._shopMarkers,
                  ],
                ),
              ],
            ),
            Positioned(
              top: 14,
              left: 14,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isLoadingGPS
                          ? Icons.gps_not_fixed_rounded
                          : Icons.explore_rounded,
                      color: primaryTeal,
                      size: 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _isLoadingGPS
                          ? "Updating location..."
                          : "${_shopMarkers.length} Salons Nearby",
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: textDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 92,
              right: 16,
              child: Material(
                color: Colors.white,
                elevation: 6,
                shadowColor: Colors.black26,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _getCurrentLocation,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: _isLoadingGPS
                        ? Padding(
                            padding: const EdgeInsets.all(11),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: primaryTeal,
                            ),
                          )
                        : Icon(
                            Icons.my_location_rounded,
                            color: primaryTeal,
                            size: 22,
                          ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AllSalonsPage()),
                    ),
                    icon: const Icon(Icons.grid_view_rounded, size: 18),
                    label: Text(
                      "View All Nearby Shops",
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryTeal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      elevation: 6,
                      shadowColor: primaryTeal.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, {required VoidCallback onSeeAll}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accentOrange.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.stars_rounded, color: accentOrange, size: 20),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: GoogleFonts.poppins(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: textDark,
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: onSeeAll,
          style: TextButton.styleFrom(
            foregroundColor: primaryTeal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          child: Row(
            children: [
              Text(
                "See All",
                style: GoogleFonts.poppins(
                  color: primaryTeal,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.arrow_forward_ios_rounded,
                  size: 13, color: primaryTeal),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSalonList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _salonsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            _cachedSalons.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: SpinKitPulsingGrid(color: Color(0xFF147D73), size: 48.0),
            ),
          );
        }
        if (snapshot.hasError && _cachedSalons.isEmpty) {
          return Center(
            child: Text(
              "Unable to load salons. Pull down to retry.",
              style: GoogleFonts.poppins(color: textGray),
            ),
          );
        }

        final salons = snapshot.data ?? _cachedSalons;
        if (salons.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.storefront_outlined,
                      size: 48, color: textGray.withValues(alpha: 0.4)),
                  const SizedBox(height: 12),
                  Text(
                    "No salons found",
                    style: GoogleFonts.poppins(fontSize: 15, color: textGray),
                  ),
                ],
              ),
            ),
          );
        }

        return Column(
          children: salons.map((salon) => _buildSalonCard(salon)).toList(),
        );
      },
    );
  }

  Widget _buildSalonCard(Map<String, dynamic> salon) {
    final distance = _calculateDistance(salon['latitude'], salon['longitude']);

    final double rating = (salon['rating'] as num?)?.toDouble() ?? 0.0;
    final int reviewCount = (salon['total_reviews'] as num?)?.toInt() ?? 0;

    final hasHighRating = rating >= 4.5 && reviewCount > 0;
    final isOpen = salon['is_open'] == true;
    final imageUrl = _getFirstImage(salon['image_urls']);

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
        borderRadius: BorderRadius.circular(20),
        border: (!isElite && !isPremium)
            ? Border.all(color: const Color(0xFFE2E8F0), width: 1)
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: 102,
                        height: 106,
                        memCacheWidth: 320,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          width: 102,
                          height: 106,
                          color: const Color(0xFFF1F5F9),
                          child: Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: primaryTeal.withValues(alpha: 0.4),
                            ),
                          ),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          width: 102,
                          height: 106,
                          color: const Color(0xFFF1F5F9),
                          child: const Icon(Icons.storefront_rounded,
                              size: 36, color: Colors.grey),
                        ),
                      )
                    : Container(
                        width: 102,
                        height: 106,
                        color: const Color(0xFFF1F5F9),
                        child: const Icon(Icons.storefront_rounded,
                            size: 36, color: Colors.grey),
                      ),
              ),
              if (isElite)
                _tierBadge(
                  icon: Icons.workspace_premium_rounded,
                  label: "Elite Partner",
                  gradient: const [Color(0xFFD97706), Color(0xFFFBBF24)],
                )
              else if (isPremium)
                _tierBadge(
                  icon: Icons.star_rounded,
                  label: "Spotlight",
                  color: const Color(0xFFF59E0B),
                )
              else if (isBasic)
                _tierBadge(
                  icon: Icons.verified_rounded,
                  label: "Featured",
                  color: primaryTeal,
                )
              else if (hasHighRating)
                _tierBadge(
                  label: "Popular",
                  gradient: const [Color(0xFFF59E0B), Color(0xFFD97706)],
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  salon['name']?.toString() ?? 'Unnamed Salon',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: textDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.star_rounded, color: accentOrange, size: 17),
                    Text(
                      " ${rating.toStringAsFixed(1)} ",
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    Text(
                      reviewCount == 1
                          ? "(1 review)"
                          : "($reviewCount reviews)",
                      style: GoogleFonts.poppins(color: textGray, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined,
                            color: textGray, size: 14),
                        Text(
                          " ${distance.toStringAsFixed(1)} km",
                          style: GoogleFonts.poppins(
                              color: textGray, fontSize: 12),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isOpen
                            ? Colors.green.withValues(alpha: 0.1)
                            : Colors.red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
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
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    height: 36,
                    child: isOpen
                        ? ElevatedButton(
                            onPressed: () => _navigateToDetails(salon),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryTeal,
                              foregroundColor: Colors.white,
                              shape: const StadiumBorder(),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
                              elevation: 0,
                            ),
                            child: Text(
                              "Book Now",
                              style: GoogleFonts.poppins(
                                  fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              "Closed",
                              style: GoogleFonts.poppins(
                                  color: Colors.grey.shade600,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                  ),
                ),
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
              borderRadius: BorderRadius.circular(22),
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
                  borderRadius: BorderRadius.circular(22),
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
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    )
                  ],
                ),
                child: cardBody,
              );

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => _navigateToDetails(salon),
        borderRadius: BorderRadius.circular(22),
        child: cardContainer,
      ),
    );
  }

  Widget _tierBadge({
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
              const SizedBox(width: 3),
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

  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          backgroundColor: Colors.white,
          elevation: 0,
          selectedItemColor: primaryTeal,
          unselectedItemColor: textGray,
          selectedLabelStyle: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: GoogleFonts.poppins(fontSize: 12),
          showSelectedLabels: true,
          showUnselectedLabels: true,
          type: BottomNavigationBarType.fixed,
          onTap: (i) {
            setState(() => _selectedIndex = i);
            _pageController.jumpToPage(i);
          },
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_filled),
              label: "Home",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.calendar_month_outlined),
              activeIcon: Icon(Icons.calendar_month),
              label: "Bookings",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.chat_bubble_outline),
              activeIcon: Icon(Icons.chat_bubble_rounded),
              label: "Inbox",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: "Profile",
            ),
          ],
        ),
      ),
    );
  }
}
