import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'barber_shop_details_page.dart';
import 'login_page.dart';
import 'admin_moderation_page.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = "";
  final _supabase = Supabase.instance.client;

  final Color primaryTeal = const Color(0xFF147D73);
  final Color backgroundLight = const Color(0xFFF8F9FA);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase());
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showEditUserDialog(Map<String, dynamic> user) {
    final nameCtrl = TextEditingController(text: user['full_name']);
    final userCtrl = TextEditingController(text: user['username']);
    final phoneCtrl = TextEditingController(text: user['phone']);
    DateTime? selectedBirthday =
        user['birthday'] != null ? DateTime.tryParse(user['birthday']) : null;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text("Edit User Details",
              style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildEditField("Full Name", nameCtrl, Icons.person_outline),
                const SizedBox(height: 12),
                _buildEditField("Username", userCtrl, Icons.alternate_email),
                const SizedBox(height: 12),
                _buildEditField("Phone", phoneCtrl, Icons.phone_outlined,
                    isPhone: true),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cake_outlined, color: Colors.grey),
                  title: Text(selectedBirthday == null
                      ? "Select Birthday"
                      : DateFormat('yyyy-MM-dd').format(selectedBirthday!)),
                  onTap: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: selectedBirthday ?? DateTime(2000),
                      firstDate: DateTime(1940),
                      lastDate: DateTime.now(),
                    );
                    if (date != null) {
                      setDialogState(() => selectedBirthday = date);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Cancel")),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryTeal,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                try {
                  await _supabase.from('profiles').update({
                    'full_name': nameCtrl.text.trim(),
                    'username': userCtrl.text.trim(),
                    'phone': phoneCtrl.text.trim(),
                    'birthday':
                        selectedBirthday?.toIso8601String().split('T')[0],
                    'updated_at': DateTime.now().toIso8601String(),
                  }).eq('id', user['id']);
                  if (mounted) Navigator.pop(context);
                } catch (e) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text("Error: $e")));
                }
              },
              child: const Text("Save Changes",
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditField(
      String label, TextEditingController ctrl, IconData icon,
      {bool isPhone = false}) {
    return TextField(
      controller: ctrl,
      keyboardType: isPhone ? TextInputType.phone : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showUserActionSheet(Map<String, dynamic> user) {
    showModalBottomSheet(
      context: context,
      constraints: const BoxConstraints(maxWidth: 500),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(user['full_name'] ?? "User Options",
                  style: GoogleFonts.poppins(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              _buildActionTile(
                  Icons.edit_note, "Edit Profile Info", primaryTeal, () {
                Navigator.pop(context);
                _showEditUserDialog(user);
              }),
              _buildActionTile(
                  Icons.swap_horiz, "Change User Role", Colors.blue, () {
                Navigator.pop(context);
                _showRolePicker(user);
              }),
              _buildActionTile(Icons.block, "Suspend Account", Colors.red, () {
                Navigator.pop(context);
                _confirmSuspension(user);
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionTile(
      IconData icon, String title, Color color, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 20)),
      title: Text(title,
          style:
              GoogleFonts.poppins(fontWeight: FontWeight.w500, fontSize: 15)),
      onTap: onTap,
    );
  }

  void _confirmSuspension(Map<String, dynamic> user) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Confirm Suspension"),
        content: Text("Are you sure you want to suspend ${user['full_name']}?"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel")),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Suspend", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showRolePicker(Map<String, dynamic> user) {
    final roles = ['customer', 'barber', 'owner', 'admin'];
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text("Select New Role",
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: roles
              .map((role) => ListTile(
                    title: Text(role.toUpperCase()),
                    trailing: user['user_type']?.toLowerCase() == role
                        ? const Icon(Icons.check, color: Colors.green)
                        : null,
                    onTap: () async {
                      await _supabase
                          .from('profiles')
                          .update({'user_type': role}).eq('id', user['id']);
                      if (mounted) Navigator.pop(context);
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  Future<void> _deleteShop(Map<String, dynamic> shop) async {
    final int shopId = (shop['id'] as num).toInt();
    final String shopName = shop['name'] ?? 'Shop';

    try {
      try {
        await _supabase.rpc('delete_shop_cascade', params: {'p_shop_id': shopId});
      } catch (rpcError) {
        debugPrint("RPC delete_shop_cascade failed, using manual fallback: $rpcError");

        final reviews = await _supabase.from('reviews').select('id').eq('salon_id', shopId);
        if (reviews.isNotEmpty) {
          final reviewIds = reviews.map((r) => r['id']).toList();
          await _supabase.from('flagged_content').delete().inFilter('review_id', reviewIds);
        }

        await _supabase.from('reviews').delete().eq('salon_id', shopId);
        await _supabase.from('inbox_messages').delete().eq('salon_id', shopId);
        await _supabase.from('bookings').delete().eq('salon_id', shopId);
        await _supabase.from('services').delete().eq('salon_id', shopId);
        await _supabase.from('staff').delete().eq('salon_id', shopId);

        try {
          await _supabase.from('shop_schedules').delete().eq('salon_id', shopId);
        } catch (_) {}
        try {
          await _supabase.from('promotions').delete().eq('salon_id', shopId);
        } catch (_) {}

        await _supabase.from('barber_shops').delete().eq('id', shopId);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Shop "$shopName" deleted permanently!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to delete shop: $e"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showDeleteShopConfirmation(Map<String, dynamic> shop) {
    final shopName = shop['name'] ?? 'Shop';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
            const SizedBox(width: 8),
            Text("Delete Shop?", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "$shopName"?\n\n'
          'This will permanently remove the shop, its services, staff members, bookings, and reviews.',
          style: GoogleFonts.poppins(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel", style: GoogleFonts.poppins(color: Colors.grey[700])),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.delete_forever_rounded, size: 18),
            label: Text("Delete Permanently", style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
            onPressed: () {
              Navigator.pop(ctx);
              _deleteShop(shop);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bool isDesktop = size.width > 768;

    return Scaffold(
      backgroundColor: backgroundLight,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          _buildSliverAppBar(isDesktop, size),
          _buildSearchAndTabHeader(isDesktop),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildUserList(isDesktop, size),
            _buildShopList(isDesktop, size),
            _buildRevenueTab(),
            const AdminModerationQueueView(isEmbedded: true),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BarberShopDetailsPage()),
        ),
        backgroundColor: primaryTeal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(
          "New Shop",
          style: GoogleFonts.poppins(
              color: Colors.white, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _buildSliverAppBar(bool isDesktop, Size size) {
    return SliverAppBar(
      expandedHeight: isDesktop ? 200 : 160,
      pinned: true,
      backgroundColor: const Color(0xFF1A1A1A),
      actions: [
        IconButton(
          icon: const Icon(Icons.logout_rounded, color: Colors.white),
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
        if (isDesktop) const SizedBox(width: 24),
      ],
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.only(left: 20, bottom: 16),
        title: Text("Admin Panel",
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold, color: Colors.white)),
        background: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
                right: -20,
                top: -20,
                child: Icon(Icons.admin_panel_settings,
                    size: 150, color: Colors.white.withValues(alpha: 0.05))),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Padding(
                padding: EdgeInsets.only(
                    top: isDesktop ? 80 : 60, left: 20, right: 20),
                child: Row(children: [
                  _buildStatTile("Users", "profiles", isDesktop),
                  const SizedBox(width: 32),
                  _buildStatTile("Salons", "barber_shops", isDesktop),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatTile(String label, String table, bool isDesktop) {
    return FutureBuilder(
      future: _supabase.from(table).count(),
      builder: (context, snapshot) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              snapshot.connectionState == ConnectionState.waiting
                  ? '...'
                  : "${snapshot.data ?? 0}",
              style: TextStyle(
                color: primaryTeal,
                fontSize: isDesktop ? 28 : 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        );
      },
    );
  }

  Widget _buildSearchAndTabHeader(bool isDesktop) {
    return SliverToBoxAdapter(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: "Search name or role...",
                    prefixIcon: Icon(Icons.search, color: primaryTeal),
                    filled: true,
                    fillColor: Colors.grey[100],
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 12),
                TabBar(
                  controller: _tabController,
                  labelColor: primaryTeal,
                  indicatorColor: primaryTeal,
                  tabs: const [
                    Tab(text: "Users"),
                    Tab(text: "Shops"),
                    Tab(text: "Revenue"),
                    Tab(text: "Moderation"),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUserList(bool isDesktop, Size size) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _supabase.from('profiles').stream(primaryKey: ['id']),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(
              child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0));
        }
        final filtered = snapshot.data!.where((u) {
          final name = (u['full_name'] ?? "").toLowerCase();
          final type = (u['user_type'] ?? "").toLowerCase();
          return name.contains(_searchQuery) || type.contains(_searchQuery);
        }).toList();

        int crossAxisCount = size.width > 1000 ? 3 : (size.width > 600 ? 2 : 1);

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisExtent: 85,
            crossAxisSpacing: 16,
            mainAxisSpacing: 12,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final user = filtered[index];
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
                border: Border.all(color: Colors.grey.shade100),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                onTap: () => _showUserActionSheet(user),
                leading: CircleAvatar(
                  radius: 24,
                  backgroundColor: primaryTeal.withValues(alpha: 0.12),
                  child: Text(
                    user['full_name']?[0].toUpperCase() ?? "U",
                    style: TextStyle(
                        color: primaryTeal,
                        fontWeight: FontWeight.bold,
                        fontSize: 18),
                  ),
                ),
                title: Text(
                  user['full_name'] ?? "No Name",
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, fontSize: 15),
                ),
                subtitle: Text(
                  user['user_type'] ?? "Customer",
                  style: GoogleFonts.poppins(
                      fontSize: 13, color: Colors.grey.shade600),
                ),
                trailing: _buildRoleBadge(user['user_type']),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildShopList(bool isDesktop, Size size) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _supabase.from('barber_shops').stream(primaryKey: ['id']),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(
              child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0));
        }
        final filtered = snapshot.data!
            .where((s) => s['name'].toLowerCase().contains(_searchQuery))
            .toList();

        int crossAxisCount = size.width > 1000 ? 3 : (size.width > 600 ? 2 : 1);

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisExtent: 100,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final shop = filtered[index];
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
                border: Border.all(color: Colors.grey.shade100),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          BarberShopDetailsPage(shopId: shop['id'])),
                ),
                leading: Hero(
                  tag: 'shop_img_${shop['id']}',
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Colors.grey[100],
                      image: (shop['image_urls'] != null &&
                              (shop['image_urls'] as List).isNotEmpty)
                          ? DecorationImage(
                              image: NetworkImage(shop['image_urls'][0]),
                              fit: BoxFit.cover)
                          : null,
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withValues(alpha: 0.1),
                            blurRadius: 4,
                            offset: const Offset(0, 2))
                      ],
                    ),
                    child: (shop['image_urls'] == null ||
                            (shop['image_urls'] as List).isEmpty)
                        ? Icon(Icons.storefront,
                            color: primaryTeal.withValues(alpha: 0.6))
                        : null,
                  ),
                ),
                title: Text(
                  shop['name'],
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, fontSize: 15),
                ),
                subtitle: Text(
                  shop['address'] ?? "No Address",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                      fontSize: 13, color: Colors.grey.shade600),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: Colors.redAccent, size: 22),
                      tooltip: "Delete Shop",
                      onPressed: () => _showDeleteShopConfirmation(shop),
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          color: primaryTeal.withValues(alpha: 0.1),
                          shape: BoxShape.circle),
                      child:
                          Icon(Icons.edit_rounded, color: primaryTeal, size: 18),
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

  Widget _buildRevenueTab() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _fetchShopRevenues(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: SpinKitPulsingGrid(color: Color(0xFF147D73), size: 50.0));
        }

        if (snapshot.hasError) {
          return Center(
              child: Text("Error loading revenue: ${snapshot.error}"));
        }

        final revenues = snapshot.data ?? [];

        if (revenues.isEmpty) {
          return const Center(
            child: Text(
              "No revenue data available yet",
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: revenues.length,
          itemBuilder: (context, index) {
            final shop = revenues[index];
            final revenue = (shop['revenue'] as num?)?.toDouble() ?? 0.0;

            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                leading: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        primaryTeal.withValues(alpha: 0.15),
                        primaryTeal.withValues(alpha: 0.05)
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.storefront_rounded,
                      color: Color(0xFF147D73), size: 28),
                ),
                title: Text(
                  shop['name'] ?? 'Unnamed Salon',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Text(
                    "Total Revenue",
                    style: GoogleFonts.poppins(
                      color: Colors.grey[600],
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                trailing: Text(
                  "₹${revenue.toStringAsFixed(0)}",
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: primaryTeal,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<List<Map<String, dynamic>>> _fetchShopRevenues() async {
    try {
      final shopsRes = await _supabase.from('barber_shops').select('id, name');

      final List<Map<String, dynamic>> result = [];

      for (final shop in shopsRes) {
        final revenueRes = await _supabase
            .from('bookings')
<<<<<<< HEAD
            .select('price, amount_payable_to_salon, addons')
=======
            .select('price, addons')
>>>>>>> ae3954f (Save local Trimso changes)
            .eq('salon_id', shop['id'])
            .eq('status', 'completed');
        double total = 0.0;
        for (var row in revenueRes) {
<<<<<<< HEAD
          total += ((row['amount_payable_to_salon'] ?? row['price']) as num?)
                  ?.toDouble() ??
              0.0;
=======
          total += (row['price'] as num?)?.toDouble() ?? 0.0;
>>>>>>> ae3954f (Save local Trimso changes)
          final addons = row['addons'] as List<dynamic>? ?? [];
          for (var addon in addons) {
            if (addon['status'] == 'accepted') {
              total += (addon['price'] as num?)?.toDouble() ?? 0.0;
            }
          }
        }

        result.add({
          'id': shop['id'],
          'name': shop['name'] ?? 'Unnamed Salon',
          'revenue': total,
        });
      }

      result.sort(
          (a, b) => (b['revenue'] as double).compareTo(a['revenue'] as double));
      return result;
    } catch (e) {
      debugPrint("Error fetching shop revenues: $e");
      return [];
    }
  }

  Widget _buildRoleBadge(String? role) {
    Color color = role?.toLowerCase() == 'admin'
        ? Colors.red
        : (role?.toLowerCase() == 'owner' ? Colors.green : Colors.blue);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        role ?? 'Customer',
        style:
            TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
