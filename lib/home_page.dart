import 'dart:async';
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
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _debounce?.cancel();
    _mapController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() {
          _searchQuery = _searchController.text.trim();
        });
        _fetchSalons(_searchQuery);
      }
    });
  }

  Future<void> _initData() async {
    await WidgetsBinding.instance.endOfFrame;
    await _getCurrentLocation();
    await _fetchUserGender();
    await Future.wait([
      _fetchSalons(_searchQuery),
      _fetchShopMarkers(),
    ]);
  }

  Future<void> _refresh() async {
    await Future.wait([
      _getCurrentLocation(),
      _fetchUserGender(),
      _fetchSalons(_searchQuery),
      _fetchShopMarkers(),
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

      if (response != null && response['gender'] != null) {
        String gender = (response['gender'] as String).trim();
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
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 6,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.storefront,
                      color: Colors.white,
                      size: 24,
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
      setState(() => _isLoadingGPS = true);

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );

        if (mounted) {
          setState(() {
            _currentLocation = LatLng(position.latitude, position.longitude);
          });
          _mapController.move(_currentLocation, 15.0);
        }
      }
    } catch (e) {
      debugPrint("Location Error: $e");
      Position? lastPos = await Geolocator.getLastKnownPosition();
      if (lastPos != null && mounted) {
        setState(() {
          _currentLocation = LatLng(lastPos.latitude, lastPos.longitude);
        });
        _mapController.move(_currentLocation, 15.0);
      }
    } finally {
      if (mounted) setState(() => _isLoadingGPS = false);
    }
  }

  double _calculateDistance(dynamic latData, dynamic lngData) {
    if (latData == null || lngData == null) return 0.0;

    double? shopLat = double.tryParse(latData.toString());
    double? shopLng = double.tryParse(lngData.toString());

    if (shopLat == null || shopLng == null) return 0.0;

    final from = _currentLocation;
    final to = LatLng(shopLat, shopLng);

    final distanceInMeters = const Distance().distance(from, to);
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
          if (_isOffline)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Material(
                  color: Colors.amber.shade700,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.wifi_off_rounded,
                            color: Colors.white, size: 16),
                        const SizedBox(width: 8),
                        Text(
                          'You\'re offline – showing cached results',
                          style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: MediaQuery.of(context).padding.top + 70),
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                          color: Colors.black12,
                          blurRadius: 12,
                          offset: Offset(0, 5)),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      hintText: "Search barber or salon...",
                      hintStyle: TextStyle(color: textGray, fontSize: 15),
                      prefixIcon:
                          Icon(Icons.search, color: primaryTeal, size: 24),
                      prefixIconConstraints: const BoxConstraints(minWidth: 54),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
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
      height: 380,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
            spreadRadius: 2,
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
                      child: Icon(
                        Icons.my_location_rounded,
                        color: primaryTeal,
                        size: 34,
                      ),
                    ),
                    ..._shopMarkers,
                  ],
                ),
              ],
            ),
            Positioned(
              bottom: 100,
              right: 20,
              child: FloatingActionButton(
                mini: true,
                backgroundColor: Colors.white,
                elevation: 6,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                onPressed: _getCurrentLocation,
                child: Icon(
                  Icons.my_location_rounded,
                  color: primaryTeal,
                  size: 28,
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AllSalonsPage()),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryTeal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      elevation: 4,
                    ),
                    child: Text(
                      "View All Nearby Shops",
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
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
            Icon(Icons.stars, color: accentOrange, size: 26),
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
        GestureDetector(
          onTap: onSeeAll,
          child: Text(
            "See All",
            style: GoogleFonts.poppins(
              color: primaryTeal,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSalonList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _salonsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: SpinKitPulsingGrid(color: Color(0xFF147D73), size: 50.0));
        }
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}"));
        }

        final salons = snapshot.data ?? [];
        if (salons.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 60),
            child: Center(
              child: Text(
                "No salons found",
                style: TextStyle(fontSize: 16, color: Colors.grey),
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  _getFirstImage(salon['image_urls']),
                  width: 100,
                  height: 100,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    width: 100,
                    height: 100,
                    color: Colors.grey.shade200,
                    child: const Icon(Icons.image_not_supported,
                        size: 40, color: Colors.grey),
                  ),
                ),
              ),
              if (isElite)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFD97706), Color(0xFFFBBF24)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [BoxShadow(color: Color(0x3F000000), blurRadius: 4, offset: Offset(0, 1.5))],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 10),
                        SizedBox(width: 2),
                        Text(
                          "Elite Partner",
                          style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                )
              else if (isPremium)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [BoxShadow(color: Color(0x3F000000), blurRadius: 4, offset: Offset(0, 1.5))],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star_rounded, color: Colors.white, size: 10),
                        SizedBox(width: 2),
                        Text(
                          "Spotlight",
                          style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                )
              else if (isBasic)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF147D73),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_rounded, color: Colors.white, size: 10),
                        SizedBox(width: 2),
                        Text(
                          "Featured",
                          style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                )
              else if (hasHighRating)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFFF59E0B).withValues(alpha: 0.4),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Text(
                      "Popular",
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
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
                    Icon(Icons.star, color: accentOrange, size: 16),
                    Text(
                      " ${rating.toStringAsFixed(1)} ",
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    Text(
                      "($reviewCount)",
                      style: TextStyle(color: textGray, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.location_on, color: textGray, size: 14),
                        Text(
                          " ${distance.toStringAsFixed(1)} km",
                          style: TextStyle(color: textGray, fontSize: 12),
                        ),
                      ],
                    ),
                    Text(
                      isOpen ? "Open Now" : "Closed",
                      style: GoogleFonts.poppins(
                        color: isOpen ? Colors.green : Colors.red,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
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
                              shape: const StadiumBorder(),
                              elevation: 0,
                            ),
                            child: const Text(
                              "Book Now",
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600),
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Center(
                              child: Text(
                                "Closed",
                                style: TextStyle(
                                    color: Colors.grey.shade600,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600),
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
    );

    final Widget cardContainer = isElite
        ? Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                colors: [Color(0xFFD97706), Color(0xFFFBBF24), Color(0xFFF59E0B), Color(0xFFD97706)],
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
                    colors: [Color(0xFFF59E0B), Color(0xFFEF4444), Color(0xFFF59E0B)],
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
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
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

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: _selectedIndex,
      selectedItemColor: primaryTeal,
      unselectedItemColor: textGray,
      showSelectedLabels: true,
      showUnselectedLabels: true,
      type: BottomNavigationBarType.fixed,
      onTap: (i) {
        setState(() => _selectedIndex = i);
        _pageController.jumpToPage(i);
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: "Home"),
        BottomNavigationBarItem(
            icon: Icon(Icons.calendar_month), label: "Bookings"),
        BottomNavigationBarItem(
            icon: Icon(Icons.chat_bubble_outline), label: "Inbox"),
        BottomNavigationBarItem(
            icon: Icon(Icons.person_outline), label: "Profile"),
      ],
    );
  }
}
