import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key});
  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final Color primaryTeal = const Color(0xFF147D73);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    if (_passCtrl.text != _confirmCtrl.text) {
      _showSnack("Passwords don't match", isError: true);
      return;
    }
    if (_passCtrl.text.length < 6) {
      _showSnack("Password must be 6+ characters", isError: true);
      return;
    }

    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(password: _passCtrl.text));
      if (!mounted) return;
      _showSnack("Password updated successfully!", isError: false);

      Navigator.pushAndRemoveUntil(context,
          MaterialPageRoute(builder: (_) => const AuthWrapper()), (r) => false);
    } catch (e) {
      _showSnack("Error: $e", isError: true);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.poppins()),
      backgroundColor: isError ? Colors.redAccent : Colors.green,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bool isDesktop = size.width > 600;

    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: BackButton(color: textDark),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: primaryTeal.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: primaryTeal.withValues(alpha: 0.25),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        Icons.lock_reset_rounded,
                        size: isDesktop ? 72 : 58,
                        color: primaryTeal,
                      ),
                    ),
                    SizedBox(height: size.height * 0.035),
                    Text(
                      "Create New Password",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                          fontSize: isDesktop ? 30 : 26,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                          height: 1.2),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "Your new password must be different from previously used passwords.",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(fontSize: 14, color: textGray),
                    ),
                    SizedBox(height: size.height * 0.035),
                    _PasswordField(
                      controller: _passCtrl,
                      hint: "New Password",
                      primaryColor: primaryTeal,
                      textDark: textDark,
                    ),
                    const SizedBox(height: 18),
                    _PasswordField(
                      controller: _confirmCtrl,
                      hint: "Confirm Password",
                      primaryColor: primaryTeal,
                      textDark: textDark,
                    ),
                    SizedBox(height: size.height * 0.045),
                    SizedBox(
                      width: double.infinity,
                      height: isDesktop ? 62 : 56,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _updatePassword,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryTeal,
                          elevation: 4,
                          shadowColor: primaryTeal.withValues(alpha: 0.35),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2.5),
                              )
                            : Text("Update Password",
                                style: GoogleFonts.poppins(
                                    fontSize: isDesktop ? 18 : 16,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final Color primaryColor;
  final Color textDark;

  const _PasswordField({
    required this.controller,
    required this.hint,
    required this.primaryColor,
    required this.textDark,
  });

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      obscureText: _obscure,
      style: GoogleFonts.poppins(color: widget.textDark, fontSize: 15),
      decoration: InputDecoration(
        labelText: widget.hint,
        labelStyle: const TextStyle(color: Colors.grey),
        prefixIcon: Icon(Icons.lock_outline, color: widget.primaryColor),
        suffixIcon: IconButton(
          icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility,
              color: Colors.grey),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: widget.primaryColor, width: 2)),
        contentPadding:
            const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      ),
    );
  }
}
