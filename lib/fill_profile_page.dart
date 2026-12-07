import 'dart:io';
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

  Future<void> _loadExistingProfile() async {
    setState(() => _isLoading = true);
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      Navigator.pop(context);
      return;
    }
    try {
      final response = await Supabase.instance.client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle();
      if (response != null && mounted) {
        setState(() {
          _fullNameCtrl.text = response['full_name'] ?? '';
          _usernameCtrl.text = response['username'] ?? '';
          _existingPhone = response['phone'];
          _selectedDate = response['birthday'] != null
              ? DateTime.tryParse(response['birthday'])
              : null;
          _gender = response['gender'] ?? 'Male';
          _userType = response['user_type'] ?? 'Customer';
          _existingAvatarUrl = response['avatar_url'];
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickImage() async {
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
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

  bool _isValidIndianMobile(String? phone) {
    if (phone == null || phone.isEmpty) return false;
    String cleaned = phone.replaceAll(RegExp(r'^\+?91'), '').trim();
    return RegExp(r'^[6-9]\d{9}$').hasMatch(cleaned);
  }

  Future<void> _saveProfile() async {
    setState(() => _phoneError = false);
    if (_fullNameCtrl.text.trim().isEmpty ||
        _usernameCtrl.text.trim().isEmpty ||
        _selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("All fields are mandatory")));
      return;
    }
    if (_fullPhoneNumber == null || !_isValidIndianMobile(_fullPhoneNumber)) {
      setState(() => _phoneError = true);
      return;
    }

    setState(() => _isLoading = true);
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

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
        'full_name': _fullNameCtrl.text.trim(),
        'username': _usernameCtrl.text.trim(),
        'birthday': _selectedDate!.toIso8601String(),
        'phone': _fullPhoneNumber,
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
          Navigator.pop(context);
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
            content: Text('Failed to save profile: ${e.toString()}'),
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
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [lightTeal, primaryTeal],
          ),
        ),
        child: SafeArea(
          child: _isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 30, vertical: 20),
                      child: Column(
                        children: [
                          _buildCustomAppBar(),
                          const SizedBox(height: 30),
                          _buildProfileImagePicker(width),
                          const SizedBox(height: 40),
                          _buildGlassInput(_fullNameCtrl, "Full Name *",
                              Icons.person_outline),
                          const SizedBox(height: 20),
                          _buildGlassInput(_usernameCtrl, "Username *",
                              Icons.alternate_email),
                          const SizedBox(height: 20),
                          _buildGlassDateInput(),
                          const SizedBox(height: 20),
                          _buildGlassInput(
                              _emailCtrl, "Email", Icons.mail_outline,
                              enabled: false),
                          const SizedBox(height: 20),
                          _buildGlassPhoneInput(),
                          const SizedBox(height: 20),
                          _buildGlassDropdown(
                              "Gender",
                              _gender,
                              ['Male', 'Female', 'Other'],
                              (val) => setState(() => _gender = val!)),
                          if (!widget.isEditMode) ...[
                            const SizedBox(height: 20),
                            _buildGlassDropdown(
                                "Account Type",
                                _userType,
                                ['Customer', 'Barber'],
                                (val) => setState(() => _userType = val!)),
                          ],
                          const SizedBox(height: 40),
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
    return Stack(
      children: [
        CircleAvatar(
          radius: 60,
          backgroundColor: Colors.white.withValues(alpha: 0.2),
          backgroundImage: _profileImage != null
              ? FileImage(_profileImage!)
              : (_existingAvatarUrl != null
                  ? NetworkImage(_existingAvatarUrl!)
                  : null),
          child: _profileImage == null && _existingAvatarUrl == null
              ? const Icon(Icons.person, size: 60, color: Colors.white70)
              : null,
        ),
        Positioned(
          bottom: 0,
          right: 0,
          child: GestureDetector(
            onTap: _pickImage,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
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
      style: GoogleFonts.poppins(color: Colors.white, fontSize: 15),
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
    return IntlPhoneField(
      initialValue: _existingPhone?.replaceAll('+91', '').trim(),
      style: GoogleFonts.poppins(color: Colors.white, fontSize: 15),
      dropdownTextStyle: const TextStyle(color: Colors.white),
      cursorColor: Colors.white,
      decoration: _glassInputDecoration("Phone Number *", Icons.phone).copyWith(
        errorText: _phoneError ? "Enter valid 10-digit Indian number" : null,
        errorStyle: const TextStyle(color: Colors.white70),
      ),
      initialCountryCode: 'IN',
      onChanged: (phone) {
        _fullPhoneNumber = phone.completeNumber;
        setState(() => _phoneError = false);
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
      fillColor: Colors.white.withValues(alpha: 0.1),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Colors.white)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _saveProfile,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: primaryTeal,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          elevation: 0,
        ),
        child: Text(
          widget.isEditMode ? "Update Profile" : "Continue",
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
