import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/alarm_service.dart';
import 'login_screen.dart';
import 'dashboard_screen.dart';
import 'matkul_screen.dart';
import 'riwayat_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _namaUser = 'marno';
  String _statusUser = 'Mahasiswa Aktif';
  String? _fotoProfilPath;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _muatDataProfil();
  }

  Future<void> _muatDataProfil() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final String? savedPhoto = prefs.getString('user_profile_photo');
    setState(() {
      _namaUser = prefs.getString('user_name') ?? 'marno';
      _statusUser = prefs.getString('user_prodi') ?? 'Mahasiswa Aktif';
      if (savedPhoto != null && savedPhoto.isNotEmpty && File(savedPhoto).existsSync()) {
        _fotoProfilPath = savedPhoto;
      } else {
        _fotoProfilPath = null;
      }
    });
  }

  Future<void> _pilihFotoProfil(ImageSource source) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
      );
      if (picked != null && mounted) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_profile_photo', picked.path);
        setState(() {
          _fotoProfilPath = picked.path;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AuthService.tr(
                'Foto profil berhasil diperbarui! ✨',
                'Profile photo updated successfully! ✨',
                'تم تحديث الصورة الشخصية بنجاح! ✨',
              )),
              backgroundColor: const Color(0xFF10B981),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _hapusFotoProfil() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('user_profile_photo');
    if (mounted) {
      setState(() => _fotoProfilPath = null);
    }
  }

  void _pindahScreen(BuildContext context, Widget screen) {
    FocusScope.of(context).unfocus();
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (context, a1, a2) => screen,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
  }

  String _ambilHurufAwal(String nama) {
    final trimmed = nama.trim();
    if (trimmed.isEmpty) return 'M';
    return trimmed[0].toUpperCase();
  }

  void _bukaModalEditProfil() {
    final namaCtrl = TextEditingController(text: _namaUser);
    final statusCtrl = TextEditingController(text: _statusUser);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          decoration: BoxDecoration(
            color: AuthService.cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
            left: 24,
            right: 24,
            top: 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 5,
                    decoration: BoxDecoration(color: Colors.grey.shade500, borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  AuthService.tr('Edit Profil Saya', 'Edit My Profile', 'تعديل ملفي الشخصي'),
                  style: TextStyle(color: AuthService.textPrimary, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 18),

                // --- PILIH FOTO PROFIL DARI GALERI / KAMERA ---
                Text(
                  AuthService.tr('Foto Profil', 'Profile Photo', 'الصورة الشخصية'),
                  style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0EA5E9),
                          side: const BorderSide(color: Color(0xFF0EA5E9)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _pilihFotoProfil(ImageSource.gallery);
                        },
                        icon: const Icon(Icons.photo_library_rounded, size: 20),
                        label: Text(
                          AuthService.tr('Pilih Galeri', 'From Gallery', 'من المعرض'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF8B5CF6),
                          side: const BorderSide(color: Color(0xFF8B5CF6)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _pilihFotoProfil(ImageSource.camera);
                        },
                        icon: const Icon(Icons.camera_alt_rounded, size: 20),
                        label: Text(
                          AuthService.tr('Kamera', 'Camera', 'الكاميرا'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_fotoProfilPath != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        _hapusFotoProfil();
                      },
                      icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 18),
                      label: Text(
                        AuthService.tr('Hapus Foto Profil', 'Remove Photo', 'حذف الصورة'),
                        style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                Text(
                  AuthService.tr('Nama Panggilan / Lengkap', 'Full Name / Nickname', 'الاسم الكامل'),
                  style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: namaCtrl,
                  style: TextStyle(color: AuthService.textPrimary),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AuthService.inputColor,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AuthService.borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AuthService.borderColor)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  AuthService.tr('Status Mahasiswa', 'Student Status', 'حالة الطالب'),
                  style: TextStyle(color: AuthService.textSecondary, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: statusCtrl,
                  style: TextStyle(color: AuthService.textPrimary),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AuthService.inputColor,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AuthService.borderColor)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AuthService.borderColor)),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B5CF6),
                    minimumSize: const Size(double.infinity, 52),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () async {
                    final namaBaru = namaCtrl.text.trim();
                    final statusBaru = statusCtrl.text.trim();
                    if (namaBaru.isNotEmpty) {
                      FocusScope.of(sheetCtx).unfocus();
                      Navigator.pop(sheetCtx);
                      SharedPreferences prefs = await SharedPreferences.getInstance();
                      await prefs.setString('user_name', namaBaru);
                      await prefs.setString('user_prodi', statusBaru.isEmpty ? 'Mahasiswa Aktif' : statusBaru);
                      if (mounted) {
                        setState(() {
                          _namaUser = namaBaru;
                          _statusUser = statusBaru.isEmpty ? 'Mahasiswa Aktif' : statusBaru;
                        });
                      }
                    }
                  },
                  child: Text(
                    AuthService.tr('Simpan Profil', 'Save Profile', 'حفظ الملف الشخصي'),
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _bukaBantuanFAQ() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: AuthService.cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 5,
                decoration: BoxDecoration(color: Colors.grey.shade500, borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 20),
            Text('Bantuan & FAQ 💡', style: TextStyle(color: AuthService.textPrimary, fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Text(
              '1. Bagaimana cara menambah tugas?\nKetuk tombol + berwarna ungu di tengah bawah untuk membuka halaman Tambah Tugas Baru.\n\n'
              '2. Bagaimana cara menyelesaikan tugas?\nBuka tugas di Beranda, klik Mulai Kerjakan, lalu unggah foto bukti dan laporan pengerjaan.\n\n'
              '3. Bagaimana cara mengganti Mode Terang/Gelap?\nBuka menu Pengaturan Aplikasi lalu aktifkan atau matikan saklar Mode Gelap.',
              style: TextStyle(color: AuthService.textSecondary, fontSize: 13.5, height: 1.5),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8B5CF6),
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Mengerti', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _lakukanLogout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuthService.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: AuthService.borderColor)),
        title: Text('Keluar Akun?', style: TextStyle(color: AuthService.textPrimary, fontWeight: FontWeight.bold)),
        content: Text('Apakah kamu yakin ingin keluar dari akun ini?', style: TextStyle(color: AuthService.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: TextStyle(color: AuthService.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              AuthService.clearCache();
              SharedPreferences prefs = await SharedPreferences.getInstance();
              await prefs.remove('token');
              if (mounted) {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const LoginScreen()));
              }
            },
            child: const Text('Keluar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(IconData icon, String label, bool isActive, VoidCallback onTap) {
    final Color color = isActive ? const Color(0xFF0EA5E9) : AuthService.textMuted;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: isActive ? FontWeight.bold : FontWeight.normal)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.appListenables,
      builder: (context, _) {
        final bool isDark = AuthService.isDarkMode;
        final int totalTugas = AuthService.ramTugas.length;
        final int tugasSelesai = AuthService.ramTugas.where((t) => t['status'] == 'Selesai').length;
        final int tugasPending = AuthService.ramTugas.where((t) => t['status'] != 'Selesai').length;

        return Scaffold(
          backgroundColor: AuthService.bgColor,
          floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
          floatingActionButton: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: FloatingActionButton(
              heroTag: null,
              backgroundColor: const Color(0xFF8B5CF6),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: const CircleBorder(),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const TambahTugasScreen()),
                );
                if (mounted) setState(() {});
              },
              child: const Icon(Icons.add_rounded, size: 36),
            ),
          ),
          bottomNavigationBar: BottomAppBar(
            color: AuthService.navColor,
            shape: const CircularNotchedRectangle(),
            notchMargin: 8,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(Icons.home_rounded, AuthService.tr('Beranda', 'Home', 'الرئيسية'), false, () => _pindahScreen(context, const DashboardScreen())),
                _buildNavItem(Icons.book_rounded, AuthService.tr('Matkul', 'Courses', 'المواد'), false, () => _pindahScreen(context, const MatkulScreen())),
                const SizedBox(width: 40),
                _buildNavItem(Icons.check_box_rounded, AuthService.tr('Riwayat', 'History', 'السجل'), false, () => _pindahScreen(context, const RiwayatScreen())),
                _buildNavItem(Icons.person_rounded, AuthService.tr('Profil', 'Profile', 'الملف'), true, () {}),
              ],
            ),
          ),
          body: Stack(
            children: [
              Positioned(
                top: 120,
                left: -90,
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.22 : 0.12),
                  ),
                ),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        AuthService.tr('Profil Saya', 'My Profile', 'ملفي الشخصي'),
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 24),

                      // --- AVATAR BULAT DENGAN FOTO GALERI & TOMBOL EDIT UNGU ---
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          GestureDetector(
                            onTap: () => _pilihFotoProfil(ImageSource.gallery),
                            child: Container(
                              width: 110,
                              height: 110,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark ? const Color(0xFF102A36) : Colors.white,
                                border: Border.all(color: const Color(0xFF0EA5E9), width: 2),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
                                    blurRadius: 22,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: (_fotoProfilPath != null && File(_fotoProfilPath!).existsSync())
                                  ? ClipOval(
                                      child: Image.file(
                                        File(_fotoProfilPath!),
                                        fit: BoxFit.cover,
                                        width: 110,
                                        height: 110,
                                      ),
                                    )
                                  : Center(
                                      child: Text(
                                        _ambilHurufAwal(_namaUser),
                                        style: TextStyle(
                                          color: AuthService.textPrimary,
                                          fontSize: 42,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          GestureDetector(
                            onTap: _bukaModalEditProfil,
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: const BoxDecoration(
                                color: Color(0xFF8B5CF6),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.edit_rounded, color: Colors.white, size: 18),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _namaUser,
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00E676).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _statusUser == 'Mahasiswa Aktif'
                              ? AuthService.tr('Mahasiswa Aktif', 'Active Student', 'طالب نشط')
                              : _statusUser,
                          style: const TextStyle(color: Color(0xFF00E676), fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // --- KARTU 3 STATISTIK (TOTAL | SELESAI | PENDING) ---
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
                        decoration: BoxDecoration(
                          color: AuthService.cardColor,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AuthService.borderColor),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05), blurRadius: 12, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  children: [
                                    Text('$totalTugas', style: const TextStyle(color: Color(0xFF0EA5E9), fontSize: 26, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 4),
                                    Text(AuthService.tr('Total', 'Total', 'المجموع'), style: TextStyle(color: AuthService.textSecondary, fontSize: 12)),
                                  ],
                                ),
                              ),
                              VerticalDivider(color: AuthService.dividerColor, thickness: 1, width: 1),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text('$tugasSelesai', style: const TextStyle(color: Color(0xFF22C55E), fontSize: 26, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 4),
                                    Text(AuthService.tr('Selesai', 'Completed', 'مكتمل'), style: TextStyle(color: AuthService.textSecondary, fontSize: 12)),
                                  ],
                                ),
                              ),
                              VerticalDivider(color: AuthService.dividerColor, thickness: 1, width: 1),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text('$tugasPending', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 26, fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 4),
                                    Text(AuthService.tr('Pending', 'Pending', 'قيد الانتظار'), style: TextStyle(color: AuthService.textSecondary, fontSize: 12)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // --- PENGATURAN DAN LAINNYA ---
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          AuthService.tr('Pengaturan dan Lainnya', 'Settings & More', 'الإعدادات والمزيد'),
                          style: TextStyle(color: AuthService.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 12),

                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AuthService.cardColor,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AuthService.borderColor),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05), blurRadius: 12, offset: const Offset(0, 4)),
                          ],
                        ),
                        child: Column(
                          children: [
                            _buildMenuRow(
                              icon: Icons.settings,
                              iconColor: const Color(0xFF0EA5E9),
                              title: AuthService.tr('Pengaturan Aplikasi', 'App Settings', 'إعدادات التطبيق'),
                              titleColor: AuthService.textPrimary,
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => const PengaturanAplikasiScreen()),
                                );
                                if (mounted) setState(() {});
                              },
                            ),
                            Divider(height: 1, thickness: 1, color: AuthService.dividerColor),
                            _buildMenuRow(
                              icon: Icons.help_outline_rounded,
                              iconColor: const Color(0xFFF59E0B),
                              title: AuthService.tr('Bantuan & FAQ', 'Help & FAQ', 'المساعدة والأسئلة الشائعة'),
                              titleColor: AuthService.textPrimary,
                              onTap: _bukaBantuanFAQ,
                            ),
                            Divider(height: 1, thickness: 1, color: AuthService.dividerColor),
                            _buildMenuRow(
                              icon: Icons.logout_rounded,
                              iconColor: const Color(0xFFEF4444),
                              title: AuthService.tr('Keluar Akun', 'Log Out', 'تسجيل الخروج'),
                              titleColor: const Color(0xFFEF4444),
                              onTap: _lakukanLogout,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 90),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMenuRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required Color titleColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: titleColor, fontSize: 14.5, fontWeight: FontWeight.bold),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AuthService.textMuted, size: 24),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// HALAMAN PENGATURAN APLIKASI (SESUAI GAMBAR KANAN)
