import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'main.dart';

class FillProfilePage extends StatefulWidget {
  final bool isEditMode;

  const FillProfilePage({
    super.key,
    this.isEditMode = false,
  });

  @override
  State<FillProfilePage> createState() => _FillProfilePageState();
}

class _FillProfilePageState extends State<FillProfilePage> {
  final _fullNameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  static const Color primaryTeal = Color(0xFF147D73);
  static const Color lightTeal = Color(0xFF34D195);

  String? _fullPhoneNumber;
  String? _existingPhone;
  String? _existingAvatarUrl;

  DateTime? _selectedDate;
  String _gender = 'Male';
  String _userType = 'Customer';
  File? _profileImage;

  bool _isLoading = false;
  bool _phoneError = false;
  String _phoneErrorMsg = "Enter a valid phone number";

  final picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final user = Supabase.instance.client.auth.currentUser;
    if (user?.email != null) {
      _emailCtrl.text = user!.email!;
    }
    if (widget.isEditMode) {
      _loadExistingProfile();
    }
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExistingProfile() async {
    setState(() => _isLoading = true);
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    try {
      final response = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      if (response != null && mounted) {
        final rawPhone = (response['phone'] ?? '').toString().trim();
        final rawGender = (response['gender'] ?? 'Male').toString().trim();
        final normalizedGender = ['Male', 'Female', 'Other'].firstWhere(
          (g) => g.toLowerCase() == rawGender.toLowerCase(),
          orElse: () => 'Male',
        );
        final rawUserType =
            (response['user_type'] ?? 'Customer').toString().trim();
        final normalizedUserType = ['Customer', 'Barber'].firstWhere(
          (u) => u.toLowerCase() == rawUserType.toLowerCase(),
          orElse: () => 'Customer',
        );

        setState(() {
          _fullNameCtrl.text = (response['full_name'] ?? '').toString();
          _usernameCtrl.text = (response['username'] ?? '').toString();
          _existingPhone = rawPhone;
          _fullPhoneNumber = rawPhone.isNotEmpty ? rawPhone : null;
          _selectedDate = response['birthday'] != null
              ? DateTime.tryParse(response['birthday'].toString())
              : null;
          _gender = normalizedGender;
          _userType = normalizedUserType;
          _existingAvatarUrl = response['avatar_url']?.toString();
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint("Error loading existing profile: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickImage() async {
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (pickedFile != null && mounted) {
      setState(() => _profileImage = File(pickedFile.path));
    }
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime(2000),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(
              primary: primaryTeal, onPrimary: Colors.white),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  bool _isValidPhoneNumber(String? phone) {
    if (phone == null || phone.trim().isEmpty) {
      _phoneErrorMsg = "Phone number is required";
      return false;
    }
    final cleaned = phone.replaceAll(RegExp(r'\s+'), '');
    if (cleaned.startsWith('+91') || !cleaned.startsWith('+')) {
      final local = cleaned.replaceFirst(RegExp(r'^\+?91'), '');
      if (!RegExp(r'^[6-9]\d{9}$').hasMatch(local)) {
        _phoneErrorMsg = "Enter a valid 10-digit Indian mobile number";
        return false;
      }
      return true;
    }
    if (!RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(cleaned)) {
      _phoneErrorMsg = "Enter a valid international phone number";
      return false;
    }
    return true;
  }

  String _extractLocalPhoneDigits(String? phone) {
    if (phone == null || phone.isEmpty) return '';
    return phone.replaceAll(RegExp(r'^\+?91'), '').trim();
  }

  Future<void> _saveProfile() async {
    setState(() => _phoneError = false);
    if (_fullNameCtrl.text.trim().isEmpty ||
        _usernameCtrl.text.trim().isEmpty ||
        _selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("All fields marked * are mandatory")),
      );
      return;
    }
    if (!_isValidPhoneNumber(_fullPhoneNumber)) {
      setState(() => _phoneError = true);
      return;
    }

    setState(() => _isLoading = true);
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      String? avatarUrl = _existingAvatarUrl;
      if (_profileImage != null) {
        final fileExt = _profileImage!.path.split('.').last;
        final fileName =
            '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$fileExt';
        await Supabase.instance.client.storage
            .from('avatars')
            .upload(fileName, _profileImage!);
        avatarUrl = Supabase.instance.client.storage
            .from('avatars')
            .getPublicUrl(fileName);
      }

      await Supabase.instance.client.from('profiles').upsert({
        'id': user.id,
        'email': user.email,
        'full_name': _fullNameCtrl.text.trim(),
        'username': _usernameCtrl.text.trim(),
        'birthday': _selectedDate!.toIso8601String(),
        'phone': _fullPhoneNumber!.trim(),
        'gender': _gender,
        'user_type': _userType,
        'avatar_url': avatarUrl,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

      try {
        final fcmToken = await FirebaseMessaging.instance.getToken();
        if (fcmToken != null) {
          await Supabase.instance.client.from('profiles').update({
            'fcm_token': fcmToken,
          }).eq('id', user.id);
        }
      } catch (e) {
        debugPrint("Error retrieving or saving FCM token: $e");
      }

      if (mounted) {
        if (widget.isEditMode) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Profile updated successfully"),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.pop(context, true);
        } else {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AuthWrapper()),
            (route) => false,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save profile: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [lightTeal, primaryTeal, Color(0xFF0E5A53)],
          ),
        ),
        child: SafeArea(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 28, vertical: 20),
                      child: Column(
                        children: [
                          _buildCustomAppBar(),
                          const SizedBox(height: 28),
                          _buildProfileImagePicker(width),
                          const SizedBox(height: 36),
                          _buildGlassInput(_fullNameCtrl, "Full Name *",
                              Icons.person_outline),
                          const SizedBox(height: 18),
                          _buildGlassInput(_usernameCtrl, "Username *",
                              Icons.alternate_email),
                          const SizedBox(height: 18),
                          _buildGlassDateInput(),
                          const SizedBox(height: 18),
                          _buildGlassInput(
                              _emailCtrl, "Email", Icons.mail_outline,
                              enabled: false),
                          const SizedBox(height: 18),
                          _buildGlassPhoneInput(),
                          const SizedBox(height: 18),
                          _buildGlassDropdown(
                              "Gender",
                              _gender,
                              const ['Male', 'Female', 'Other'],
                              (val) => setState(() => _gender = val!)),
                          if (!widget.isEditMode) ...[
                            const SizedBox(height: 18),
                            _buildGlassDropdown(
                                "Account Type",
                                _userType,
                                const ['Customer', 'Barber'],
                                (val) => setState(() => _userType = val!)),
                          ],
                          const SizedBox(height: 36),
                          _buildSaveButton(),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildCustomAppBar() {
    return Row(
      children: [
        if (widget.isEditMode)
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new,
                color: Colors.white, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        Text(
          widget.isEditMode ? "Edit Profile" : "Fill Your Profile",
          style: GoogleFonts.poppins(
              fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
        ),
      ],
    );
  }

  Widget _buildProfileImagePicker(double width) {
    final ImageProvider? avatarImage = _profileImage != null
        ? FileImage(_profileImage!)
        : (_existingAvatarUrl != null && _existingAvatarUrl!.isNotEmpty
            ? CachedNetworkImageProvider(_existingAvatarUrl!)
            : null);

    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.45),
              width: 2,
            ),
          ),
          child: CircleAvatar(
            radius: 58,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
            backgroundImage: avatarImage,
            child: avatarImage == null
                ? const Icon(Icons.person, size: 58, color: Colors.white70)
                : null,
          ),
        ),
        Positioned(
          bottom: 2,
          right: 2,
          child: GestureDetector(
            onTap: _pickImage,
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: const Icon(Icons.camera_alt, color: primaryTeal, size: 20),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGlassInput(
      TextEditingController ctrl, String hint, IconData icon,
      {bool enabled = true}) {
    return TextField(
      controller: ctrl,
      enabled: enabled,
      style: GoogleFonts.poppins(
          color: enabled ? Colors.white : Colors.white70, fontSize: 15),
      decoration: _glassInputDecoration(hint, icon),
    );
  }

  Widget _buildGlassDateInput() {
    return GestureDetector(
      onTap: _selectDate,
      child: InputDecorator(
        decoration: _glassInputDecoration("Birthday *", Icons.calendar_today),
        child: Text(
          _selectedDate == null
              ? "Birthday *"
              : DateFormat('dd/MM/yyyy').format(_selectedDate!),
          style: GoogleFonts.poppins(
              color: _selectedDate == null ? Colors.white54 : Colors.white,
              fontSize: 15),
        ),
      ),
    );
  }

  Widget _buildGlassPhoneInput() {
    final initialDigits = _extractLocalPhoneDigits(_existingPhone);
    return IntlPhoneField(
      key: ValueKey('phone_$initialDigits'),
      initialValue: initialDigits,
      style: GoogleFonts.poppins(color: Colors.white, fontSize: 15),
      dropdownTextStyle: const TextStyle(color: Colors.white),
      dropdownIcon: const Icon(Icons.arrow_drop_down, color: Colors.white70),
      cursorColor: Colors.white,
      decoration: _glassInputDecoration("Phone Number *", Icons.phone).copyWith(
        errorText: _phoneError ? _phoneErrorMsg : null,
        errorStyle: const TextStyle(color: Colors.amberAccent, fontSize: 12),
      ),
      initialCountryCode: 'IN',
      onChanged: (phone) {
        _fullPhoneNumber = phone.completeNumber;
        if (_phoneError) setState(() => _phoneError = false);
      },
    );
  }

  Widget _buildGlassDropdown(String label, String value, List<String> items,
      Function(String?) onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      dropdownColor: primaryTeal,
      iconEnabledColor: Colors.white,
      style: GoogleFonts.poppins(color: Colors.white, fontSize: 15),
      decoration: _glassInputDecoration(label, Icons.arrow_drop_down),
      items:
          items.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
      onChanged: onChanged,
    );
  }

  InputDecoration _glassInputDecoration(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.poppins(color: Colors.white54, fontSize: 14),
      prefixIcon: Icon(icon, color: Colors.white70, size: 20),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.12),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.24))),
      disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15))),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Colors.white, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _saveProfile,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: primaryTeal,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          elevation: 2,
        ),
        child: Text(
          widget.isEditMode ? "Update Profile" : "Continue",
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
