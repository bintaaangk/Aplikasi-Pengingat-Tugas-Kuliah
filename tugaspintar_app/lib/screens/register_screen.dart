import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/auth_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  bool _isLoading = false;
  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;

  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _slideAnimation = Tween<Offset>(begin: const Offset(0, 0.10), end: Offset.zero).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic));

    _animController.forward();
    // Siapkan koneksi server di background saat halaman dibuka agar klik Daftar langsung instan
    AuthService.initBaseUrl();
  }

  @override
  void dispose() {
    _animController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    final String name = _nameController.text.trim();
    final String email = _emailController.text.trim().toLowerCase();
    final String password = _passwordController.text;
    final String confirmPassword = _confirmController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Mohon lengkapi semua data pendaftaran.'),
          backgroundColor: Colors.red.shade400,
        ),
      );
      return;
    }

    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Kata sandi minimal harus 6 karakter!'),
          backgroundColor: Colors.red.shade400,
        ),
      );
      return;
    }

    if (password != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Konfirmasi kata sandi tidak cocok!'),
          backgroundColor: Colors.red.shade400,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      await AuthService.initBaseUrl();
      http.Response response;
      final String cleanUrl = AuthService.baseUrl.replaceAll(' ', '').trim();
      try {
        response = await http
            .post(
              Uri.parse('$cleanUrl/register'),
              headers: AuthService.getHeaders(null, isJson: true),
              body: jsonEncode({
                'name': name,
                'email': email,
                'password': password,
                'password_confirmation': confirmPassword,
              }),
            )
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        // Jika gagal konek, scan ulang otomatis lalu coba lagi
        await AuthService.initBaseUrl(forceScan: true);
        final String retryUrl = AuthService.baseUrl.replaceAll(' ', '').trim();
        response = await http
            .post(
              Uri.parse('$retryUrl/register'),
              headers: AuthService.getHeaders(null, isJson: true),
              body: jsonEncode({
                'name': name,
                'email': email,
                'password': password,
                'password_confirmation': confirmPassword,
              }),
            )
            .timeout(const Duration(seconds: 12));
      }

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (response.statusCode == 200 || response.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF8B5CF6),
            content: Text(
              'Registrasi Berhasil! Silakan masuk dengan akun Anda. 🎉',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            duration: Duration(seconds: 4),
          ),
        );
        Navigator.pop(context);
      } else {
        String pesanError = 'Registrasi gagal (Status ${response.statusCode}).';
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map) {
            if (decoded['errors'] is Map && (decoded['errors'] as Map).isNotEmpty) {
              final firstErr = (decoded['errors'] as Map).values.first;
              if (firstErr is List && firstErr.isNotEmpty) {
                pesanError = firstErr.first.toString();
              }
            } else if (decoded['message'] != null) {
              final String msg = decoded['message'].toString();
              if (msg.contains('SQLSTATE') || msg.contains('pooler.supabase.com')) {
                pesanError = 'Gagal terhubung ke Database Cloud (Wi-Fi ini memblokir koneksi database port 5432 atau koneksi penuh).';
              } else {
                pesanError = msg;
              }
            }
          }
        } catch (_) {}

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(pesanError),
            backgroundColor: Colors.red.shade400,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Tidak dapat terhubung ke server (${AuthService.baseUrl}). Pastikan JALANKAN_SERVER_NGROK.bat di laptop sedang aktif dan HP terhubung internet.',
            ),
            backgroundColor: Colors.red.shade400,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AuthService.isDarkNotifier,
      builder: (context, isDark, _) {
        return Scaffold(
          backgroundColor: AuthService.bgColor,
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_ios_new_rounded, color: AuthService.textPrimary),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: SafeArea(
            child: Stack(
              children: [
                Positioned(
                  top: -100,
                  right: -50,
                  child: Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.15 : 0.10), Colors.transparent]),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -100,
                  left: -50,
                  child: Container(
                    width: 350,
                    height: 350,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [Colors.blue.withValues(alpha: isDark ? 0.15 : 0.10), Colors.transparent]),
                    ),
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
                              width: 70,
                              height: 70,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(colors: [Color(0xFF60A5FA), Color(0xFF8B5CF6)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                                boxShadow: [BoxShadow(color: const Color(0xFF8B5CF6).withValues(alpha: 0.4), blurRadius: 20, offset: const Offset(0, 8))],
                              ),
                              child: const Center(child: Icon(Icons.person_add_alt_1_rounded, size: 36, color: Colors.white)),
                            ),
                            const SizedBox(height: 24),

                            Text('Buat Akun Baru', style: TextStyle(color: AuthService.textPrimary, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
                            const SizedBox(height: 8),
                            Text(
                              'Bergabunglah untuk memantau produktivitas\ndan semua jadwal Anda dengan mudah.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AuthService.textSecondary, fontSize: 14, height: 1.5),
                            ),
                            const SizedBox(height: 36),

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
                                      Text('Nama Lengkap', style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      _buildInputField(controller: _nameController, icon: Icons.person_outline_rounded, hintText: 'Masukkan nama lengkap'),
                                      const SizedBox(height: 20),

                                      Text('Alamat Email', style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      _buildInputField(controller: _emailController, icon: Icons.email_outlined, hintText: 'nama@email.com', keyboardType: TextInputType.emailAddress),
                                      const SizedBox(height: 20),

                                      Text('Kata Sandi', style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      _buildPasswordField(
                                        controller: _passwordController,
                                        isVisible: _isPasswordVisible,
                                        hintText: 'Minimal 8 karakter',
                                        onToggleVisibility: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
                                      ),
                                      const SizedBox(height: 20),

                                      Text('Konfirmasi Kata Sandi', style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold)),
                                      const SizedBox(height: 8),
                                      _buildPasswordField(
                                        controller: _confirmController,
                                        isVisible: _isConfirmPasswordVisible,
                                        hintText: 'Ulangi kata sandi',
                                        onToggleVisibility: () => setState(() => _isConfirmPasswordVisible = !_isConfirmPasswordVisible),
                                      ),
                                      const SizedBox(height: 36),

                                      _isLoading
                                          ? const Center(child: CircularProgressIndicator(color: Color(0xFF8B5CF6)))
                                          : Container(
                                              decoration: BoxDecoration(
                                                borderRadius: BorderRadius.circular(16),
                                                boxShadow: [BoxShadow(color: const Color(0xFF8B5CF6).withValues(alpha: 0.4), blurRadius: 15, offset: const Offset(0, 5))],
                                              ),
                                              child: ElevatedButton(
                                                onPressed: _handleRegister,
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: const Color(0xFF8B5CF6),
                                                  foregroundColor: Colors.white,
                                                  elevation: 0,
                                                  minimumSize: const Size(double.infinity, 55),
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                                ),
                                                child: const Text('Daftar Sekarang', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
                                Text("Sudah memiliki akun? ", style: TextStyle(color: AuthService.textSecondary, fontSize: 14)),
                                GestureDetector(
                                  onTap: () => Navigator.pop(context),
                                  child: const Text('Masuk di sini', style: TextStyle(color: Color(0xFF0EA5E9), fontSize: 14, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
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

  Widget _buildInputField({
    required TextEditingController controller,
    required IconData icon,
    required String hintText,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      style: TextStyle(color: AuthService.textPrimary, fontSize: 15),
      decoration: InputDecoration(
        filled: true,
        fillColor: AuthService.inputColor,
        prefixIcon: Icon(icon, color: AuthService.textSecondary, size: 22),
        hintText: hintText,
        hintStyle: TextStyle(color: AuthService.textHint),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AuthService.borderColor)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5)),
      ),
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required bool isVisible,
    required String hintText,
    required VoidCallback onToggleVisibility,
  }) {
    return TextField(
      controller: controller,
      obscureText: !isVisible,
      style: TextStyle(color: AuthService.textPrimary, fontSize: 15),
      decoration: InputDecoration(
        filled: true,
        fillColor: AuthService.inputColor,
        prefixIcon: Icon(Icons.lock_outline_rounded, color: AuthService.textSecondary, size: 22),
        suffixIcon: IconButton(
          icon: Icon(isVisible ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: AuthService.textSecondary, size: 22),
          onPressed: onToggleVisibility,
        ),
        hintText: hintText,
        hintStyle: TextStyle(color: AuthService.textHint),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AuthService.borderColor)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5)),
      ),
    );
  }
}
