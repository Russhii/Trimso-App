import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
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
  late Future<List<Map<String, dynamic>>> _shopsFuture;
  late Future<List<Map<String, dynamic>>> _revenuesFuture;

  final Color primaryTeal = const Color(0xFF147D73);
  final Color backgroundLight = const Color(0xFFF8F9FA);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _shopsFuture = _fetchShops();
    _revenuesFuture = _fetchShopRevenues();
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase());
    });
  }

  Future<List<Map<String, dynamic>>> _fetchShops() async {
    final res = await _supabase
        .from('barber_shops')
        .select('id, name, address, image_urls, is_open, owner_id, created_at')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  void _refreshShops() {
    if (mounted) {
      setState(() {
        _shopsFuture = _fetchShops();
      });
    }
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
    final bool isSuspended = user['is_suspended'] == true;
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
              _buildActionTile(
                  isSuspended ? Icons.check_circle_outline : Icons.block,
                  isSuspended ? "Unsuspend Account" : "Suspend Account",
                  isSuspended ? Colors.green : Colors.red, () {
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
    final bool currentlySuspended = user['is_suspended'] == true;
    final bool nextState = !currentlySuspended;
    final String displayName = user['full_name']?.toString() ?? 'this user';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          nextState ? "Confirm Suspension" : "Confirm Reactivation",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        content: Text(
          nextState
              ? "Are you sure you want to suspend $displayName? They will be blocked from signing in or booking until reactivated."
              : "Restore full access for $displayName?",
          style: GoogleFonts.poppins(fontSize: 14),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Cancel")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: nextState ? Colors.red : Colors.green,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                try {
                  await _supabase.rpc('admin_set_user_suspension', params: {
                    'p_user_id': user['id'],
                    'p_is_suspended': nextState,
                  });
                } catch (_) {
                  await _supabase
                      .from('profiles')
                      .update({'is_suspended': nextState}).eq('id', user['id']);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(nextState
                          ? "$displayName suspended."
                          : "$displayName reactivated."),
                      backgroundColor:
                          nextState ? Colors.red.shade700 : Colors.green,
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Failed to update user status: $e"),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: Text(nextState ? "Suspend" : "Reactivate"),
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
        _refreshShops();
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
        ).then((_) => _refreshShops()),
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
            final uid = _supabase.auth.currentUser?.id;
            if (uid != null) {
              try {
                await _supabase
                    .from('profiles')
                    .update({'fcm_token': null}).eq('id', uid);
              } catch (_) {}
            }
            await _supabase.auth.signOut();
            try {
              await FirebaseMessaging.instance.deleteToken();
            } catch (_) {}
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
                  (user['full_name'] ?? "No Name").toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600, fontSize: 15),
                ),
                subtitle: Text(
                  user['is_suspended'] == true
                      ? "${user['user_type'] ?? 'Customer'} • SUSPENDED"
                      : (user['user_type'] ?? "Customer").toString(),
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: user['is_suspended'] == true
                          ? Colors.red.shade700
                          : Colors.grey.shade600),
                ),
                trailing: user['is_suspended'] == true
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          "SUSPENDED",
                          style: TextStyle(
                              color: Colors.red,
                              fontSize: 10,
                              fontWeight: FontWeight.bold),
                        ),
                      )
                    : _buildRoleBadge(user['user_type']),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildShopList(bool isDesktop, Size size) {
    return RefreshIndicator(
      color: primaryTeal,
      onRefresh: () async => _refreshShops(),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _shopsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
                child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0));
          }
          if (snapshot.hasError) {
            return Center(
              child: Text(
                "Error loading shops: ${snapshot.error}",
                style: GoogleFonts.poppins(color: Colors.grey),
              ),
            );
          }
          final shops = snapshot.data ?? [];
          final filtered = shops.where((s) {
            final name = (s['name'] ?? '').toString().toLowerCase();
            final addr = (s['address'] ?? '').toString().toLowerCase();
            return name.contains(_searchQuery) || addr.contains(_searchQuery);
          }).toList();

          if (filtered.isEmpty) {
            return ListView(
              children: [
                const SizedBox(height: 80),
                Center(
                  child: Text(
                    "No shops match your search.",
                    style: GoogleFonts.poppins(color: Colors.grey),
                  ),
                ),
              ],
            );
          }

          int crossAxisCount =
              size.width > 1000 ? 3 : (size.width > 600 ? 2 : 1);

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
              final List<dynamic> imgs =
                  shop['image_urls'] is List ? shop['image_urls'] as List : [];
              final String? thumb =
                  imgs.isNotEmpty ? imgs[0]?.toString() : null;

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
                  ).then((_) => _refreshShops()),
                  leading: Hero(
                    tag: 'shop_img_${shop['id']}',
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: Colors.grey[100],
                        image: (thumb != null && thumb.isNotEmpty)
                            ? DecorationImage(
                                image: CachedNetworkImageProvider(thumb),
                                fit: BoxFit.cover)
                            : null,
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 4,
                              offset: const Offset(0, 2))
                        ],
                      ),
                      child: (thumb == null || thumb.isEmpty)
                          ? Icon(Icons.storefront,
                              color: primaryTeal.withValues(alpha: 0.6))
                          : null,
                    ),
                  ),
                  title: Text(
                    (shop['name'] ?? 'Unnamed Salon').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: Text(
                    (shop['address'] ?? "No Address").toString(),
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
                        child: Icon(Icons.edit_rounded,
                            color: primaryTeal, size: 18),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildRevenueTab() {
    return RefreshIndicator(
      color: primaryTeal,
      onRefresh: () async {
        setState(() {
          _revenuesFuture = _fetchShopRevenues();
        });
      },
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _revenuesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child:
                    SpinKitPulsingGrid(color: Color(0xFF147D73), size: 50.0));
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
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _fetchShopRevenues() async {
    try {
      // Primary fast path: single server-side aggregation RPC
      try {
        final rpcRes = await _supabase.rpc('admin_get_shop_revenues');
        if (rpcRes is List) {
          final rows = List<Map<String, dynamic>>.from(
            rpcRes.map((r) => Map<String, dynamic>.from(r as Map)),
          );
          rows.sort((a, b) => ((b['revenue'] as num?)?.toDouble() ?? 0.0)
              .compareTo((a['revenue'] as num?)?.toDouble() ?? 0.0));
          return rows;
        }
      } catch (rpcErr) {
        debugPrint(
            "[AdminPage] RPC admin_get_shop_revenues fallback: $rpcErr");
      }

      // Parallel 2-query fallback (eliminates N+1 per-shop queries)
      final res = await Future.wait<dynamic>([
        _supabase.from('barber_shops').select('id, name'),
        _supabase
            .from('bookings')
            .select('salon_id, price, amount_payable_to_salon, addons')
            .eq('status', 'completed'),
      ]);

      final shopsRes = List<Map<String, dynamic>>.from(res[0] as List);
      final bookingsRes = List<Map<String, dynamic>>.from(res[1] as List);

      final Map<int, double> revenueBySalon = {};
      for (final row in bookingsRes) {
        final salonId = (row['salon_id'] as num?)?.toInt();
        if (salonId == null) continue;
        double amt =
            ((row['amount_payable_to_salon'] ?? row['price']) as num?)
                    ?.toDouble() ??
                0.0;
        final addons = row['addons'] as List<dynamic>? ?? [];
        for (final addon in addons) {
          if (addon is Map && addon['status'] == 'accepted') {
            amt += (addon['price'] as num?)?.toDouble() ?? 0.0;
          }
        }
        revenueBySalon[salonId] = (revenueBySalon[salonId] ?? 0.0) + amt;
      }

      final List<Map<String, dynamic>> result = shopsRes.map((shop) {
        final sid = (shop['id'] as num).toInt();
        return {
          'id': sid,
          'name': shop['name'] ?? 'Unnamed Salon',
          'revenue': revenueBySalon[sid] ?? 0.0,
        };
      }).toList();

      result.sort((a, b) =>
          (b['revenue'] as double).compareTo(a['revenue'] as double));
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
