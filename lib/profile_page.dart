import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

import 'login_page.dart';
import 'barber_dashboard_page.dart';
import 'fill_profile_page.dart';
import 'change_password_page.dart';
import 'terms_and_conditions_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _isBarber = false;
  bool _isCheckingRole = true;

  Map<String, dynamic>? _userData;
  bool _isLoadingUser = true;

  final Color primaryTeal = const Color(0xFF147D73);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  @override
  void initState() {
    super.initState();
    _checkIfUserIsBarber();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _isLoadingUser = false);
      return;
    }

    try {
      final response = await Supabase.instance.client
          .from('profiles')
          .select('full_name, username, email, avatar_url')
          .eq('id', userId)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _userData = response;
          _isLoadingUser = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching user data: $e");
      if (mounted) setState(() => _isLoadingUser = false);
    }
  }

  Future<void> _checkIfUserIsBarber() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _isCheckingRole = false);
      return;
    }

    try {
      final response = await Supabase.instance.client
          .from('barber_shops')
          .select('id')
          .eq('owner_id', userId)
          .limit(1);

      if (mounted) {
        setState(() {
          _isBarber = response.isNotEmpty;
          _isCheckingRole = false;
        });
      }
    } catch (e) {
      debugPrint("Error checking barber role: $e");
      if (mounted) setState(() => _isCheckingRole = false);
    }
  }

  /// Clears the stored push token so this device stops receiving notifications
  /// for the account that is about to sign out.
  Future<void> _clearFcmToken() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId != null) {
      try {
        await Supabase.instance.client
            .from('profiles')
            .update({'fcm_token': null}).eq('id', userId);
      } catch (e) {
        debugPrint("Error clearing FCM token: $e");
      }
    }

    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint("Error signing out: $e");
    }

    // Delete after sign-out so the token-refresh listener cannot write the new
    // token back for the user who just left.
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint("Error deleting device FCM token: $e");
    }
  }

  Future<void> _logout(BuildContext context) async {
    await _clearFcmToken();
    if (context.mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    }
  }

  void _confirmAccountDeletion() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        bool isDeleting = false;
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              backgroundColor: Colors.white,
              title: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Delete Account",
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        color: Colors.red.shade800,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Are you sure you want to delete your account?",
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      color: textDark,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    "This action is permanent and cannot be undone. All your bookings, profile settings, and account data will be permanently wiped.",
                    style: GoogleFonts.poppins(
                      color: textGray,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  if (isDeleting) ...[
                    const SizedBox(height: 20),
                    const Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.red),
                      ),
                    ),
                  ],
                ],
              ),
              actions: isDeleting
                  ? []
                  : [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          "Cancel",
                          style: GoogleFonts.poppins(
                            color: textGray,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                        onPressed: () async {
                          setState(() {
                            isDeleting = true;
                          });
                          try {
                            final user = Supabase.instance.client.auth.currentUser;
                            if (user != null) {
                              try {
                                // Attempt calling the database RPC function to completely wipe auth.users and profile records
                                await Supabase.instance.client.rpc('delete_user_account');
                              } catch (rpcError) {
                                debugPrint("RPC deletion failed, falling back to profile record deletion: $rpcError");
                                // Fallback: Delete profile record to at least clear public data
                                await Supabase.instance.client
                                    .from('profiles')
                                    .delete()
                                    .eq('id', user.id);
                              }
                            }
                            await _clearFcmToken();

                            if (context.mounted) {
                              Navigator.pop(context);
                              Navigator.pushAndRemoveUntil(
                                context,
                                MaterialPageRoute(builder: (_) => const LoginPage()),
                                (route) => false,
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Account successfully deleted."),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              setState(() {
                                isDeleting = false;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text("Error deleting account: $e"),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                        child: Text(
                          "Delete",
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
            );
          },
        );
      },
    );
  }

  void _goToEditProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => const FillProfilePage(isEditMode: true)),
    ).then((_) => _fetchUserData());
  }

  void _goToChangePassword() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChangePasswordPage()),
    );
  }

  void _showHelpSupport() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          "Help & Support",
          style:
              GoogleFonts.poppins(fontWeight: FontWeight.bold, color: textDark),
        ),
        content: RichText(
          text: TextSpan(
            style: GoogleFonts.poppins(color: textDark, fontSize: 16),
            children: [
              const TextSpan(text: "For any issues, please contact us at "),
              TextSpan(
                text: "trimso.co@gmail.com",
                style:
                    TextStyle(color: primaryTeal, fontWeight: FontWeight.bold),
                recognizer: TapGestureRecognizer()
                  ..onTap = () async {
                    final Uri emailUri = Uri(
                      scheme: 'mailto',
                      path: 'trimso.co@gmail.com',
                    );
                    if (await canLaunchUrl(emailUri)) {
                      await launchUrl(emailUri);
                    }
                  },
              ),
              const TextSpan(text: "."),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Close",
                style: GoogleFonts.poppins(
                    color: primaryTeal, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _launchURL(String urlString) async {
    final Uri url = Uri.parse(urlString);
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text("Could not open $urlString"),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showAboutUs() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: Colors.white,
        title: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.info_outline, color: primaryTeal, size: 28),
            const SizedBox(width: 10),
            Text("About Us",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold, color: textDark)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Trimso is your personal grooming companion.\n\n"
                "We make it simple and joyful to discover great salons, book appointments instantly, and enjoy a stress-free experience — whether you want a quick haircut or a full grooming session.\n\n"
                "Our mission is to connect customers with the best barbers and salons while helping shop owners run their business smoothly and happily.\n\n",
                style: GoogleFonts.poppins(
                    color: textGray, fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 24),
              Text(
                "Developed by",
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold, color: textDark, fontSize: 16),
              ),
              const SizedBox(height: 12),
              _buildDevTile(
                  "Ruturaj Parit", "https://linkedin.com/in/ruturaj-parit"),
              const SizedBox(height: 10),
              _buildDevTile("Rushikesh Parit",
                  "https://linkedin.com/in/rushikesh-parit-7408612a0"),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Close",
                style: GoogleFonts.poppins(
                    color: primaryTeal, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDevTile(String name, String url) {
    return InkWell(
      onTap: () => _launchURL(url),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: bgLight,
          border: Border.all(color: Colors.grey.shade200),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.code, color: primaryTeal, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, color: textDark, fontSize: 14),
              ),
            ),
            const Icon(Icons.open_in_new, size: 16, color: Colors.blue),
          ],
        ),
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
        title: Text(
          "Profile",
          style: GoogleFonts.poppins(
            color: textDark,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: (_isLoadingUser || _isCheckingRole)
          ? Center(child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: primaryTeal.withValues(alpha: 0.25), width: 2),
                    ),
                    child: CircleAvatar(
                      radius: 48,
                      backgroundColor: primaryTeal.withValues(alpha: 0.1),
                      backgroundImage: _userData?['avatar_url'] != null
                          ? CachedNetworkImageProvider(_userData!['avatar_url'])
                          : null,
                      child: _userData?['avatar_url'] == null
                          ? Icon(Icons.person, size: 48, color: primaryTeal)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _userData?['username'] ?? 'User',
                    style: GoogleFonts.poppins(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: textDark),
                  ),
                  Text(
                    _userData?['email'] ?? '',
                    style: GoogleFonts.poppins(color: textGray),
                  ),
                  const SizedBox(height: 32),
                  if (_isBarber)
                    _menuItem(
                      Icons.dashboard_outlined,
                      "Barber Dashboard",
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const BarberDashboardPage()),
                      ),
                      bold: true,
                    ),
                  _menuItem(
                      Icons.edit_outlined, "Edit Profile", _goToEditProfile),
                  _menuItem(Icons.lock_outline, "Change Password",
                      _goToChangePassword),
                  _menuItem(
                      Icons.help_outline, "Help & Support", _showHelpSupport),
                  _menuItem(Icons.info_outline, "About Us", _showAboutUs),
                  _menuItem(
                    Icons.gavel_rounded,
                    "Terms & Conditions",
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TermsAndConditionsPage(),
                      ),
                    ),
                  ),
                  _menuItem(Icons.delete_forever, "Delete Account", _confirmAccountDeletion, color: Colors.red),
                  _menuItem(Icons.logout, "Logout", () => _logout(context),
                      color: Colors.red.shade600),
                ],
              ),
            ),
    );
  }

  Widget _menuItem(
    IconData icon,
    String title,
    VoidCallback onTap, {
    Color? color,
    bool bold = false,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: (color ?? primaryTeal).withValues(alpha: 0.06),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: Colors.grey.shade100, width: 1.5),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: (color ?? primaryTeal).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: color ?? primaryTeal,
            size: 24,
          ),
        ),
        title: Text(
          title,
          style: GoogleFonts.poppins(
            color: color ?? textDark,
            fontSize: 15,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        trailing: Icon(
          Icons.arrow_forward_ios_rounded,
          size: 16,
          color: color?.withValues(alpha: 0.5) ?? const Color(0xFF94A3B8),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
