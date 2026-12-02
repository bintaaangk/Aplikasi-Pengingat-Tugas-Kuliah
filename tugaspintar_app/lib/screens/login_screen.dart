import 'dart:ui';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'dashboard_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  
  bool _isLoading = false;
  bool _isPasswordVisible = false;

  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _slideAnimation = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic));
    
    _animController.forward();
    AuthService.initBaseUrl();
  }

  @override
  void dispose() {
    _animController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    setState(() => _isLoading = true);

    bool success = await AuthService.login(_emailController.text, _passwordController.text);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF8B5CF6), 
          content: Text('Berhasil masuk. Selamat datang kembali! 🚀', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => const DashboardScreen(),
          transitionDuration: const Duration(milliseconds: 220),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          }
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade400,
          content: const Text('Gagal masuk. Periksa kembali email dan kata sandi Anda.', style: TextStyle(color: Colors.white)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AuthService.isDarkNotifier,
      builder: (context, isDark, _) {
        return Scaffold(
          backgroundColor: AuthService.bgColor,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned(
                  top: -100,
                  left: -50,
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [Colors.blue.withValues(alpha: isDark ? 0.15 : 0.10), Colors.transparent]),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -150,
                  right: -50,
                  child: Container(
                    width: 350,
                    height: 350,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.15 : 0.10), Colors.transparent]),
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 12,
                  child: IconButton(
                    icon: Icon(Icons.dns_rounded, color: AuthService.textSecondary),
                    tooltip: 'Atur IP Server Laptop',
                    onPressed: () => AuthService.showServerConfigDialog(context),
                  ),
                ),

                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: SlideTransition(
                        position: _slideAnimation,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(colors: [Color(0xFF60A5FA), Color(0xFF8B5CF6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                                boxShadow: [BoxShadow(color: const Color(0xFF8B5CF6).withValues(alpha: 0.4), blurRadius: 25, offset: const Offset(0, 10))],
                              ),
                              child: const Center(child: Icon(Icons.rocket_launch_rounded, size: 40, color: Colors.white)),
                            ),
                            const SizedBox(height: 24),

                            Text('TugasPintar', style: TextStyle(color: AuthService.textPrimary, fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                            const SizedBox(height: 8),
                            Text(
                              'Atur, pantau, dan selesaikan semua tugas Anda\ndengan lebih mudah dan terstruktur.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AuthService.textSecondary, fontSize: 15, height: 1.5),
                            ),
                            const SizedBox(height: 40),

                            ClipRRect(
                              borderRadius: BorderRadius.circular(32),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                                child: Container(
                                  padding: const EdgeInsets.all(28),
                                  decoration: BoxDecoration(
                                    color: AuthService.cardColor,
                                    borderRadius: BorderRadius.circular(32),
                                    border: Border.all(color: AuthService.borderColor, width: 1.5),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Alamat Email', style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      TextField(
                                        controller: _emailController,
                                        keyboardType: TextInputType.emailAddress,
                                        style: TextStyle(color: AuthService.textPrimary, fontSize: 15),
                                        decoration: InputDecoration(
                                          filled: true,
                                          fillColor: AuthService.inputColor,
                                          prefixIcon: Icon(Icons.email_outlined, color: AuthService.textSecondary, size: 22),
                                          hintText: 'nama@email.com',
                                          hintStyle: TextStyle(color: AuthService.textHint),
                                          contentPadding: const EdgeInsets.symmetric(vertical: 16),
                                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AuthService.borderColor)),
                                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5)),
                                        ),
                                      ),
                                      const SizedBox(height: 20),

                                      Text('Kata Sandi', style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      TextField(
                                        controller: _passwordController,
                                        style: TextStyle(color: AuthService.textPrimary, fontSize: 15),
                                        obscureText: !_isPasswordVisible,
                                        decoration: InputDecoration(
                                          filled: true,
                                          fillColor: AuthService.inputColor,
                                          prefixIcon: Icon(Icons.lock_outline_rounded, color: AuthService.textSecondary, size: 22),
                                          suffixIcon: IconButton(
                                            icon: Icon(_isPasswordVisible ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: AuthService.textSecondary, size: 22),
                                            onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                                          ),
                                          hintText: '••••••••',
                                          hintStyle: TextStyle(color: AuthService.textHint),
                                          contentPadding: const EdgeInsets.symmetric(vertical: 16),
                                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AuthService.borderColor)),
                                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5)),
                                        ),
                                      ),
                                      const SizedBox(height: 12),

                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton(
                                          onPressed: () {},
                                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(50, 30), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                          child: const Text('Lupa Sandi?', style: TextStyle(color: Color(0xFF0EA5E9), fontSize: 13, fontWeight: FontWeight.w700)),
                                        ),
                                      ),
                                      const SizedBox(height: 32),

                                      _isLoading
                                          ? const Center(child: CircularProgressIndicator(color: Color(0xFF8B5CF6)))
                                          : Container(
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(16),
                                                boxShadow: [BoxShadow(color: const Color(0xFF8B5CF6).withValues(alpha: 0.4), blurRadius: 15, offset: const Offset(0, 5))],
                                              ),
                                              child: ElevatedButton(
                                                onPressed: _handleLogin,
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: const Color(0xFF8B5CF6),
                                                  foregroundColor: Colors.white,
                                                  elevation: 0,
                                                  minimumSize: const Size(double.infinity, 55),
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                                ),
                                                child: const Text('Masuk ke Akun', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                              ),
                                            ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 32),

                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text("Belum memiliki akun? ", style: TextStyle(color: AuthService.textSecondary, fontSize: 14)),
                                GestureDetector(
                                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const RegisterScreen())),
                                  child: const Text('Daftar Sekarang', style: TextStyle(color: Color(0xFF0EA5E9), fontSize: 14, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}