import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import 'dashboard_screen.dart';
import 'matkul_screen.dart';
import 'settings_screen.dart';
import 'detail_riwayat_screen.dart';

class RiwayatScreen extends StatefulWidget {
  const RiwayatScreen({super.key});

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> with SingleTickerProviderStateMixin {
  List<dynamic> _semuaTugas = [];
  List<dynamic> _semuaMatkul = [];

  bool _isLoading = true;
  String _filterMatkul = 'Semua';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  late AnimationController _listAnimController;

  @override
  void initState() {
    super.initState();
    _listAnimController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    if (AuthService.ramTugas.isNotEmpty || AuthService.ramMatkul.isNotEmpty) {
      _semuaTugas = List.from(AuthService.ramTugas);
      _semuaMatkul = List.from(AuthService.ramMatkul);
      _isLoading = false;
      _listAnimController.forward(from: 0.0);
    }
    _inisialisasiData();
  }

  @override
  void dispose() {
    _listAnimController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _pindahScreen(BuildContext context, Widget screen) {
    FocusScope.of(context).unfocus();
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => screen,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
  }

  Future<void> _inisialisasiData() async {
    if (_semuaTugas.isEmpty && _semuaMatkul.isEmpty) {
      setState(() => _isLoading = true);
    }
    await _ambilDataMatkul();
    await _ambilDataTugas();
    if (mounted && _listAnimController.value == 0.0) {
      _listAnimController.forward(from: 0.0);
    }
  }

  Future<void> _ambilDataTugas() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');
    try {
      final cleanUrl = AuthService.baseUrl.replaceAll(' ', '').trim();
      final response = await http
          .get(
            Uri.parse('$cleanUrl/tugas'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        AuthService.ramTugas = jsonDecode(response.body)['data'] ?? [];
        if (mounted) {
          setState(() {
            _semuaTugas = List.from(AuthService.ramTugas);
            _isLoading = false;
          });
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _ambilDataMatkul() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');
    try {
      final cleanUrl = AuthService.baseUrl.replaceAll(' ', '').trim();
      final response = await http
          .get(
            Uri.parse('$cleanUrl/mata-kuliah'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        AuthService.ramMatkul = jsonDecode(response.body)['data'] ?? [];
        if (mounted) setState(() => _semuaMatkul = List.from(AuthService.ramMatkul));
      }
    } catch (e) {
      debugPrint('Error Matkul: $e');
    }
  }

  void _konfirmasiHapus(int id) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AuthService.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: AuthService.borderColor)),
        title: Row(
          children: [
            const Icon(Icons.delete_sweep_rounded, color: Color(0xFFEF4444), size: 26),
            const SizedBox(width: 10),
            Text(
              AuthService.tr('Hapus Riwayat?', 'Delete History?', 'حذف السجل؟'),
              style: TextStyle(color: AuthService.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          AuthService.tr(
            'Apakah kamu yakin ingin menghapus riwayat tugas ini secara permanen? Data dan bukti yang telah tersimpan tidak dapat dikembalikan.',
            'Are you sure you want to permanently delete this task history? Uploaded data and proof cannot be restored.',
            'هل أنت متأكد من حذف سجل هذه المهمة نهائياً؟ لا يمكن استعادة البيانات والإثباتات المرفوعة.',
          ),
          style: TextStyle(color: AuthService.textSecondary, fontSize: 13.5, height: 1.5),
        ),
        actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              AuthService.tr('Batal', 'Cancel', 'إلغاء'),
              style: TextStyle(color: AuthService.textSecondary, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              elevation: 0,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _hapusTugas(id);
            },
            child: Text(
              AuthService.tr('Ya, Hapus', 'Yes, Delete', 'نعم، احذف'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _hapusTugas(int id) async {
    final idx = _semuaTugas.indexWhere((t) => t['id'] == id);
    if (idx == -1) return;
    final deletedItem = _semuaTugas[idx];
    setState(() {
      _semuaTugas.removeWhere((t) => t['id'] == id);
      AuthService.ramTugas = List.from(_semuaTugas);
    });
    await AuthService.simpanCacheLokal();

    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');
    try {
      final cleanUrl = AuthService.baseUrl.replaceAll(' ', '').trim();
      final response = await http
          .delete(
            Uri.parse('$cleanUrl/tugas/$id'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        if (mounted) {
          setState(() {
            _semuaTugas.insert(0, deletedItem);
            AuthService.ramTugas = List.from(_semuaTugas);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Gagal menghapus di server: ${response.body}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Riwayat tugas berhasil dihapus.', style: TextStyle(color: Colors.white)),
              backgroundColor: Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (_) {
      // Jika offline, item tetap dihapus dari lokal
    }
  }

  Color _getWarnaMatkul(String namaMatkul) {
    for (var matkul in _semuaMatkul) {
      String mentah = (matkul['nama_matkul'] ?? '').toString();
      if (mentah.contains('|')) {
        var parts = mentah.split('|');
        if (parts[0] == namaMatkul) {
          try {
            return Color(int.parse(parts[1], radix: 16));
          } catch (_) {}
        }
      } else if (mentah == namaMatkul) {
        return const Color(0xFF7C4DFF);
      }
    }
    return const Color(0xFF7C4DFF);
  }

  String _formatTanggalSingkat(String? raw) {
    if (raw == null || raw.isEmpty || raw == '-') {
      return AuthService.tr('Tuntas tepat waktu', 'Completed on time', 'مكتملة في الوقت المحدد');
    }
    try {
      final dt = DateTime.parse(raw);
      const bulanId = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
      final jam = dt.hour.toString().padLeft(2, '0');
      final menit = dt.minute.toString().padLeft(2, '0');
      return '${dt.day} ${bulanId[dt.month - 1]} ${dt.year} • $jam:$menit';
    } catch (_) {
      return raw;
    }
  }

  // --- 1. RINGKASAN HERO BANNER MODERN & ELEGAN ---
  Widget _buildSummaryBanner(int totalSelesai, int totalMatkulSelesai) {
    final bool isDark = AuthService.isDarkMode;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF3B1E78), const Color(0xFF1E1B4B)]
              : [const Color(0xFF6D28D9), const Color(0xFF7C4DFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: isDark ? 0.12 : 0.25)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7C4DFF).withValues(alpha: isDark ? 0.35 : 0.25),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned(
              right: -25,
              top: -25,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              right: 25,
              bottom: -35,
              child: Container(
                width: 85,
                height: 85,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 2),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$totalSelesai',
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.0),
                        ),
                        Text(
                          AuthService.tr('Tuntas', 'Done', 'تم'),
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 9.5, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.workspace_premium_rounded, color: Color(0xFF6EE7B7), size: 12),
                              const SizedBox(width: 4),
                              Text(
                                AuthService.tr('PENCAPAIAN TUGAS', 'TASK ACHIEVEMENTS', 'إنجازات المهام'),
                                style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.6),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AuthService.tr(
                            'Hebat! $totalSelesai tugas dari $totalMatkulSelesai mata kuliah sudah tuntas.',
                            'Great! $totalSelesai tasks across $totalMatkulSelesai courses completed.',
                            'رائع! تم إكمال $totalSelesai مهام من $totalMatkulSelesai مواد.',
                          ),
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 12.8, fontWeight: FontWeight.w600, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- 2. KARTU RIWAYAT TUGAS DENGAN STRIP AKSEN WARNA & TIPOGRAFI RAPI ---
  Widget _buildHistoryTaskCard(dynamic tugas) {
    final bool isDark = AuthService.isDarkMode;
    final String namaMatkul = (tugas['sumber'] ?? 'Umum').toString();
    final Color warnaMatkul = _getWarnaMatkul(namaMatkul);
    final String judul = (tugas['judul'] ?? 'Tanpa Judul').toString();
    final String rawLaporan = (tugas['bukti_laporan'] ?? '').toString().trim();
    final String rawDeskripsi = (tugas['deskripsi'] ?? '').toString().trim();
    final String ringkasan = rawLaporan.isNotEmpty
        ? rawLaporan
        : (rawDeskripsi.isNotEmpty && rawDeskripsi != '-'
            ? rawDeskripsi
            : AuthService.tr('Tugas telah diselesaikan dan tersimpan.', 'Task completed and saved.', 'تم إكمال المهمة وحفظها.'));
    final bool adaFoto = ((tugas['local_bukti_foto'] ?? '').toString().trim().isNotEmpty) ||
        ((tugas['bukti_foto'] ?? '').toString().trim().isNotEmpty && tugas['bukti_foto'] != '-');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AuthService.cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuthService.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DetailRiwayatScreen(tugas: tugas, warnaMatkul: warnaMatkul),
                ),
              );
            },
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Strip Aksen Warna Kiri
                  Container(
                    width: 5,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [warnaMatkul, warnaMatkul.withValues(alpha: 0.6)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 15, 14, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // BARIS 1: Tag Mata Kuliah + Tanggal
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: warnaMatkul.withValues(alpha: isDark ? 0.22 : 0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(color: warnaMatkul, shape: BoxShape.circle),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      namaMatkul,
                                      style: TextStyle(
                                        color: warnaMatkul,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AuthService.inputColor,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.schedule_rounded, color: AuthService.textMuted, size: 11.5),
                                    const SizedBox(width: 4),
                                    Text(
                                      _formatTanggalSingkat(tugas['tanggal_deadline']?.toString()),
                                      style: TextStyle(color: AuthService.textMuted, fontSize: 10.5, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // BARIS 2: Judul Tugas
                          Text(
                            judul,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AuthService.textPrimary,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 5),

                          // BARIS 3: Ringkasan Catatan / Instruksi
                          Text(
                            ringkasan,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AuthService.textSecondary,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Divider(height: 1, thickness: 1, color: AuthService.dividerColor),
                          const SizedBox(height: 10),

                          // BARIS 4: Status Selesai + Bukti Foto + Tombol Aksi
                          Row(
                            children: [
                              // Badge Selesai
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.20 : 0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 13),
                                    const SizedBox(width: 4),
                                    Text(
                                      AuthService.tr('Tuntas', 'Completed', 'مكتملة'),
                                      style: const TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),

                              if (adaFoto) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0EA5E9).withValues(alpha: isDark ? 0.20 : 0.10),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.photo_rounded, color: Color(0xFF0EA5E9), size: 13),
                            const SizedBox(width: 4),
                            Text(
                              AuthService.tr('Bukti Foto', 'Photo', 'صورة'),
                              style: const TextStyle(color: Color(0xFF0EA5E9), fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const Spacer(),

                    // Tombol Hapus Riwayat
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      color: AuthService.textMuted,
                      tooltip: AuthService.tr('Hapus', 'Delete', 'حذف'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: () => _konfirmasiHapus(tugas['id']),
                    ),
                    const SizedBox(width: 6),

                    // Chevron Detail
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AuthService.tr('Detail', 'Details', 'التفاصيل'),
                          style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFF7C4DFF), size: 16),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  ),
),
),
),
);
  }

  // --- 3. FILTER PILL CHIP BERSIH ---
  Widget _buildPillButton(String text, bool isSelected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFF7C4DFF) : AuthService.cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? const Color(0xFF7C4DFF) : AuthService.borderColor,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            text,
            style: TextStyle(
              color: isSelected ? Colors.white : AuthService.textSecondary,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(IconData icon, String label, bool isSelected, VoidCallback onTap) {
    final Color color = isSelected ? const Color(0xFF7C4DFF) : AuthService.textMuted;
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
            const SizedBox(height: 3),
            Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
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
        String getCleanName(dynamic raw) {
          final str = (raw ?? '').toString();
          return str.contains('|') ? str.split('|')[0] : str;
        }

        List tugasSelesaiSemua = _semuaTugas.where((t) => t['status'] == 'Selesai').toList();
        if (_searchQuery.isNotEmpty) {
          tugasSelesaiSemua = tugasSelesaiSemua
              .where((t) => (t['judul'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase()))
              .toList();
        }
        List tugasTampil = _filterMatkul == 'Semua'
            ? tugasSelesaiSemua
            : tugasSelesaiSemua.where((t) => t['sumber'] == _filterMatkul).toList();

        return Scaffold(
          backgroundColor: AuthService.bgColor,
          floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
          floatingActionButton: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF7C4DFF),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C4DFF).withValues(alpha: 0.45),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: FloatingActionButton(
              heroTag: null,
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: const CircleBorder(),
              onPressed: () async {
                FocusScope.of(context).unfocus();
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const TambahTugasScreen()),
                );
                if (result == true && context.mounted) {
                  _pindahScreen(context, const DashboardScreen());
                }
              },
              child: const Icon(Icons.add_rounded, size: 32),
            ),
          ),
          bottomNavigationBar: BottomAppBar(
            color: AuthService.navColor,
            shape: const CircularNotchedRectangle(),
            notchMargin: 8,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(Icons.home_rounded, AuthService.tr('Beranda', 'Home', 'الرئيسية'), false, () => _pindahScreen(context, const DashboardScreen())),
                _buildNavItem(Icons.book_rounded, AuthService.tr('Matkul', 'Courses', 'المواد'), false, () => _pindahScreen(context, const MatkulScreen())),
                const SizedBox(width: 40),
                _buildNavItem(Icons.check_box_rounded, AuthService.tr('Riwayat', 'History', 'السجل'), true, () {}),
                _buildNavItem(Icons.person_rounded, AuthService.tr('Profil', 'Profile', 'الملف'), false, () => _pindahScreen(context, const SettingsScreen())),
              ],
            ),
          ),
          body: SafeArea(
            child: RefreshIndicator(
              color: const Color(0xFF7C4DFF),
              backgroundColor: AuthService.cardColor,
              onRefresh: _inisialisasiData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Halaman
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AuthService.tr('Riwayat Tugas', 'Task History', 'سجل المهام'),
                              style: TextStyle(color: AuthService.textPrimary, fontSize: 24, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              AuthService.tr('Daftar pencapaian tugas kuliahmu', 'List of your completed tasks', 'قائمة بمهامك الدراسية المكتملة'),
                              style: TextStyle(color: AuthService.textSecondary, fontSize: 13),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7C4DFF).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.task_alt_rounded, color: Color(0xFF7C4DFF), size: 22),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Summary Hero Banner
                    _buildSummaryBanner(
                      _semuaTugas.where((t) => t['status'] == 'Selesai').length,
                      _semuaTugas.where((t) => t['status'] == 'Selesai').map((t) => (t['sumber'] ?? 'Umum').toString()).toSet().length,
                    ),
                    const SizedBox(height: 18),

                    // Search Box
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AuthService.cardColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AuthService.borderColor),
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 14),
                        decoration: InputDecoration(
                          icon: Icon(Icons.search_rounded, color: AuthService.textMuted, size: 20),
                          hintText: AuthService.tr('Cari tugas selesai...', 'Search completed tasks...', 'ابحث عن مهمة مكتملة...'),
                          hintStyle: TextStyle(color: AuthService.textHint, fontSize: 13),
                          border: InputBorder.none,
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  color: AuthService.textMuted,
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Filter Chips Horizontal Scroll
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          _buildPillButton(
                            AuthService.tr('Semua', 'All', 'الكل'),
                            _filterMatkul == 'Semua',
                            () => setState(() => _filterMatkul = 'Semua'),
                          ),
                          ..._semuaMatkul.map((matkul) {
                            String namaAsli = getCleanName(matkul['nama_matkul']);
                            return _buildPillButton(
                              namaAsli,
                              _filterMatkul == namaAsli,
                              () => setState(() => _filterMatkul = namaAsli),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Konten Daftar Riwayat
                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.only(top: 60.0),
                        child: Center(child: CircularProgressIndicator(color: Color(0xFF7C4DFF))),
                      )
                    else if (tugasTampil.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 40.0),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AuthService.cardColor,
                                  border: Border.all(color: AuthService.borderColor),
                                ),
                                child: Icon(Icons.assignment_turned_in_outlined, size: 48, color: AuthService.textMuted),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                AuthService.tr('Belum Ada Riwayat', 'No History Yet', 'لا يوجد سجل بعد'),
                                style: TextStyle(color: AuthService.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                AuthService.tr(
                                  'Selesaikan tugas di Beranda\nuntuk melihat arsipnya di sini.',
                                  'Complete tasks on Home screen\nto see them archived here.',
                                  'أكمل المهام في الشاشة الرئيسية\nلرؤية أرشيفها هنا.',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AuthService.textSecondary, fontSize: 13, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      FadeTransition(
                        opacity: _listAnimController,
                        child: ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: tugasTampil.length,
                          itemBuilder: (context, index) {
                            final tugas = tugasTampil[index];
                            return _buildHistoryTaskCard(tugas);
                          },
                        ),
                      ),
                    const SizedBox(height: 80),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