// =============================================================================
class PengaturanAplikasiScreen extends StatefulWidget {
  const PengaturanAplikasiScreen({super.key});

  @override
  State<PengaturanAplikasiScreen> createState() => _PengaturanAplikasiScreenState();
}

class _PengaturanAplikasiScreenState extends State<PengaturanAplikasiScreen> {
  String _suaraAlarm = 'Default/kring';

  @override
  void initState() {
    super.initState();
    _muatPreferensiAlarm();
  }

  @override
  void dispose() {
    AlarmService.stopAlarmSound();
    super.dispose();
  }

  Future<void> _muatPreferensiAlarm() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('suara_alarm');
    if (saved != null && mounted) {
      setState(() => _suaraAlarm = saved);
    }
  }

  void _bukaPemilihSumberAlarm() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Container(
          decoration: BoxDecoration(
            color: AuthService.cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 5,
                    decoration: BoxDecoration(color: Colors.grey.shade500, borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  AuthService.tr('Pilih Suara Alarm', 'Choose Alarm Sound', 'اختر نغمة المنبه'),
                  style: TextStyle(color: AuthService.textPrimary, fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  AuthService.tr(
                    'Pilih dari alarm bawaan HP, file MP3 di HP, atau nada preset aplikasi:',
                    'Choose from phone built-in alarms, MP3 files, or app presets:',
                    'اختر من نغمات الهاتف أو ملف MP3 أو النغمات الافتراضية:',
                  ),
                  style: TextStyle(color: AuthService.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 18),

                // 1. PILIH DARI ALARM BAWAAN HP
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: AuthService.borderColor),
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.phone_android_rounded, color: Color(0xFF0EA5E9)),
                  ),
                  title: Text(
                    AuthService.tr('Pilih dari Alarm Bawaan HP', 'Choose Built-in Phone Alarm', 'اختر من نغمات الهاتف'),
                    style: TextStyle(color: AuthService.textPrimary, fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                  subtitle: Text(
                    AuthService.tr('Buka daftar nada dering & alarm sistem HP', 'Open system alarm & ringtone picker', 'فتح قائمة نغمات النظام'),
                    style: TextStyle(color: AuthService.textSecondary, fontSize: 12),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: AuthService.textMuted),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    final pickedName = await AlarmService.pickSystemRingtone();
                    if (pickedName != null && mounted) {
                      setState(() => _suaraAlarm = pickedName);
                    }
                  },
                ),
                const SizedBox(height: 10),

                // 2. PILIH DARI FILE MP3 / AUDIO DI HP
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: AuthService.borderColor),
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.library_music_rounded, color: Color(0xFF8B5CF6)),
                  ),
                  title: Text(
                    AuthService.tr('Pilih File MP3 / Audio dari HP', 'Choose MP3 / Audio File', 'اختر ملف MP3 / صوتي'),
                    style: TextStyle(color: AuthService.textPrimary, fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                  subtitle: Text(
                    AuthService.tr('Gunakan lagu atau rekaman suara (.mp3, .wav, .m4a)', 'Use your own music or audio file (.mp3, .wav)', 'استخدم ملف صوتي أو موسيقى خاصة بك'),
                    style: TextStyle(color: AuthService.textSecondary, fontSize: 12),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: AuthService.textMuted),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    final pickedName = await AlarmService.pickMp3File();
                    if (pickedName != null && mounted) {
                      setState(() => _suaraAlarm = pickedName);
                    }
                  },
                ),
                const SizedBox(height: 18),

                Text(
                  AuthService.tr('Nada Preset Aplikasi', 'App Preset Tones', 'نغمات التطبيق الافتراضية'),
                  style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...['Default/kring', 'Digital Beep', 'Sirine Rewel', 'Lembut/Chime'].map((preset) {
                  final bool isSelected = _suaraAlarm == preset;
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: Icon(
                      isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                      color: isSelected ? const Color(0xFF7C4DFF) : AuthService.textMuted,
                    ),
                    title: Text(
                      preset,
                      style: TextStyle(
                        color: AuthService.textPrimary,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      await AlarmService.selectPresetSound(preset);
                      if (mounted) {
                        setState(() => _suaraAlarm = preset);
                      }
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _hapusSemuaRiwayat() async {
    final selesaiList = AuthService.ramTugas.where((t) => t['status'] == 'Selesai').toList();
    if (selesaiList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada riwayat tugas selesai untuk dihapus.'), behavior: SnackBarBehavior.floating),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuthService.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: AuthService.borderColor)),
        title: Text('Hapus Semua Riwayat?', style: TextStyle(color: AuthService.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'Semua tugas yang sudah selesai (${selesaiList.length} tugas) akan dihapus secara permanen.',
          style: TextStyle(color: AuthService.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: TextStyle(color: AuthService.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              SharedPreferences prefs = await SharedPreferences.getInstance();
              String? token = prefs.getString('token');

              AuthService.ramTugas.removeWhere((t) => t['status'] == 'Selesai');
              if (mounted) setState(() {});

              for (final item in selesaiList) {
                try {
                  await http
                      .delete(
                        Uri.parse('${AuthService.baseUrl}/tugas/${item['id']}'),
                        headers: AuthService.getHeaders(token),
                      )
                      .timeout(const Duration(seconds: 8));
                } catch (_) {}
              }

              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Semua riwayat tugas selesai telah dihapus.'),
                  backgroundColor: Color(0xFFEF4444),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Hapus Semua', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.appListenables,
      builder: (context, _) {
        final bool isDark = AuthService.isDarkMode;
        final String currentLang = ['IND', 'ENG', 'ARB'].contains(AuthService.lang) ? AuthService.lang : 'IND';

        return Scaffold(
          backgroundColor: AuthService.bgColor,
          body: Stack(
            children: [
              Positioned(
                top: -40,
                left: -40,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.22 : 0.12),
                  ),
                ),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // --- HEADER PENGATURAN ---
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark ? const Color(0xFF102A36) : Colors.white,
                                border: Border.all(color: AuthService.borderColor),
                              ),
                              child: Icon(Icons.chevron_left_rounded, color: AuthService.textPrimary, size: 28),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            AuthService.tr('Pengaturan', 'Settings', 'الإعدادات'),
                            style: TextStyle(color: AuthService.textPrimary, fontSize: 22, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),

                      // --- SECTION: TAMPILAN ---
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 10),
                        child: Text(
                          AuthService.tr('Tampilan', 'Appearance', 'المظهر'),
                          style: TextStyle(color: AuthService.textSecondary, fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AuthService.cardColor,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AuthService.borderColor),
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                              child: Row(
                                children: [
                                  Icon(Icons.nightlight_round, color: AuthService.textMuted, size: 26),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          AuthService.tr('Mode Gelap', 'Dark Mode', 'الوضع الداكن'),
                                          style: TextStyle(color: AuthService.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          AuthService.tr('Ubah tema antarmuka aplikasi', 'Switch app interface theme', 'تغيير مظهر واجهة التطبيق'),
                                          style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: isDark,
                                    activeThumbColor: Colors.white,
                                    activeTrackColor: const Color(0xFF8B5CF6),
                                    onChanged: (val) {
                                      AuthService.toggleDarkMode(val);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            Divider(height: 1, thickness: 1, color: AuthService.dividerColor),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                              child: Row(
                                children: [
                                  Icon(Icons.language_rounded, color: AuthService.textMuted, size: 26),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          AuthService.tr('Bahasa Aplikasi', 'App Language', 'لغة التطبيق'),
                                          style: TextStyle(color: AuthService.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          AuthService.tr('Pilih bahasa pengantar', 'Choose display language', 'اختر لغة العرض'),
                                          style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: currentLang,
                                      dropdownColor: AuthService.cardColor,
                                      icon: Icon(Icons.keyboard_arrow_down_rounded, color: AuthService.textSecondary),
                                      style: TextStyle(color: AuthService.textPrimary, fontSize: 13, fontWeight: FontWeight.bold),
                                      items: const [
                                        DropdownMenuItem(value: 'IND', child: Text('🇮🇩 IND')),
                                        DropdownMenuItem(value: 'ENG', child: Text('🇬🇧 ENG')),
                                        DropdownMenuItem(value: 'ARB', child: Text('🇸🇦 ARB')),
                                      ],
                                      onChanged: (val) {
                                        if (val != null) {
                                          AuthService.setLanguage(val);
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // --- SECTION: SUARA ALARM ---
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 10),
                        child: Text(
                          AuthService.tr('Suara Alarm', 'Alarm Sound', 'صوت المنبه'),
                          style: TextStyle(color: AuthService.textSecondary, fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AuthService.cardColor,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AuthService.borderColor),
                        ),
                        child: Column(
                          children: [
                            InkWell(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                              onTap: _bukaPemilihSumberAlarm,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                                child: Row(
                                  children: [
                                    Icon(Icons.music_note_rounded, color: AuthService.textMuted, size: 26),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            AuthService.tr('Suara Alarm', 'Alarm Sound', 'نغمة المنبه'),
                                            style: TextStyle(color: AuthService.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            AuthService.tr('Pilih alarm HP / MP3 / nada pengingat', 'Choose phone alarm / MP3 / preset', 'اختر نغمة الهاتف أو ملف MP3'),
                                            style: TextStyle(color: AuthService.textSecondary, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              _suaraAlarm,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(color: AuthService.textPrimary, fontSize: 12.5, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(Icons.keyboard_arrow_down_rounded, color: AuthService.textSecondary),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Divider(height: 1, thickness: 1, color: AuthService.dividerColor),
                            ValueListenableBuilder<bool>(
                              valueListenable: AlarmService.isPlayingPreview,
                              builder: (context, isPlaying, _) {
                                return InkWell(
                                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
                                  onTap: () async {
                                    await AlarmService.toggleTestAlarmSound(durationMs: 8000);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isPlaying ? Icons.volume_up_rounded : Icons.headphones_rounded,
                                          color: isPlaying ? const Color(0xFF10B981) : const Color(0xFF7C4DFF),
                                          size: 24,
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                isPlaying
                                                    ? AuthService.tr('Hentikan Tes Suara Alarm', 'Stop Alarm Sound Test', 'إيقاف تجربة الصوت')
                                                    : AuthService.tr('Tes Bunyi Suara Alarm', 'Test Alarm Sound', 'تجربة صوت المنبه'),
                                                style: TextStyle(
                                                  color: isPlaying ? const Color(0xFF10B981) : const Color(0xFF7C4DFF),
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                AuthService.tr(
                                                  'Dengarkan suara alarm pilihanmu ($_suaraAlarm)',
                                                  'Listen to your selected alarm ($_suaraAlarm)',
                                                  'استمع إلى نغمة المنبه المختارة ($_suaraAlarm)',
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(color: AuthService.textSecondary, fontSize: 12),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          isPlaying ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                                          color: isPlaying ? const Color(0xFF10B981) : const Color(0xFF7C4DFF),
                                          size: 28,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // --- SECTION: MANAJEMEN DATA ---
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 10),
                        child: Text(
                          AuthService.tr('Manajemen Data', 'Data Management', 'إدارة البيانات'),
                          style: TextStyle(color: AuthService.textSecondary, fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      GestureDetector(
                        onTap: _hapusSemuaRiwayat,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                          decoration: BoxDecoration(
                            color: AuthService.cardColor,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AuthService.borderColor),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEF4444).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 24),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AuthService.tr('Hapus Semua Riwayat', 'Clear All History', 'مسح كل السجل'),
                                      style: const TextStyle(color: Color(0xFFEF4444), fontSize: 15, fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      AuthService.tr('Hapus permanen tugas yang sudah selesai', 'Permanently delete completed tasks', 'حذف المهام المكتملة نهائياً'),
                                      style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // --- SECTION: TENTANG APLIKASI ---
                      Padding(
                        padding: const EdgeInsets.only(left: 8, bottom: 10),
                        child: Text(
                          AuthService.tr('Tentang Aplikasi', 'About App', 'حول التطبيق'),
                          style: TextStyle(color: AuthService.textSecondary, fontSize: 13.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AuthService.cardColor,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AuthService.borderColor),
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline_rounded, color: AuthService.textPrimary, size: 24),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Text(
                                      AuthService.tr('Versi Aplikasi', 'App Version', 'إصدار التطبيق'),
                                      style: TextStyle(color: AuthService.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  Text('v1.0.0 (Release)', style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5)),
                                ],
                              ),
                            ),
                            Divider(height: 1, thickness: 1, color: AuthService.dividerColor),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                              child: Row(
                                children: [
                                  Icon(Icons.code_rounded, color: AuthService.textPrimary, size: 24),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Text(
                                      AuthService.tr('Pengembang', 'Developer', 'المطور'),
                                      style: TextStyle(color: AuthService.textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  Text(
                                    AuthService.tr('Mahasiswa IT PNB', 'IT Student PNB', 'طالب تقنية المعلومات PNB'),
                                    style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
