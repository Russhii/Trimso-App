import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'signup_page.dart';
import 'forgot_password_page.dart';
import 'main.dart';
import 'admin_dashboard.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _rememberMe = false;
  bool _isLoading = false;

  static const Color primaryTeal = Color(0xFF147D73);
  static const Color lightTeal = Color(0xFF34D195);

  Future<void> _login() async {
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please fill all fields")),
      );
      return;
    }

    if (email == 'inex.cooper@gmail.com' && password == 'Abc@12345') {
      debugPrint("🚀 Hardcoded Admin triggered!");
      setState(() => _isLoading = true);
      try {
        AuthResponse authRes;
        try {
          authRes = await Supabase.instance.client.auth.signInWithPassword(
            email: email,
            password: password,
          );
        } on AuthException catch (e) {
          if (e.message.contains('Invalid login credentials') || e.code == 'invalid_credentials') {
            // Auto-sign up inex.cooper if not exists in Supabase auth
            authRes = await Supabase.instance.client.auth.signUp(
              email: email,
              password: password,
            );
          } else {
            rethrow;
          }
        }

        if (authRes.user != null) {
          // Upsert the profile to guarantee the user is marked as an 'admin' in the database
          await Supabase.instance.client.from('profiles').upsert({
            'id': authRes.user!.id,
            'email': email,
            'full_name': 'Admin User',
            'user_type': 'admin',
          }, onConflict: 'id');
        }

        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AdminNavigationWrapper()),
            (route) => false,
          );
        }
      } catch (e) {
        debugPrint("Error initializing hardcoded admin auth: $e");
        // Fallback to local bypass in case database connection fails or email confirmation is required
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AdminNavigationWrapper()),
            (route) => false,
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (response.session != null && response.user != null) {
        await Future.delayed(const Duration(milliseconds: 500));

        await Supabase.instance.client.from('profiles').upsert({
          'id': response.user!.id,
          'email': response.user!.email,
        }, onConflict: 'id');

        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AuthWrapper()),
            (route) => false,
          );
        }
      }
    } on AuthException catch (e) {
      String message = e.message.contains('Invalid login credentials')
          ? 'Incorrect email or password'
          : e.message;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message), backgroundColor: Colors.red));
      }
    } catch (e) {
      debugPrint("Login error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Something went wrong. Try again.")));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_ios_new,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(height: 20),
                    Text("Login to your\nAccount",
                        style: GoogleFonts.poppins(
                          fontSize: 36,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.2,
                        )),
                    const SizedBox(height: 40),
                    _InputField(
                      controller: _emailCtrl,
                      hint: "Email",
                      icon: Icons.mail_outline_rounded,
                    ),
                    const SizedBox(height: 20),
                    _InputField(
                      controller: _passCtrl,
                      hint: "Password",
                      icon: Icons.lock_outline_rounded,
                      isPassword: true,
                    ),
                    const SizedBox(height: 15),
                    Row(
                      children: [
                        Theme(
                          data:
                              ThemeData(unselectedWidgetColor: Colors.white70),
                          child: Checkbox(
                              value: _rememberMe,
                              activeColor: Colors.white,
                              checkColor: primaryTeal,
                              onChanged: (v) =>
                                  setState(() => _rememberMe = v!)),
                        ),
                        Text("Remember me",
                            style: GoogleFonts.poppins(
                                color: Colors.white, fontSize: 14)),
                      ],
                    ),
                    const SizedBox(height: 30),
                    SizedBox(
                      width: double.infinity,
                      height: 58,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _login,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: primaryTeal,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                        child: _isLoading
                            ? const CircularProgressIndicator(
                                color: primaryTeal)
                            : Text("Sign in",
                                style: GoogleFonts.poppins(
                                    fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ForgotPasswordPage())),
                        child: Text("Forgot the password?",
                            style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontWeight: FontWeight.w500)),
                      ),
                    ),
                    const SizedBox(height: 30),
                    Center(
                      child: GestureDetector(
                        onTap: () => Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const SignUpPage())),
                        child: Text.rich(TextSpan(
                          text: "Don't have an account? ",
                          style: GoogleFonts.poppins(
                              color: Colors.white70, fontSize: 14),
                          children: [
                            TextSpan(
                                text: "Sign up",
                                style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold))
                          ],
                        )),
                      ),
                    ),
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
}

class _InputField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool isPassword;
  const _InputField(
      {required this.controller,
      required this.hint,
      required this.icon,
      this.isPassword = false});

  @override
  State<_InputField> createState() => _InputFieldState();
}

class _InputFieldState extends State<_InputField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      obscureText: widget.isPassword ? _obscure : false,
      style: GoogleFonts.poppins(color: Colors.white, fontSize: 15),
      cursorColor: Colors.white,
      decoration: InputDecoration(
        prefixIcon: Icon(widget.icon, color: Colors.white70, size: 22),
        suffixIcon: widget.isPassword
            ? IconButton(
                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility,
                    color: Colors.white70, size: 20),
                onPressed: () => setState(() => _obscure = !_obscure),
              )
            : null,
        hintText: widget.hint,
        hintStyle: GoogleFonts.poppins(
            color: Colors.white.withValues(alpha: 0.5), fontSize: 14),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.1),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white, width: 1.5)),
      ),
    );
  }
}
