import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'reset_password_page.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});
  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final Color primaryTeal = const Color(0xFF147D73);
  final Color accentOrange = const Color(0xFFF59E0B);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _loading = false;
  bool _otpSent = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<bool> _checkUserExists(String email) async {
    try {
      final result = await Supabase.instance.client
          .from('profiles')
          .select('id')
          .eq('email', email);

      if (result.isEmpty) {
        if (!mounted) return false;
        _showSnack("User not found. Please register first.", isError: true);
        return false;
      }
      return true;
    } catch (e) {
      debugPrint("DB Check skipped/failed: $e");
      return true;
    }
  }

  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim();

    if (email.isEmpty) {
      _showSnack("Please enter your email", isError: true);
      return;
    }

    setState(() => _loading = true);

    bool exists = await _checkUserExists(email);
    if (!exists) {
      setState(() => _loading = false);
      return;
    }

    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: email,
        shouldCreateUser: false,
      );

      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _otpCtrl.clear();
      });
      _showSnack("Code sent! Check your inbox.", isError: false);
    } catch (e) {
      _showSnack("Error: $e", isError: true);
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otpCtrl.text.trim();
    if (otp.length < 6) {
      _showSnack("Please enter the full 6-digit code", isError: true);
      return;
    }

    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.email,
        email: _emailCtrl.text.trim(),
        token: otp,
      );

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const ResetPasswordPage()),
      );
    } catch (e) {
      _showSnack("Invalid code. Please try again.", isError: true);
    } finally {
      setState(() => _loading = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.poppins()),
      backgroundColor: isError ? Colors.redAccent : primaryTeal,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bool isDesktop = size.width > 600;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        leading: BackButton(
          color: textDark,
          onPressed: () {
            if (_otpSent) {
              setState(() => _otpSent = false);
            } else {
              Navigator.pop(context);
            }
          },
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 32 : 24, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: EdgeInsets.all(isDesktop ? 16 : 12),
                    decoration: BoxDecoration(
                      color: primaryTeal.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.lock_reset_rounded,
                        size: isDesktop ? 48 : 40, color: primaryTeal),
                  ),
                  SizedBox(height: size.height * 0.03),
                  Text(
                    _otpSent ? "Enter 6-Digit Code" : "Forgot Password?",
                    style: GoogleFonts.poppins(
                        fontSize: isDesktop ? 34 : 28,
                        fontWeight: FontWeight.bold,
                        color: textDark,
                        height: 1.2),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _otpSent
                        ? "We sent a code to ${_emailCtrl.text}"
                        : "Don't worry! It happens. Please enter your email below.",
                    style: GoogleFonts.poppins(
                        fontSize: isDesktop ? 16 : 14, color: textGray),
                  ),
                  SizedBox(height: size.height * 0.04),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _otpSent
                        ? _buildOtpSection(isDesktop)
                        : _buildInputSection(isDesktop),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputSection(bool isDesktop) {
    return Column(
      key: const ValueKey('input_section'),
      children: [
        _styledTextField(_emailCtrl, "Email Address", Icons.email_outlined,
            TextInputType.emailAddress, isDesktop),
        const SizedBox(height: 40),
        _actionButton("Send Code", _sendOtp, isDesktop),
      ],
    );
  }

  Widget _buildOtpSection(bool isDesktop) {
    return Column(
      key: const ValueKey('otp_section'),
      children: [
        _CubeOtpField(
            controller: _otpCtrl,
            isDesktop: isDesktop,
            primaryColor: primaryTeal),
        const SizedBox(height: 40),
        _actionButton("Verify Code", _verifyOtp, isDesktop),
        const SizedBox(height: 20),
        TextButton(
          onPressed: _loading ? null : _sendOtp,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
          child: Text(
            "Resend Code",
            style: GoogleFonts.poppins(
                fontSize: isDesktop ? 16 : 14,
                fontWeight: FontWeight.w600,
                color: textGray),
          ),
        ),
      ],
    );
  }

  Widget _styledTextField(TextEditingController ctrl, String hint,
      IconData icon, TextInputType type, bool isDesktop) {
    return TextField(
      controller: ctrl,
      keyboardType: type,
      style:
          GoogleFonts.poppins(fontSize: isDesktop ? 18 : 16, color: textDark),
      decoration: InputDecoration(
        labelText: hint,
        labelStyle: TextStyle(color: textGray),
        prefixIcon: Icon(icon, color: primaryTeal),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.grey[300]!)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: primaryTeal, width: 2)),
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            EdgeInsets.symmetric(vertical: isDesktop ? 22 : 18, horizontal: 16),
      ),
    );
  }

  Widget _actionButton(String text, VoidCallback onTap, bool isDesktop) {
    return SizedBox(
      width: double.infinity,
      height: isDesktop ? 65 : 55,
      child: ElevatedButton(
        onPressed: _loading ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryTeal,
          elevation: 4,
          shadowColor: primaryTeal.withValues(alpha: 0.4),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: _loading
            ? const SpinKitPulsingGrid(color: Colors.white, size: 24.0)
            : Text(text,
                style: GoogleFonts.poppins(
                    fontSize: isDesktop ? 18 : 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
      ),
    );
  }
}

class _CubeOtpField extends StatefulWidget {
  final TextEditingController controller;
  final bool isDesktop;
  final Color primaryColor;

  const _CubeOtpField(
      {required this.controller,
      required this.isDesktop,
      required this.primaryColor});

  @override
  State<_CubeOtpField> createState() => _CubeOtpFieldState();
}

class _CubeOtpFieldState extends State<_CubeOtpField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(() => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(6, (index) {
            final text = widget.controller.text;
            final char = index < text.length ? text[index] : "";
            final isActive = index == text.length;
            final isFilled = index < text.length;

            return Expanded(
              child: Container(
                height: widget.isDesktop ? 65 : 55,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: isFilled
                      ? widget.primaryColor.withValues(alpha: 0.05)
                      : Colors.white,
                  border: Border.all(
                    color: isActive ? widget.primaryColor : Colors.grey[300]!,
                    width: isActive ? 2 : 1.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Text(
                    char,
                    style: GoogleFonts.poppins(
                      fontSize: widget.isDesktop ? 28 : 24,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        Opacity(
          opacity: 0.0,
          child: TextField(
            controller: widget.controller,
            maxLength: 6,
            keyboardType: TextInputType.number,
            autofocus: true,
            showCursor: false,
            enableInteractiveSelection: false,
            decoration: const InputDecoration(counterText: ""),
          ),
        ),
      ],
    );
  }
}
