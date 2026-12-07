import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

import 'admin_page.dart';
<<<<<<< HEAD
import 'admin_platform_charges_page.dart';
=======
>>>>>>> ae3954f (Save local Trimso changes)
import 'login_page.dart';
import 'admin_moderation_page.dart';

class AdminNavigationWrapper extends StatefulWidget {
  const AdminNavigationWrapper({super.key});

  @override
  State<AdminNavigationWrapper> createState() => _AdminNavigationWrapperState();
}

class _AdminNavigationWrapperState extends State<AdminNavigationWrapper> {
  int _selectedIndex = 0;
  final Color primaryTeal = const Color(0xFF147D73);

  static const List<Widget> _pages = <Widget>[
    DashboardScreen(),
    AdminPage(),
<<<<<<< HEAD
    AdminPlatformChargesPage(),
=======
>>>>>>> ae3954f (Save local Trimso changes)
  ];

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;

    return Scaffold(
      body: _pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
          BottomNavigationBarItem(
              icon: Icon(Icons.manage_accounts_rounded), label: 'Management'),
<<<<<<< HEAD
          BottomNavigationBarItem(
              icon: Icon(Icons.currency_rupee_rounded), label: 'Charges'),
=======
>>>>>>> ae3954f (Save local Trimso changes)
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: primaryTeal,
        unselectedItemColor: Colors.grey.shade600,
        selectedFontSize: (width * 0.035).clamp(12.0, 14.0),
        unselectedFontSize: (width * 0.03).clamp(10.0, 12.0),
        iconSize: (width * 0.06).clamp(24.0, 30.0),
        onTap: _onItemTapped,
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _supabase = Supabase.instance.client;
  String _timeFilter = 'All Time';
  final Color primaryTeal = const Color(0xFF147D73);

  final List<String> _filterOptions = [
    'All Time',
    'This Year',
    'Last 30 Days',
    'This Month',
    'Last 7 Days',
  ];

  final _announceTitleCtrl = TextEditingController();
  final _announceMsgCtrl = TextEditingController();
  bool _isSendingAnnouncement = false;

  DateTime? _getStartDate() {
    final now = DateTime.now();
    switch (_timeFilter) {
      case 'This Year':
        return DateTime(now.year);
      case 'Last 30 Days':
        return now.subtract(const Duration(days: 30));
      case 'This Month':
        return DateTime(now.year, now.month);
      case 'Last 7 Days':
        return now.subtract(const Duration(days: 7));
      default:
        return null;
    }
  }

  Future<Map<String, dynamic>> _fetchStats() async {
    final startDate = _getStartDate();
    final startIso = startDate?.toUtc().toIso8601String();

    double totalRevenue = 0.0;
    int totalBookings = 0;
    double avgBooking = 0.0;
    List<dynamic> shopRevenueList = [];
    int usersCount = 0;
    int salonsCount = 0;
    int flaggedCount = 0;

<<<<<<< HEAD
    // 1. Fetch Platform Revenue (ONLY platform_booking_charge is platform revenue)
    try {
      var revenueQuery = _supabase
          .from('bookings')
          .select('platform_booking_charge')
          .neq('status', 'cancelled')
          .neq('status', 'rejected');
=======
    // 1. Fetch Revenue
    try {
      var revenueQuery = _supabase
          .from('bookings')
          .select('price, addons')
          .eq('status', 'completed');
>>>>>>> ae3954f (Save local Trimso changes)

      if (startIso != null) {
        revenueQuery = revenueQuery.gte('created_at', startIso);
      }

      final revenueRows = await revenueQuery;
      for (final row in revenueRows) {
<<<<<<< HEAD
        totalRevenue +=
            (row['platform_booking_charge'] as num?)?.toDouble() ?? 0.0;
      }
    } catch (e) {
      debugPrint("❌ Error fetching platform revenue statistics: $e");
=======
        totalRevenue += (row['price'] as num?)?.toDouble() ?? 0.0;
        final addons = row['addons'] as List<dynamic>? ?? [];
        for (var addon in addons) {
          if (addon['status'] == 'accepted') {
            totalRevenue += (addon['price'] as num?)?.toDouble() ?? 0.0;
          }
        }
      }
    } catch (e) {
      debugPrint("❌ Error fetching total revenue statistics: $e");
>>>>>>> ae3954f (Save local Trimso changes)
    }

    // 2. Fetch Bookings
    try {
      var bookingQuery =
          _supabase.from('bookings').select('id').neq('status', 'cancelled');

      if (startIso != null) {
        bookingQuery = bookingQuery.gte('created_at', startIso);
      }

      final bookingRows = await bookingQuery;
      totalBookings = bookingRows.length;
      avgBooking = totalBookings > 0 ? totalRevenue / totalBookings : 0.0;
    } catch (e) {
      debugPrint("❌ Error fetching bookings count statistics: $e");
    }

<<<<<<< HEAD
    // 3. Fetch Shop Revenue (Salon's own service earnings, excluding platform charge)
    try {
      var shopRevenueQuery = _supabase
          .from('bookings')
          .select('salon_id, price, amount_payable_to_salon, barber_shops!inner(name)')
=======
    // 3. Fetch Shop Revenue
    try {
      var shopRevenueQuery = _supabase
          .from('bookings')
          .select('salon_id, price, barber_shops!inner(name)')
>>>>>>> ae3954f (Save local Trimso changes)
          .eq('status', 'completed');

      if (startIso != null) {
        shopRevenueQuery = shopRevenueQuery.gte('created_at', startIso);
      }

      final shopRevenueRows = await shopRevenueQuery;

      final Map<String, Map<String, dynamic>> shopMap = {};
      for (final row in shopRevenueRows) {
        final salonId = row['salon_id']?.toString();
        if (salonId == null) continue;

        final name = ((row['barber_shops'] as Map?) ?? {})['name'] as String? ??
            'Unknown Salon';
<<<<<<< HEAD
        final price =
            ((row['amount_payable_to_salon'] ?? row['price']) as num?)
                    ?.toDouble() ??
                0.0;
=======
        final price = (row['price'] as num?)?.toDouble() ?? 0.0;
>>>>>>> ae3954f (Save local Trimso changes)

        shopMap.putIfAbsent(salonId, () => {'name': name, 'total_revenue': 0.0});
        shopMap[salonId]!['total_revenue'] =
            (shopMap[salonId]!['total_revenue'] as double) + price;
      }

      shopRevenueList = shopMap.values.toList();
    } catch (e) {
      debugPrint("❌ Error fetching shop revenue statistics: $e");
    }

    // 4. Fetch Users Count
    try {
      usersCount = (await _supabase.from('profiles').select('id')).length;
    } catch (e) {
      debugPrint("❌ Error fetching profiles count statistics: $e");
    }

    // 5. Fetch Salons Count
    try {
      salonsCount = (await _supabase.from('barber_shops').select('id')).length;
    } catch (e) {
      debugPrint("❌ Error fetching barber shops count statistics: $e");
    }

    // 6. Fetch Flagged Content Count
    try {
      flaggedCount = (await _supabase.from('flagged_content').select('id')).length;
    } catch (e) {
      debugPrint("❌ Error fetching flagged content count: $e");
    }

    return {
      'totalRevenue': totalRevenue,
      'totalBookings': totalBookings,
      'avgBooking': avgBooking,
      'shopRevenue': shopRevenueList,
      'users': usersCount,
      'salons': salonsCount,
      'flagged': flaggedCount,
    };
  }

  void _showCreateAnnouncementDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "Create Announcement",
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _announceTitleCtrl,
                decoration: InputDecoration(
                  labelText: "Title",
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _announceMsgCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: "Message",
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryTeal,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              final title = _announceTitleCtrl.text.trim();
              final message = _announceMsgCtrl.text.trim();

              if (title.isEmpty || message.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text("Please fill title and message")),
                );
                return;
              }

              setState(() => _isSendingAnnouncement = true);
              Navigator.pop(context);

              try {
                final usersRes = await _supabase.from('profiles').select('id');
                final userIds =
                    (usersRes as List).map((u) => u['id'] as String).toList();

                final inserts = userIds
                    .map((uid) => ({
                          'user_id': uid,
                          'title': title,
                          'message': message,
                          'type': 'announcement',
                          'is_read': false,
                          'created_at':
                              DateTime.now().toUtc().toIso8601String(),
                        }))
                    .toList();

                await _supabase.from('inbox_messages').insert(inserts);

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Announcement sent to all users"),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text("Error sending announcement: $e"),
                        backgroundColor: Colors.red),
                  );
                }
              } finally {
                if (mounted) {
                  setState(() => _isSendingAnnouncement = false);
                }
                _announceTitleCtrl.clear();
                _announceMsgCtrl.clear();
              }
            },
            child: _isSendingAnnouncement
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: SpinKitPulsingGrid(color: Colors.white, size: 20.0),
                  )
                : const Text("Send to All"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final width = size.width;
    final height = size.height;

    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text(
          "Admin Dashboard",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: (width * 0.05).clamp(18.0, 24.0),
          ),
        ),
        backgroundColor: primaryTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {}),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await _supabase.auth.signOut();
              if (mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (route) => false,
                );
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            height: (height * 0.09).clamp(65.0, 85.0),
            padding: EdgeInsets.symmetric(
              horizontal: (width * 0.04).clamp(16.0, 24.0),
              vertical: (height * 0.015).clamp(10.0, 16.0),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _filterOptions.length,
              separatorBuilder: (_, __) =>
                  SizedBox(width: (width * 0.02).clamp(8.0, 12.0)),
              itemBuilder: (context, index) {
                final label = _filterOptions[index];
                final isSelected = label == _timeFilter;

                return GestureDetector(
                  onTap: () => setState(() => _timeFilter = label),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    padding: EdgeInsets.symmetric(
                      horizontal: (width * 0.05).clamp(16.0, 24.0),
                      vertical: (height * 0.01).clamp(8.0, 14.0),
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? primaryTeal : Colors.white,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: isSelected ? primaryTeal : Colors.grey.shade300,
                        width: 1.5,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: primaryTeal.withValues(alpha: 0.28),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.06),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: Center(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.black87,
                          fontSize: (width * 0.035).clamp(13.0, 16.0),
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              key: ValueKey(_timeFilter),
              future: _fetchStats(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(
                      child:
                          SpinKitPulsingGrid(color: primaryTeal, size: 50.0));
                }

                final hasError = snapshot.hasError;
                final Map<String, dynamic> data = hasError
                    ? {
                        'totalRevenue': 0.0,
                        'totalBookings': 0,
                        'avgBooking': 0.0,
                        'shopRevenue': [],
                        'users': 0,
                        'salons': 0,
                        'flagged': 0,
                      }
                    : (snapshot.data ??
                        {
                          'totalRevenue': 0.0,
                          'totalBookings': 0,
                          'avgBooking': 0.0,
                          'shopRevenue': [],
                          'users': 0,
                          'salons': 0,
                          'flagged': 0,
                        });

                final revenue = data['totalRevenue'] as double;
                final bookings = data['totalBookings'] as int;
                final avg = data['avgBooking'] as double;
                final shops = data['shopRevenue'] as List<dynamic>;
                final users = data['users'] as int? ?? 0;
                final salons = data['salons'] as int? ?? 0;
                final flagged = data['flagged'] as int? ?? 0;

                final hasData = shops.isNotEmpty && revenue > 0;

                return RefreshIndicator(
                  onRefresh: () async => setState(() {}),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.all((width * 0.04).clamp(16.0, 24.0)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 800),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hasError)
                            _buildWarningBanner(
                              snapshot.error.toString().split('\n').first,
                              width,
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: _StatCard(
<<<<<<< HEAD
                                  "Platform Revenue",
=======
                                  "Total Revenue",
>>>>>>> ae3954f (Save local Trimso changes)
                                  "₹${revenue.toStringAsFixed(0)}",
                                  Icons.currency_rupee_rounded,
                                  Colors.green.shade700,
                                  width,
                                ),
                              ),
                              SizedBox(width: (width * 0.03).clamp(8.0, 16.0)),
                              Expanded(
                                child: _StatCard(
                                  "Total Bookings",
                                  "$bookings",
                                  Icons.event_available,
                                  Colors.blue.shade700,
                                  width,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: (height * 0.015).clamp(12.0, 20.0)),
                          Row(
                            children: [
                              Expanded(
                                child: _StatCard(
<<<<<<< HEAD
                                  "Avg. Platform Charge",
=======
                                  "Avg. Booking Value",
>>>>>>> ae3954f (Save local Trimso changes)
                                  "₹${avg.toStringAsFixed(0)}",
                                  Icons.trending_up,
                                  Colors.purple.shade700,
                                  width,
                                ),
                              ),
                              SizedBox(width: (width * 0.03).clamp(8.0, 16.0)),
                              Expanded(
                                child: _StatCard(
                                  "Total Users",
                                  "$users",
                                  Icons.people_alt,
                                  Colors.teal.shade700,
                                  width,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: (height * 0.015).clamp(12.0, 20.0)),
                          Row(
                            children: [
                              Expanded(
                                child: _StatCard(
                                  "Total Salons",
                                  "$salons",
                                  Icons.storefront,
                                  primaryTeal,
                                  width,
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: (height * 0.03).clamp(20.0, 32.0)),
                          Container(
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
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(
                                  (width * 0.04).clamp(16.0, 24.0)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Revenue by Salon",
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          (width * 0.045).clamp(16.0, 20.0),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(
                                      height:
                                          (height * 0.02).clamp(12.0, 20.0)),
                                  SizedBox(
                                    height: (height * 0.35).clamp(250.0, 350.0),
                                    child: hasData
                                        ? BarChart(
                                            BarChartData(
                                              alignment:
                                                  BarChartAlignment.spaceAround,
                                              maxY: shops.isNotEmpty
                                                  ? shops
                                                          .map((s) =>
                                                              (s['total_revenue']
                                                                          as num? ??
                                                                      0)
                                                                  .toDouble())
                                                          .reduce((a, b) =>
                                                              a > b ? a : b) *
                                                      1.2
                                                  : 100,
                                              barGroups: shops
                                                  .asMap()
                                                  .entries
                                                  .map((e) {
                                                final index = e.key;
                                                final salon = e.value;
                                                return BarChartGroupData(
                                                  x: index,
                                                  barRods: [
                                                    BarChartRodData(
                                                      toY: (salon['total_revenue']
                                                                  as num?)
                                                              ?.toDouble() ??
                                                          0.0,
                                                      gradient: LinearGradient(
                                                        colors: [
                                                          primaryTeal
                                                              .withValues(
                                                                  alpha: 0.6),
                                                          primaryTeal
                                                        ],
                                                        begin: Alignment
                                                            .bottomCenter,
                                                        end:
                                                            Alignment.topCenter,
                                                      ),
                                                      width: (width * 0.05)
                                                          .clamp(16.0, 28.0),
                                                      borderRadius:
                                                          const BorderRadius
                                                              .vertical(
                                                              top: Radius
                                                                  .circular(8)),
                                                    ),
                                                  ],
                                                );
                                              }).toList(),
                                              titlesData: FlTitlesData(
                                                bottomTitles: AxisTitles(
                                                  sideTitles: SideTitles(
                                                    showTitles: true,
                                                    reservedSize: 50,
                                                    getTitlesWidget:
                                                        (value, meta) {
                                                      final idx = value.toInt();
                                                      if (idx >= 0 &&
                                                          idx < shops.length) {
                                                        return Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .only(
                                                                  top: 10),
                                                          child: Text(
                                                            (shops[idx]['name']
                                                                        as String?)
                                                                    ?.split(' ')
                                                                    .first ??
                                                                '?',
                                                            style: TextStyle(
                                                                fontSize: (width *
                                                                        0.025)
                                                                    .clamp(9.0,
                                                                        12.0)),
                                                            textAlign: TextAlign
                                                                .center,
                                                          ),
                                                        );
                                                      }
                                                      return const Text('');
                                                    },
                                                  ),
                                                ),
                                                leftTitles: AxisTitles(
                                                  sideTitles: SideTitles(
                                                    showTitles: true,
                                                    reservedSize: (width * 0.12)
                                                        .clamp(40.0, 60.0),
                                                    getTitlesWidget:
                                                        (value, meta) => Text(
                                                      "₹${value.toInt()}",
                                                      style: TextStyle(
                                                          fontSize: (width *
                                                                  0.025)
                                                              .clamp(
                                                                  9.0, 12.0)),
                                                    ),
                                                  ),
                                                ),
                                                rightTitles: const AxisTitles(
                                                    sideTitles: SideTitles(
                                                        showTitles: false)),
                                                topTitles: const AxisTitles(
                                                    sideTitles: SideTitles(
                                                        showTitles: false)),
                                              ),
                                              gridData: const FlGridData(
                                                  drawVerticalLine: false),
                                              borderData:
                                                  FlBorderData(show: false),
                                            ),
                                            duration:
                                                const Duration(
                                                    milliseconds: 600),
                                            curve:
                                                Curves.fastOutSlowIn,
                                          )
                                        : Center(
                                            child: Text(
                                              "No paid bookings yet\nRevenue chart will appear once bookings are completed and paid",
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: (width * 0.035)
                                                    .clamp(13.0, 16.0),
                                              ),
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: (height * 0.04).clamp(24.0, 40.0)),
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const AdminModerationPage()),
                              );
                            },
                            child: _StatCard(
                              "Flagged Reviews",
                              "$flagged",
                              Icons.gavel_rounded,
                              const Color(0xFFEF4444),
                              width,
                            ),
                          ),
                          SizedBox(height: (height * 0.02).clamp(12.0, 20.0)),
                          SizedBox(
                            width: double.infinity,
                            height: (height * 0.07).clamp(50.0, 60.0),
                            child: ElevatedButton.icon(
                              icon: Icon(Icons.campaign,
                                  size: (width * 0.06).clamp(24.0, 28.0)),
                              label: Text(
                                "Create Announcement / Special Offer",
                                style: TextStyle(
                                    fontSize:
                                        (width * 0.038).clamp(14.0, 16.0)),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryTeal,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _showCreateAnnouncementDialog,
                            ),
                          ),
                          SizedBox(height: (height * 0.02).clamp(12.0, 20.0)),
                          SizedBox(
                            width: double.infinity,
                            height: (height * 0.07).clamp(50.0, 60.0),
                            child: ElevatedButton.icon(
                              icon: Icon(Icons.gavel_rounded,
                                  size: (width * 0.06).clamp(24.0, 28.0)),
                              label: Text(
                                "Review Moderation Queue",
                                style: TextStyle(
                                    fontSize:
                                        (width * 0.038).clamp(14.0, 16.0)),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFF59E0B),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => const AdminModerationPage()),
                                );
                              },
                            ),
                          ),
                          SizedBox(height: (height * 0.04).clamp(24.0, 40.0)),
                        ],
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

  Widget _buildWarningBanner(String errorText, double width) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFCA5A5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.red.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Database Connectivity Warning",
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF991B1B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Some statistics could not be loaded: $errorText. The dashboard has degraded gracefully and all administrative operations remain fully functional.",
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: const Color(0xFF7F1D1D),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _StatCard(
      String title, String value, IconData icon, Color color, double width,
      {bool fullWidth = false}) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.white, color.withValues(alpha: 0.04)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 6),
          ),
        ],
        border: Border.all(color: color.withValues(alpha: 0.15), width: 1.5),
      ),
      child: Padding(
        padding: EdgeInsets.all((width * 0.04).clamp(16.0, 24.0)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon,
                      size: (width * 0.07).clamp(28.0, 36.0), color: color),
                ),
                Icon(Icons.trending_flat,
                    color: Colors.grey.shade300, size: 20),
              ],
            ),
            SizedBox(height: (width * 0.04).clamp(16.0, 24.0)),
            Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: (width * 0.06).clamp(24.0, 32.0),
                fontWeight: FontWeight.bold,
                color: const Color(0xFF1E293B),
              ),
            ),
            SizedBox(height: (width * 0.01).clamp(4.0, 6.0)),
            Text(
              title,
              style: GoogleFonts.poppins(
                color: Colors.grey[600],
                fontSize: (width * 0.035).clamp(12.0, 15.0),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
