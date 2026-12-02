import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/alarm_service.dart';
import '../services/ai_voice_service.dart';
import 'matkul_screen.dart';
import 'riwayat_screen.dart';
import 'settings_screen.dart';
import 'detail_task_screen.dart';
import 'ai_assistant_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with SingleTickerProviderStateMixin {
  List<dynamic> _semuaTugas = [];
  List<dynamic> _listMatkulDariAPI = [];
  String _filterMatkul = 'Semua';
  String _filterDeadline = 'Semua';
  String _searchQuery = '';
  String _namaUser = 'bintang';
  String? _fotoProfilPath;

  late AnimationController _listAnimController;
  late PageController _motivasiController;
  int _motivasiIndex = 0;
  bool _isFetching = false;

  @override
  void initState() {
    super.initState();
    _listAnimController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _motivasiController = PageController(viewportFraction: 1.0);

    _semuaTugas = List.from(AuthService.ramTugas);
    _listMatkulDariAPI = List.from(AuthService.ramMatkul);
    _listAnimController.forward(from: 0.0);

    _muatProfilSingkat();
    _inisialisasiData();
  }

  Future<void> _muatProfilSingkat() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('user_name');
    final photo = prefs.getString('user_profile_photo');
    if (mounted) {
      setState(() {
        if (name != null && name.trim().isNotEmpty) {
          _namaUser = name.trim();
        }
        if (photo != null && photo.isNotEmpty && File(photo).existsSync()) {
          _fotoProfilPath = photo;
        } else {
          _fotoProfilPath = null;
        }
      });
    }
  }

  @override
  void dispose() {
    _listAnimController.dispose();
    _motivasiController.dispose();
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
    if (_isFetching) return;
    _isFetching = true;
    try {
      await _ambilDataMatkul();
      await _ambilDataTugas();
      if (mounted && _listAnimController.value == 0.0) {
        _listAnimController.forward(from: 0.0);
      }
    } finally {
      _isFetching = false;
    }
  }

  Future<void> _ambilDataTugas() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');
    try {
      final response = await AuthService.sendWithRetry(
        (base) => http.get(Uri.parse('$base/tugas'), headers: AuthService.getHeaders(token)),
        timeout: const Duration(seconds: 3),
      );
      if (response.statusCode == 200) {
        AuthService.ramTugas = jsonDecode(response.body)['data'] ?? [];
        if (mounted) {
          setState(() => _semuaTugas = List.from(AuthService.ramTugas));
        }
        await AuthService.simpanCacheLokal();
        AlarmService.syncAllTaskAlarms();
        AlarmService.checkDueTasks();
      }
    } catch (e) {
      debugPrint('Error Tugas (fallback ke cache lokal): $e');
      if (AuthService.ramTugas.isEmpty) {
        await AuthService.muatCacheLokal();
        if (mounted && AuthService.ramTugas.isNotEmpty) {
          setState(() => _semuaTugas = List.from(AuthService.ramTugas));
        }
      }
    }
  }

  Future<void> _ambilDataMatkul() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');
    try {
      final response = await AuthService.sendWithRetry(
        (base) => http.get(Uri.parse('$base/mata-kuliah'), headers: AuthService.getHeaders(token)),
        timeout: const Duration(seconds: 3),
      );
      if (response.statusCode == 200) {
        AuthService.ramMatkul = jsonDecode(response.body)['data'] ?? [];
        if (mounted) {
          setState(() => _listMatkulDariAPI = List.from(AuthService.ramMatkul));
        }
        await AuthService.simpanCacheLokal();
      }
    } catch (e) {
      debugPrint('Error Matkul (fallback ke cache): $e');
      if (AuthService.ramMatkul.isEmpty) {
        await AuthService.muatCacheLokal();
        if (mounted && AuthService.ramMatkul.isNotEmpty) {
          setState(() => _listMatkulDariAPI = List.from(AuthService.ramMatkul));
        }
      }
    }
  }

  Future<void> _tandaiSelesai(int id) async {
    AlarmService.cancelTaskAlarms(id);
    setState(() {
      final idx = _semuaTugas.indexWhere((t) => t['id'] == id);
      if (idx != -1) {
        _semuaTugas[idx]['status'] = 'Selesai';
        final ramIdx = AuthService.ramTugas.indexWhere((t) => t['id'] == id);
        if (ramIdx != -1) {
          _semuaTugas[idx] = AuthService.ramTugas[ramIdx];
          _semuaTugas[idx]['status'] = 'Selesai';
        }
        AuthService.ramTugas = List.from(_semuaTugas);
      }
    });
    await AuthService.simpanCacheLokal();
  }

  Future<void> _hapusTugas(int id) async {
    AlarmService.cancelTaskAlarms(id);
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
      final response = await http
          .delete(
            Uri.parse('${AuthService.baseUrl}/tugas/$id'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) {
        if (mounted) {
          setState(() {
            _semuaTugas.insert(0, deletedItem);
            AuthService.ramTugas = List.from(_semuaTugas);
          });
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: ${response.body}'), backgroundColor: Colors.red));
        }
        await AuthService.simpanCacheLokal();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Tugas dihapus.', style: TextStyle(color: Colors.white)),
              backgroundColor: Color(0xFFFF3D00),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Sync hapus server tertunda: $e');
    }
  }

  Future<void> _bukaHalamanTambahTugas() async {
    FocusScope.of(context).unfocus();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const TambahTugasScreen()),
    );
    if (mounted) {
      setState(() {
        _semuaTugas = List.from(AuthService.ramTugas);
        _listMatkulDariAPI = List.from(AuthService.ramMatkul);
      });
      if (_listAnimController.value < 1.0 && !_listAnimController.isAnimating) {
        _listAnimController.value = 1.0;
      }
    }
  }

  Widget _buildProgressCard(int aktif, int selesai) {
    int total = aktif + selesai;
    double selesaiRatio = total == 0 ? 0.0 : (selesai / total);
    double pendingRatio = total == 0 ? 0.0 : (aktif / total);
    int percentage = (selesaiRatio * 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AuthService.cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AuthService.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: AuthService.isDarkMode ? 0.35 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 800),
            curve: Curves.fastOutSlowIn,
            builder: (context, animFactor, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: CustomPaint(
                      painter: _ProgressRingPainter(
                        selesaiRatio: selesaiRatio * animFactor,
                        pendingRatio: pendingRatio * animFactor,
                        trackColor: AuthService.inputColor,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$percentage%', style: TextStyle(color: AuthService.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
                      Text(
                        AuthService.tr('Tuntas', 'Done', 'تم'),
                        style: TextStyle(color: AuthService.textMuted, fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(width: 28),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: Color(0xFF00E676), shape: BoxShape.circle),
                      child: const Icon(Icons.check, size: 10, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    Text('${AuthService.tr('Selesai', 'Completed', 'مكتملة')}: $selesai', style: TextStyle(color: AuthService.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: Color(0xFFFF9100), shape: BoxShape.circle),
                      child: const Icon(Icons.pending_actions, size: 10, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    Text('${AuthService.tr('Pending', 'Pending', 'قيد الانتظار')}: $aktif', style: TextStyle(color: AuthService.textPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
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

  DateTime? _parseDeadline(dynamic tugas) {
    final str = (tugas['tanggal_deadline'] ?? '').toString().trim();
    if (str.isEmpty || str == '-') return null;
    try {
      return DateTime.parse(str);
    } catch (_) {
      return null;
    }
  }

  bool _isMendesak(dynamic tugas) {
    final dt = _parseDeadline(tugas);
    if (dt == null) return false;
    return dt.difference(DateTime.now()).inHours <= 24;
  }

  bool _isMingguIni(dynamic tugas) {
    final dt = _parseDeadline(tugas);
    if (dt == null) return false;
    final diff = dt.difference(DateTime.now());
    return diff.inHours > 24 && diff.inDays <= 7;
  }

  bool _isMendatang(dynamic tugas) {
    final dt = _parseDeadline(tugas);
    if (dt == null) return true;
    return dt.difference(DateTime.now()).inDays > 7;
  }

  Widget _buildMotivasiCarousel() {
    final bool isDark = AuthService.isDarkMode;
    final List<Map<String, dynamic>> quotes = [
      {
        'text': AuthService.tr(
          'Jangan tunggu mood datang baru mulai, mulailah dulu maka mood akan mengikuti.',
          'Don\'t wait for mood to start; start first and the mood will follow.',
          'لا تنتظر المزاج لتبدأ، ابدأ أولاً وسيتبعك المزاج.',
        ),
        'tag': AuthService.tr('Semangat Kuliah 💪', 'Study Spirit 💪', 'روح الدراسة 💪'),
        'colors': isDark ? [const Color(0xFF312E81), const Color(0xFF1E1B4B)] : [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
      },
      {
        'text': AuthService.tr(
          'Satu tugas selesai hari ini adalah satu langkah lebih dekat menuju kelulusan.',
          'One task finished today is one step closer to graduation.',
          'مهمة واحدة منجزة اليوم هي خطوة أقرب نحو التخرج.',
        ),
        'tag': AuthService.tr('Progress Harian 🚀', 'Daily Progress 🚀', 'التقدم اليومي 🚀'),
        'colors': isDark ? [const Color(0xFF064E3B), const Color(0xFF022C22)] : [const Color(0xFF059669), const Color(0xFF10B981)],
      },
      {
        'text': AuthService.tr(
          'Deadline yang terasa berat sekarang akan jadi cerita bangga saat wisuda nanti.',
          'Deadlines that feel heavy now will become proud stories at graduation.',
          'المواعيد النهائية الصعبة الآن ستصبح قصص فخر عند التخرج.',
        ),
        'tag': AuthService.tr('Fokus & Konsisten 🎓', 'Focus & Consistency 🎓', 'التركيز والاستمرار 🎓'),
        'colors': isDark ? [const Color(0xFF0C4A6E), const Color(0xFF082F49)] : [const Color(0xFF0284C7), const Color(0xFF0EA5E9)],
      },
      {
        'text': AuthService.tr(
          'Cicil sedikit demi sedikit jauh lebih baik daripada Sistem Kebut Semalam.',
          'Doing a little bit step by step beats cramming all night.',
          'إنجاز القليل خطوة بخطوة أفضل بكثير من التراكم.',
        ),
        'tag': AuthService.tr('Manajemen Waktu ⏰', 'Time Management ⏰', 'إدارة الوقت ⏰'),
        'colors': isDark ? [const Color(0xFF78350F), const Color(0xFF451A03)] : [const Color(0xFFD97706), const Color(0xFFF59E0B)],
      },
      {
        'text': AuthService.tr(
          'Istirahat boleh, menyerah jangan. Kamu sudah berjuang sejauh ini!',
          'Taking a break is okay, giving up is not. You have come this far!',
          'الاستراحة مقبولة، لكن الاستسلام لا. لقد وصلت إلى هنا!',
        ),
        'tag': AuthService.tr('Pantang Menyerah ✨', 'Keep Going ✨', 'استمر ✨'),
        'colors': isDark ? [const Color(0xFF701A75), const Color(0xFF4A044E)] : [const Color(0xFFC026D3), const Color(0xFFEC4899)],
      },
      {
        'text': AuthService.tr(
          'Disiplin kecil setiap hari melahirkan prestasi besar di masa depan.',
          'Small daily discipline creates great achievements in the future.',
          'الانضباط اليومي الصغير يصنع إنجازات عظيمة في المستقبل.',
        ),
        'tag': AuthService.tr('Konsistensi 🔥', 'Consistency 🔥', 'الاستمرارية 🔥'),
        'colors': isDark ? [const Color(0xFF7F1D1D), const Color(0xFF450A0A)] : [const Color(0xFFDC2626), const Color(0xFFF97316)],
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, color: Color(0xFFF59E0B), size: 17),
                const SizedBox(width: 6),
                Text(
                  AuthService.tr('Motivasi Hari Ini', 'Today\'s Motivation', 'تحفيز اليوم'),
                  style: TextStyle(color: AuthService.textPrimary, fontSize: 14.5, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            Text(
              AuthService.tr('Geser ➔', 'Swipe ➔', 'اسحب ➔'),
              style: TextStyle(color: AuthService.textMuted, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 112,
          child: PageView.builder(
            controller: _motivasiController,
            itemCount: quotes.length,
            onPageChanged: (idx) => setState(() => _motivasiIndex = idx),
            itemBuilder: (context, index) {
              final q = quotes[index];
              final List<Color> gradColors = List<Color>.from(q['colors']);
              return Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: gradColors[0].withValues(alpha: isDark ? 0.25 : 0.22),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            q['tag'],
                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                        Icon(Icons.format_quote_rounded, color: Colors.white.withValues(alpha: 0.55), size: 22),
                      ],
                    ),
                    Text(
                      '"${q['text']}"',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(quotes.length, (idx) {
            final bool active = idx == _motivasiIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: active ? const Color(0xFF8B5CF6) : AuthService.borderColor,
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.appListenables,
      builder: (context, _) {
        final bool isDark = AuthService.isDarkMode;
        List tugasAktif = _semuaTugas.where((t) => t['status'] != 'Selesai').toList();
        List tugasSelesai = _semuaTugas.where((t) => t['status'] == 'Selesai').toList();

        // Hitung jumlah tugas mendesak (<= 24 jam atau lewat deadline)
        final int mendesakCount = tugasAktif.where(_isMendesak).length;

        // Filter 1: Kategori Mata Kuliah
        List filteredTugas = _filterMatkul == 'Semua' ? List.from(tugasAktif) : tugasAktif.where((t) => t['sumber'] == _filterMatkul).toList();

        // Filter 2: Prioritas / Deadline
        if (_filterDeadline == 'Mendesak') {
          filteredTugas = filteredTugas.where(_isMendesak).toList();
        } else if (_filterDeadline == 'Minggu Ini') {
          filteredTugas = filteredTugas.where(_isMingguIni).toList();
        } else if (_filterDeadline == 'Mendatang') {
          filteredTugas = filteredTugas.where(_isMendatang).toList();
        }

        // Filter 3: Pencarian Judul
        if (_searchQuery.isNotEmpty) {
          filteredTugas = filteredTugas.where((t) => (t['judul'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase())).toList();
        }

        // Urutkan otomatis berdasarkan deadline terdekat di paling atas
        filteredTugas.sort((a, b) {
          final da = _parseDeadline(a);
          final db = _parseDeadline(b);
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });

        String getCleanName(dynamic raw) {
          final str = (raw ?? '').toString();
          return str.contains('|') ? str.split('|')[0] : str;
        }

        return Scaffold(
          backgroundColor: AuthService.bgColor,
          floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
          floatingActionButton: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: const Color(0xFF8B5CF6).withValues(alpha: 0.45), blurRadius: 18, spreadRadius: 2),
              ],
            ),
            child: FloatingActionButton(
              heroTag: null,
              backgroundColor: const Color(0xFF8B5CF6),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: const CircleBorder(),
              onPressed: _bukaHalamanTambahTugas,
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
                _buildNavItem(Icons.home_rounded, AuthService.tr('Beranda', 'Home', 'الرئيسية'), true, () {}),
                _buildNavItem(Icons.book_rounded, AuthService.tr('Matkul', 'Courses', 'المواد'), false, () => _pindahScreen(context, const MatkulScreen())),
                const SizedBox(width: 40),
                _buildNavItem(Icons.check_box_rounded, AuthService.tr('Riwayat', 'History', 'السجل'), false, () => _pindahScreen(context, const RiwayatScreen())),
                _buildNavItem(Icons.person_rounded, AuthService.tr('Profil', 'Profile', 'الملف'), false, () => _pindahScreen(context, const SettingsScreen())),
              ],
            ),
          ),
          body: Stack(
            children: [
              Positioned(
                top: -100,
                left: -100,
                child: Container(
                  width: 350,
                  height: 350,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Colors.blue.withValues(alpha: isDark ? 0.15 : 0.10), Colors.transparent])),
                ),
              ),
              Positioned(
                bottom: -50,
                right: -100,
                child: Container(
                  width: 400,
                  height: 400,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.15 : 0.10), Colors.transparent])),
                ),
              ),
              SafeArea(
                child: RefreshIndicator(
                  color: const Color(0xFF8B5CF6),
                  backgroundColor: AuthService.cardColor,
                  onRefresh: _inisialisasiData,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${AuthService.tr('Halo', 'Hello', 'مرحباً')}, $_namaUser! 🚀',
                                    style: TextStyle(color: AuthService.textPrimary, fontSize: 24, fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    AuthService.tr('Pantau progress tugasmu hari ini', 'Track your task progress today', 'تابع تقدم مهامك اليوم'),
                                    style: TextStyle(color: AuthService.textSecondary, fontSize: 14),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _pindahScreen(context, const SettingsScreen()),
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: AuthService.cardColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AuthService.borderColor, width: 1.5),
                                ),
                                child: _fotoProfilPath != null
                                    ? ClipOval(
                                        child: Image.file(
                                          File(_fotoProfilPath!),
                                          width: 48,
                                          height: 48,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    : Icon(Icons.person, color: AuthService.textPrimary),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _buildProgressCard(tugasAktif.length, tugasSelesai.length),
                        const SizedBox(height: 22),
                        _buildMotivasiCarousel(),
                        const SizedBox(height: 22),

                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: AuthService.cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AuthService.borderColor),
                          ),
                          child: TextField(
                            onChanged: (val) => setState(() => _searchQuery = val),
                            style: TextStyle(color: AuthService.textPrimary),
                            decoration: InputDecoration(
                              icon: Icon(Icons.search, color: AuthService.textMuted),
                              hintText: AuthService.tr('Cari tugas...', 'Search tasks...', 'ابحث عن مهمة...'),
                              hintStyle: TextStyle(color: AuthService.textHint),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        // --- FILTER PRIORITAS / DEADLINE ---
                        Row(
                          children: [
                            Icon(Icons.filter_list_rounded, size: 15, color: AuthService.textMuted),
                            const SizedBox(width: 6),
                            Text(
                              AuthService.tr('Filter Deadline', 'Deadline Filter', 'تصفية الموعد'),
                              style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildDeadlineFilterChip('Semua', AuthService.tr('Semua', 'All', 'الكل'), null),
                              _buildDeadlineFilterChip(
                                'Mendesak',
                                mendesakCount > 0 ? '🔥 ${AuthService.tr('Mendesak', 'Urgent', 'عاجل')} ($mendesakCount)' : '🔥 ${AuthService.tr('Mendesak', 'Urgent', 'عاجل')}',
                                const Color(0xFFEF4444),
                              ),
                              _buildDeadlineFilterChip('Minggu Ini', '⚡ ${AuthService.tr('Minggu Ini', 'This Week', 'هذا الأسبوع')}', const Color(0xFFF59E0B)),
                              _buildDeadlineFilterChip('Mendatang', '📅 ${AuthService.tr('Mendatang', 'Upcoming', 'القادمة')}', const Color(0xFF10B981)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // --- KATEGORI MATA KULIAH ---
                        Row(
                          children: [
                            Icon(Icons.category_rounded, size: 15, color: AuthService.textMuted),
                            const SizedBox(width: 6),
                            Text(
                              AuthService.tr('Kategori Mata Kuliah', 'Course Categories', 'تصنيف المواد'),
                              style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildPillButton(AuthService.tr('Semua Matkul', 'All Courses', 'كل المواد'), _filterMatkul == 'Semua', () => setState(() => _filterMatkul = 'Semua')),
                              ..._listMatkulDariAPI.map((matkul) {
                                String namaAsli = getCleanName(matkul['nama_matkul']);
                                return _buildPillButton(namaAsli, _filterMatkul == namaAsli, () => setState(() => _filterMatkul = namaAsli));
                              }),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        if (filteredTugas.isEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 40.0),
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(shape: BoxShape.circle, color: AuthService.cardColor),
                                    child: Icon(Icons.assignment_turned_in_rounded, size: 60, color: AuthService.textMuted),
                                  ),
                                  const SizedBox(height: 20),
                                  Text(
                                    AuthService.tr('Wow, Kamu Bebas Tugas! 🎉', 'Wow, You Are Task-Free! 🎉', 'رائع، لا توجد لديك مهام! 🎉'),
                                    style: TextStyle(color: AuthService.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    AuthService.tr(
                                      'Waktunya bersantai atau ketuk\ntombol + untuk menambah tugas baru.',
                                      'Time to relax or tap the\n+ button to add a new task.',
                                      'وقت الاسترخاء أو اضغط على\nزر + لإضافة مهمة جديدة.',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: AuthService.textSecondary, fontSize: 14, height: 1.5),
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
                              itemCount: filteredTugas.length,
                              itemBuilder: (context, index) {
                                final tugas = filteredTugas[index];
                                return _buildTaskCard(tugas);
                              },
                            ),
                          ),
                        const SizedBox(height: 90),
                      ],
                    ),
                  ),
                ),
              ),
              // TOMBOL LOGO BULAT AI ASSISTANT DI POJOK KANAN BAWAH
              Positioned(
                bottom: 24,
                right: 20,
                child: GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const AiAssistantScreen()),
                    );
                  },
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFF7C4DFF), Color(0xFF0EA5E9)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 2.2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF7C4DFF).withValues(alpha: 0.45),
                              blurRadius: 16,
                              spreadRadius: 1,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.smart_toy_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ),
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              color: Colors.white,
                              size: 11,
                            ),
                          ),
                        ),
                      ),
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

  Widget _buildDeadlineFilterChip(String key, String label, Color? accentColor) {
    final bool isSelected = _filterDeadline == key;
    final Color activeBg = accentColor ?? const Color(0xFF0EA5E9);
    return GestureDetector(
      onTap: () => setState(() => _filterDeadline = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : AuthService.cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? activeBg : (accentColor?.withValues(alpha: 0.35) ?? AuthService.borderColor),
          ),
          boxShadow: isSelected
              ? [BoxShadow(color: activeBg.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3))]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AuthService.textSecondary,
            fontWeight: FontWeight.bold,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }

  Widget _buildPillButton(String text, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF8B5CF6) : AuthService.cardColor,
          borderRadius: BorderRadius.circular(14),
          border: isSelected ? null : Border.all(color: AuthService.borderColor),
        ),
        child: Text(
          text,
          style: TextStyle(color: isSelected ? Colors.white : AuthService.textSecondary, fontWeight: FontWeight.bold, fontSize: 12.5),
        ),
      ),
    );
  }

  Color _getWarnaMatkul(String namaMatkul) {
    for (var matkul in _listMatkulDariAPI) {
      String mentah = (matkul['nama_matkul'] ?? '').toString();
      if (mentah.contains('|')) {
        var parts = mentah.split('|');
        if (parts[0] == namaMatkul) {
          try {
            return Color(int.parse(parts[1], radix: 16));
          } catch (_) {}
        }
      } else if (mentah == namaMatkul) {
        return const Color(0xFF3B82F6);
      }
    }
    return const Color(0xFF3B82F6);
  }

  Widget _buildTaskCard(dynamic tugas) {
    String deadlineStr = (tugas['tanggal_deadline'] ?? '').toString();
    String prioritasDinamis = AuthService.tr('Rendah 🟢', 'Low 🟢', 'منخفض 🟢');
    Color warnaPrioritas = const Color(0xFF00E676);

    if (deadlineStr.isNotEmpty && deadlineStr != '-') {
      try {
        DateTime deadline = DateTime.parse(deadlineStr);
        Duration selisih = deadline.difference(DateTime.now());

        if (selisih.inDays > 4) {
          prioritasDinamis = AuthService.tr('Rendah 🟢', 'Low 🟢', 'منخفض 🟢');
          warnaPrioritas = const Color(0xFF00E676);
        } else if (selisih.inDays > 1 && selisih.inDays <= 4) {
          prioritasDinamis = AuthService.tr('Sedang 🟡', 'Medium 🟡', 'متوسط 🟡');
          warnaPrioritas = const Color(0xFFFFB300);
        } else {
          prioritasDinamis = AuthService.tr('Mendesak 🔴', 'Urgent 🔴', 'عاجل 🔴');
          warnaPrioritas = const Color(0xFFFF5252);
        }
      } catch (_) {}
    }

    Color warnaMatkul = _getWarnaMatkul((tugas['sumber'] ?? 'Umum').toString());

    return Dismissible(
      key: Key(tugas['id'].toString()),
      direction: DismissDirection.endToStart,
      secondaryBackground: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(color: const Color(0xFFFF3D00), borderRadius: BorderRadius.circular(20)),
        alignment: Alignment.centerRight,
        child: const Icon(Icons.delete_sweep_rounded, color: Colors.white, size: 30),
      ),
      background: Container(),
      onDismissed: (direction) {
        _hapusTugas(tugas['id']);
      },
      child: GestureDetector(
        onTap: () async {
          final result = await Navigator.push(
            context,
            PageRouteBuilder(
              pageBuilder: (context, animation, secondaryAnimation) => DetailTaskScreen(tugas: tugas, warnaMatkul: warnaMatkul),
              transitionsBuilder: (context, animation, secondaryAnimation, child) {
                return FadeTransition(opacity: animation, child: child);
              },
            ),
          );
          if (result == true) {
            _tandaiSelesai(tugas['id']);
          }
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AuthService.cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AuthService.borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: AuthService.isDarkMode ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 6,
                height: 45,
                decoration: BoxDecoration(
                  color: warnaMatkul,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [BoxShadow(color: warnaMatkul.withValues(alpha: 0.6), blurRadius: 8, spreadRadius: 1)],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tugas['judul'] ?? 'Tanpa Judul', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AuthService.textPrimary)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(tugas['sumber'] ?? 'Umum', style: TextStyle(fontSize: 12, color: warnaMatkul, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: warnaPrioritas.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                          child: Text(prioritasDinamis, style: TextStyle(color: warnaPrioritas, fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AuthService.textMuted, size: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// HALAMAN TAMBAH TUGAS BARU (SESUAI GAMBAR TENGAH)
// =============================================================================
class TambahTugasScreen extends StatefulWidget {
  const TambahTugasScreen({super.key});

  @override
  State<TambahTugasScreen> createState() => _TambahTugasScreenState();
}

class _TambahTugasScreenState extends State<TambahTugasScreen> {
  final TextEditingController _judulController = TextEditingController();
  final TextEditingController _deskripsiController = TextEditingController();

  late List<String> _daftarMatkul;
  late String _matkulTerpilih;

  DateTime _deadlineDate = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day).add(const Duration(days: 1));
  TimeOfDay _deadlineTime = const TimeOfDay(hour: 13, minute: 0);

  DateTime _reminderDate = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  TimeOfDay _reminderTime = TimeOfDay.fromDateTime(DateTime.now().add(const Duration(minutes: 1)));

  bool _isSaving = false;

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    String getCleanName(dynamic raw) {
      final str = (raw ?? '').toString();
      return str.contains('|') ? str.split('|')[0] : str;
    }

    final names = AuthService.ramMatkul
        .map((m) => getCleanName(m['nama_matkul']).trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    if (names.isEmpty) {
      _daftarMatkul = ['Umum'];
    } else {
      _daftarMatkul = names;
    }
    _matkulTerpilih = _daftarMatkul.first;
  }

  @override
  void dispose() {
    _judulController.dispose();
    _deskripsiController.dispose();
    super.dispose();
  }

  String _formatTime12H(TimeOfDay time) {
    final int hourOfPeriod = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final String minuteStr = time.minute.toString().padLeft(2, '0');
    final String period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hourOfPeriod:$minuteStr $period';
  }

  // ===========================================================================
  // FITUR ASISTEN SUARA AI PINTAR + PAUSE & CONTINUE + KLARIFIKASI OTOMATIS
  // ===========================================================================
  void _bukaAsistenSuaraAI({bool langsungRekam = false}) {
    FocusScope.of(context).unfocus();
    final TextEditingController transkripController = TextEditingController();
    AiParsedTaskResult? hasilParse;
    bool sedangMendengarkan = false;
    final String contohMatkul = _matkulTerpilih;

    Future<void> mulaiRekamSuara(
      StateSetter setModalState, {
      String? forceTargetField,
      String? customPrompt,
    }) async {
      setModalState(() => sedangMendengarkan = true);
      final String localeCode = AuthService.lang == 'ENG'
          ? 'en-US'
          : (AuthService.lang == 'ARB' ? 'ar-SA' : 'id-ID');

      final String defaultPrompt = hasilParse != null
          ? hasilParse!.nextSuggestedPromptLabel
          : AuthService.tr(
              'Bisa bicara sekaligus ATAU satu-satu (Jeda & Lanjut): Judul tugas ..., Mata kuliah ..., Deskripsi ..., Deadline ..., Ingatkan ...',
              'Speak all at once OR step-by-step (Pause & Continue)',
              'تحدث دفعة واحدة أو خطوة بخطوة',
            );

      try {
        final String? spoken = await AlarmService.startVoiceInput(
          locale: localeCode,
          prompt: customPrompt ?? defaultPrompt,
        );

        if (spoken != null && spoken.trim().isNotEmpty) {
          final String gabungan = AiVoiceService.appendSpokenChunk(
            existingTranscript: transkripController.text,
            newSpokenChunk: spoken,
            currentResult: hasilParse,
            forceTargetField: forceTargetField,
          );
          transkripController.text = gabungan;
          transkripController.selection = TextSelection.fromPosition(
            TextPosition(offset: transkripController.text.length),
          );
          setModalState(() {
            hasilParse = AiVoiceService.parseVoiceCommand(gabungan, _daftarMatkul);
          });
        }
      } catch (_) {
      } finally {
        setModalState(() => sedangMendengarkan = false);
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        bool autoStarted = false;
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            if (langsungRekam && !autoStarted) {
              autoStarted = true;
              Future.microtask(() => mulaiRekamSuara(setModalState));
            }

            final bool isDark = AuthService.isDarkMode;
            final bool adaTeksSebelumnya = transkripController.text.trim().isNotEmpty;

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(modalCtx).size.height * 0.92,
              ),
              decoration: BoxDecoration(
                color: AuthService.cardColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                border: Border.all(color: AuthService.borderColor),
              ),
              padding: EdgeInsets.only(bottom: MediaQuery.of(modalCtx).viewInsets.bottom),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
                physics: const BouncingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AuthService.textMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // HEADER ASISTEN AI
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFF0EA5E9)]),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AuthService.tr('Asisten Suara AI (Pause & Continue) 🎙️', 'Smart AI Voice (Pause & Continue) 🎙️', 'المساعد الصوتي الذكي 🎙️'),
                                style: TextStyle(color: AuthService.textPrimary, fontSize: 17, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AuthService.tr(
                                  'Santai saja! Bisa bicara satu per satu, teks sebelumnya tidak akan hilang',
                                  'Take your time! Speak step-by-step without losing previous text',
                                  'تحدث خطوة بخطوة دون فقدان النص السابق',
                                ),
                                style: TextStyle(color: AuthService.textSecondary, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetCtx),
                          icon: Icon(Icons.close_rounded, color: AuthService.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // KOTAK PANDUAN KALIMAT + STATUS STEP BY STEP
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? [const Color(0xFF1E1B4B), const Color(0xFF0F172A)]
                              : [const Color(0xFFEDE9FE), const Color(0xFFE0F2FE)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.record_voice_over_rounded, color: Color(0xFF7C4DFF), size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  AuthService.tr(
                                    'Bisa Bicara Satu-Satu (Klik Badge untuk Rekam per Bagian):',
                                    'Speak One-by-One (Tap a Badge to Record That Part):',
                                    'تحدث جزءاً بجزء (اضغط على الشارة لتسجيل ذلك الجزء):',
                                  ),
                                  style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 12.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _buildKeywordBadge(
                                '1. "Judul tugas ..."',
                                const Color(0xFF7C4DFF),
                                isDone: hasilParse?.hasSpokenJudul ?? false,
                                onTap: () => mulaiRekamSuara(
                                  setModalState,
                                  forceTargetField: 'judul',
                                  customPrompt: 'Sebutkan Judul Tugas (contoh: Bahasa Indonesia)...',
                                ),
                              ),
                              _buildKeywordBadge(
                                '2. "Mata kuliah ..."',
                                const Color(0xFF0EA5E9),
                                isDone: hasilParse?.hasSpokenMatkul ?? false,
                                onTap: () => mulaiRekamSuara(
                                  setModalState,
                                  forceTargetField: 'matkul',
                                  customPrompt: 'Sebutkan Mata Kuliahnya (contoh: $contohMatkul)...',
                                ),
                              ),
                              _buildKeywordBadge(
                                '3. "Deskripsi ..."',
                                const Color(0xFF10B981),
                                isDone: hasilParse?.hasSpokenDeskripsi ?? false,
                                onTap: () => mulaiRekamSuara(
                                  setModalState,
                                  forceTargetField: 'deskripsi',
                                  customPrompt: 'Sebutkan Deskripsi atau Detail Tugasnya...',
                                ),
                              ),
                              _buildKeywordBadge(
                                '4. "Deadline ..."',
                                const Color(0xFFF43F5E),
                                isDone: hasilParse?.hasSpokenDeadline ?? false,
                                onTap: () => mulaiRekamSuara(
                                  setModalState,
                                  forceTargetField: 'deadline',
                                  customPrompt: 'Sebutkan Kapan Deadlinenya (contoh: minggu depan jam 1 siang)...',
                                ),
                              ),
                              _buildKeywordBadge(
                                '5. "Ingatkan ..."',
                                const Color(0xFFF59E0B),
                                isDone: hasilParse?.hasSpokenReminder ?? false,
                                onTap: () => mulaiRekamSuara(
                                  setModalState,
                                  forceTargetField: 'reminder',
                                  customPrompt: 'Sebutkan Kapan Minta Diingatkan (contoh: besok jam 8 pagi)...',
                                ),
                              ),
                            ],
                          ),
                          if (hasilParse != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.18 : 0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.next_plan_rounded, color: Color(0xFF10B981), size: 16),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      hasilParse!.nextSuggestedPromptLabel,
                                      style: TextStyle(
                                        color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.black.withValues(alpha: 0.28) : Colors.white.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.25)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AuthService.tr(
                                    '💡 Tips: Tidak perlu buru-buru! Kamu bisa bicara Judul dulu, berhenti, lalu klik "Lanjut Bicara" untuk menyebut Mata Kuliah, dst.',
                                    '💡 Tip: No need to rush! Speak the Title first, pause, then tap "Continue Speaking" for the Course, etc.',
                                    '💡 نصيحة: لا داعي للعجلة! يمكنك التحدث خطوة بخطوة.',
                                  ),
                                  style: TextStyle(color: AuthService.textSecondary, fontSize: 11, fontWeight: FontWeight.w700, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // TOMBOL MIC UTAMA (PAUSE & CONTINUE) + TOMBOL ULANGI DARI AWAL
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => mulaiRekamSuara(setModalState),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: sedangMendengarkan
                                      ? [const Color(0xFFF43F5E), const Color(0xFFFB923C)]
                                      : adaTeksSebelumnya
                                          ? [const Color(0xFF10B981), const Color(0xFF0EA5E9)]
                                          : [const Color(0xFF7C4DFF), const Color(0xFF0EA5E9)],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: (sedangMendengarkan
                                            ? const Color(0xFFF43F5E)
                                            : (adaTeksSebelumnya ? const Color(0xFF10B981) : const Color(0xFF7C4DFF)))
                                        .withValues(alpha: 0.38),
                                    blurRadius: 14,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    sedangMendengarkan
                                        ? Icons.graphic_eq_rounded
                                        : (adaTeksSebelumnya ? Icons.play_circle_fill_rounded : Icons.mic_rounded),
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 9),
                                  Flexible(
                                    child: Text(
                                      sedangMendengarkan
                                          ? AuthService.tr('Mendengarkan... (Silakan Bicara)', 'Listening... (Speak Now)', 'جاري الاستماع...')
                                          : adaTeksSebelumnya
                                              ? AuthService.tr(
                                                  'Lanjut Bicara (Sambung Teks)',
                                                  'Continue Speaking (Append)',
                                                  'متابعة التحدث (إضافة نص)',
                                                )
                                              : AuthService.tr(
                                                  'Ketuk Mic & Mulai Bicara',
                                                  'Tap Mic & Start Speaking',
                                                  'اضغط على الميكروفون وتحدث',
                                                ),
                                      style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (adaTeksSebelumnya) ...[
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () {
                              setModalState(() {
                                transkripController.clear();
                                hasilParse = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF43F5E).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: const Color(0xFFF43F5E).withValues(alpha: 0.45)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.refresh_rounded, color: Color(0xFFF43F5E), size: 20),
                                  const SizedBox(width: 4),
                                  Text(
                                    AuthService.tr('Reset', 'Reset', 'إعادة'),
                                    style: const TextStyle(color: Color(0xFFF43F5E), fontSize: 12.5, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),

                    // TOMBOL CONTOH SIMULASI CEPAT
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildQuickSampleChip(
                            label: '⚡ Tes Contoh "Deadline Minggu Depan"',
                            onTap: () {
                              final sample =
                                  'Judul tugas Laporan Praktikum Modul 3, mata kuliah $contohMatkul, deskripsi kerjakan soal latihan nomor 1 sampai 5 di PDF, deadline minggu depan, ingatkan besok jam 8 pagi';
                              transkripController.text = sample;
                              setModalState(() {
                                hasilParse = AiVoiceService.parseVoiceCommand(sample, _daftarMatkul);
                              });
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildQuickSampleChip(
                            label: '⚡ Tes Contoh "Project Akhir Besok"',
                            onTap: () {
                              final sample =
                                  'Judul tugas Presentasi Project Akhir, mata kuliah $contohMatkul, deskripsi siapkan slide powerpoint dan demo program, deadline besok jam 5 sore, ingatkan hari ini jam 8 malam';
                              transkripController.text = sample;
                              setModalState(() {
                                hasilParse = AiVoiceService.parseVoiceCommand(sample, _daftarMatkul);
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // KOTAK TRANSKRIP SUARA (TETAP TERSIMPAN WALAU PAUSE & CONTINUE)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          AuthService.tr(
                            'Teks Gabungan Suara (Tetap Tersimpan & Bisa Diedit):',
                            'Combined Voice Transcript (Saved & Editable):',
                            'النص الصوتي المجمع (محفوظ وقابل للتعديل):',
                          ),
                          style: TextStyle(color: AuthService.textSecondary, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: AuthService.inputColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AuthService.borderColor),
                      ),
                      child: TextField(
                        controller: transkripController,
                        maxLines: 3,
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 13.5),
                        onChanged: (val) {
                          setModalState(() {
                            if (val.trim().isEmpty) {
                              hasilParse = null;
                            } else {
                              hasilParse = AiVoiceService.parseVoiceCommand(val, _daftarMatkul);
                            }
                          });
                        },
                        decoration: InputDecoration(
                          hintText: AuthService.tr(
                            'Ucapkan satu per satu atau sekaligus. Setiap kali kamu klik Lanjut Bicara, kalimat baru akan otomatis disambung ke sini...',
                            'Speak one by one or all at once. Continuing speech will append here...',
                            'تحدث خطوة بخطوة وسيتم إلحاق النص هنا...',
                          ),
                          hintStyle: TextStyle(color: AuthService.textHint, fontSize: 12),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.all(14),
                        ),
                      ),
                    ),

                    // ===============================================================
                    // BAGIAN KLARIFIKASI AI PINTAR (MENCEGAH KESALAHPAHAMAN)
                    // ===============================================================
                    if (hasilParse != null) ...[
                      const SizedBox(height: 18),
                      if (hasilParse!.clarifications.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: hasilParse!.hasUnresolvedClarifications
                                ? const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.14 : 0.10)
                                : const Color(0xFF10B981).withValues(alpha: isDark ? 0.14 : 0.10),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: hasilParse!.hasUnresolvedClarifications
                                  ? const Color(0xFFF59E0B).withValues(alpha: 0.6)
                                  : const Color(0xFF10B981).withValues(alpha: 0.6),
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    hasilParse!.hasUnresolvedClarifications
                                        ? Icons.help_rounded
                                        : Icons.verified_rounded,
                                    color: hasilParse!.hasUnresolvedClarifications
                                        ? const Color(0xFFF59E0B)
                                        : const Color(0xFF10B981),
                                    size: 22,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      hasilParse!.hasUnresolvedClarifications
                                          ? AuthService.tr(
                                              '🤖 Klarifikasi AI (Konfirmasi Agar Tidak Salah Paham)',
                                              '🤖 AI Clarification (Confirm to Avoid Misunderstanding)',
                                              '🤖 توضيح الذكاء الاصطناعي (للتأكيد وتجنب سوء الفهم)',
                                            )
                                          : AuthService.tr(
                                              '✅ Semua Klarifikasi Sudah Dikonfirmasi!',
                                              '✅ All Clarifications Confirmed!',
                                              '✅ تم تأكيد جميع التوضيحات!',
                                            ),
                                      style: TextStyle(
                                        color: hasilParse!.hasUnresolvedClarifications
                                            ? const Color(0xFFF59E0B)
                                            : const Color(0xFF10B981),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              ...hasilParse!.clarifications.map((cItem) {
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AuthService.cardColor,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: cItem.isResolved
                                          ? const Color(0xFF10B981).withValues(alpha: 0.5)
                                          : AuthService.borderColor,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: (cItem.isResolved ? const Color(0xFF10B981) : const Color(0xFFF59E0B)).withValues(alpha: 0.16),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              cItem.isResolved
                                                  ? AuthService.tr('✓ Terkonfirmasi', '✓ Confirmed', '✓ تم التأكيد')
                                                  : AuthService.tr('Perlu Konfirmasi', 'Needs Confirmation', 'يحتاج تأكيد'),
                                              style: TextStyle(
                                                color: cItem.isResolved ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Ucapan: "${cItem.spokenPhrase}"',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(color: AuthService.textSecondary, fontSize: 11, fontStyle: FontStyle.italic),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        cItem.question,
                                        style: TextStyle(color: AuthService.textPrimary, fontSize: 13, fontWeight: FontWeight.w700, height: 1.35),
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: List.generate(cItem.options.length, (optIdx) {
                                          final opt = cItem.options[optIdx];
                                          final bool isSelected = cItem.isResolved && cItem.selectedOptionIndex == optIdx;
                                          return GestureDetector(
                                            onTap: () async {
                                              if (opt.isCustomPicker) {
                                                if (cItem.field == 'deadline_date' || cItem.field == 'reminder_date') {
                                                  final today = _today;
                                                  final picked = await showDatePicker(
                                                    context: modalCtx,
                                                    initialDate: cItem.field == 'deadline_date'
                                                        ? hasilParse!.deadlineDate
                                                        : hasilParse!.reminderDate,
                                                    firstDate: today,
                                                    lastDate: DateTime(2100),
                                                    selectableDayPredicate: (d) => !d.isBefore(today),
                                                  );
                                                  if (picked != null) {
                                                    setModalState(() {
                                                      if (cItem.field == 'deadline_date') {
                                                        hasilParse!.deadlineDate = picked;
                                                      } else {
                                                        hasilParse!.reminderDate = picked;
                                                      }
                                                      cItem.selectedOptionIndex = optIdx;
                                                      cItem.isResolved = true;
                                                    });
                                                  }
                                                } else if (cItem.field == 'deadline_time' || cItem.field == 'reminder_time') {
                                                  final picked = await showTimePicker(
                                                    context: modalCtx,
                                                    initialTime: cItem.field == 'deadline_time'
                                                        ? hasilParse!.deadlineTime
                                                        : hasilParse!.reminderTime,
                                                  );
                                                  if (picked != null) {
                                                    setModalState(() {
                                                      if (cItem.field == 'deadline_time') {
                                                        hasilParse!.deadlineTime = picked;
                                                      } else {
                                                        hasilParse!.reminderTime = picked;
                                                      }
                                                      cItem.selectedOptionIndex = optIdx;
                                                      cItem.isResolved = true;
                                                    });
                                                  }
                                                }
                                                return;
                                              }

                                              setModalState(() {
                                                cItem.selectedOptionIndex = optIdx;
                                                cItem.isResolved = true;
                                                if (opt.date != null) {
                                                  if (cItem.field == 'deadline_date') {
                                                    hasilParse!.deadlineDate = opt.date!;
                                                  } else if (cItem.field == 'reminder_date') {
                                                    hasilParse!.reminderDate = opt.date!;
                                                  }
                                                }
                                                if (opt.time != null) {
                                                  if (cItem.field == 'deadline_time') {
                                                    hasilParse!.deadlineTime = opt.time!;
                                                  } else if (cItem.field == 'reminder_time' || cItem.field == 'reminder_date') {
                                                    hasilParse!.reminderTime = opt.time!;
                                                  }
                                                }
                                                if (opt.courseName != null) {
                                                  hasilParse!.matkul = opt.courseName!;
                                                }
                                              });
                                            },
                                            child: AnimatedContainer(
                                              duration: const Duration(milliseconds: 200),
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? const Color(0xFF10B981)
                                                    : AuthService.inputColor,
                                                borderRadius: BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: isSelected
                                                      ? const Color(0xFF10B981)
                                                      : const Color(0xFF7C4DFF).withValues(alpha: 0.4),
                                                ),
                                              ),
                                              child: Text(
                                                opt.label,
                                                style: TextStyle(
                                                  color: isSelected ? Colors.white : AuthService.textPrimary,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          );
                                        }),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // RINGKASAN HASIL SINKRONISASI AI (DENGAN TOMBOL MIC PER BARIS)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AuthService.inputColor,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFF0EA5E9).withValues(alpha: 0.45)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.fact_check_rounded, color: Color(0xFF0EA5E9), size: 19),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    AuthService.tr(
                                      'Ringkasan AI (Klik 🎙️ di tiap baris jika ingin ucap ulang bagian itu):',
                                      'AI Summary (Tap 🎙️ on any row to speak just that field):',
                                      'ملخص الذكاء الاصطناعي (اضغط 🎙️ لتعديل أي حقل صوتياً):',
                                    ),
                                    style: const TextStyle(color: Color(0xFF0EA5E9), fontSize: 12.5, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _buildAiPreviewRow(
                              icon: Icons.title_rounded,
                              color: const Color(0xFF7C4DFF),
                              label: AuthService.tr('Judul Tugas', 'Task Title', 'عنوان المهمة'),
                              value: hasilParse!.judul.isEmpty ? '(Belum disebut)' : hasilParse!.judul,
                              onSpeakField: () => mulaiRekamSuara(
                                setModalState,
                                forceTargetField: 'judul',
                                customPrompt: 'Sebutkan Judul Tugasnya saja...',
                              ),
                            ),
                            _buildAiPreviewRow(
                              icon: Icons.menu_book_rounded,
                              color: const Color(0xFF0EA5E9),
                              label: AuthService.tr('Mata Kuliah', 'Course', 'المادة الدراسية'),
                              value: hasilParse!.matkul,
                              onSpeakField: () => mulaiRekamSuara(
                                setModalState,
                                forceTargetField: 'matkul',
                                customPrompt: 'Sebutkan Nama Mata Kuliahnya saja...',
                              ),
                            ),
                            _buildAiPreviewRow(
                              icon: Icons.description_rounded,
                              color: const Color(0xFF10B981),
                              label: AuthService.tr('Deskripsi', 'Description', 'الوصف'),
                              value: hasilParse!.deskripsi.isEmpty ? '(Belum disebut)' : hasilParse!.deskripsi,
                              onSpeakField: () => mulaiRekamSuara(
                                setModalState,
                                forceTargetField: 'deskripsi',
                                customPrompt: 'Sebutkan Deskripsi Tugasnya saja...',
                              ),
                            ),
                            _buildAiPreviewRow(
                              icon: Icons.event_busy_rounded,
                              color: const Color(0xFFF43F5E),
                              label: AuthService.tr('Deadline', 'Deadline', 'الموعد النهائي'),
                              value:
                                  '${AiVoiceService.formatTanggalIndo(hasilParse!.deadlineDate)} • ${AiVoiceService.formatJam12H(hasilParse!.deadlineTime)}',
                              onSpeakField: () => mulaiRekamSuara(
                                setModalState,
                                forceTargetField: 'deadline',
                                customPrompt: 'Sebutkan Kapan Deadlinenya...',
                              ),
                            ),
                            _buildAiPreviewRow(
                              icon: Icons.notifications_active_rounded,
                              color: const Color(0xFFF59E0B),
                              label: AuthService.tr('Pengingat', 'Reminder', 'التذكير'),
                              value:
                                  '${AiVoiceService.formatTanggalIndo(hasilParse!.reminderDate)} • ${AiVoiceService.formatJam12H(hasilParse!.reminderTime)}',
                              onSpeakField: () => mulaiRekamSuara(
                                setModalState,
                                forceTargetField: 'reminder',
                                customPrompt: 'Sebutkan Kapan Minta Diingatkan...',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // TOMBOL TERAPKAN KE FORM TUGAS
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: hasilParse!.hasUnresolvedClarifications
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 54),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () {
                          setState(() {
                            if (hasilParse!.judul.isNotEmpty) {
                              _judulController.text = hasilParse!.judul;
                            }
                            if (hasilParse!.deskripsi.isNotEmpty) {
                              _deskripsiController.text = hasilParse!.deskripsi;
                            }
                            if (hasilParse!.matkul.isNotEmpty) {
                              if (!_daftarMatkul.contains(hasilParse!.matkul)) {
                                _daftarMatkul.insert(0, hasilParse!.matkul);
                              }
                              _matkulTerpilih = hasilParse!.matkul;
                            }
                            _deadlineDate = hasilParse!.deadlineDate;
                            _deadlineTime = hasilParse!.deadlineTime;
                            _reminderDate = hasilParse!.reminderDate;
                            _reminderTime = hasilParse!.reminderTime;
                          });

                          Navigator.pop(sheetCtx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                AuthService.tr(
                                  '✨ Data suara AI berhasil dimasukkan ke form! Silakan cek & klik Simpan.',
                                  '✨ AI voice data applied to the form! Please review & tap Save.',
                                  '✨ تم إدخال البيانات الصوتية في النموذج بنجاح!',
                                ),
                              ),
                              backgroundColor: const Color(0xFF10B981),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: Icon(
                          hasilParse!.hasUnresolvedClarifications
                              ? Icons.check_circle_outline_rounded
                              : Icons.verified_rounded,
                        ),
                        label: Text(
                          hasilParse!.hasUnresolvedClarifications
                              ? AuthService.tr(
                                  'Terapkan ke Form (Gunakan Pilihan Default)',
                                  'Apply to Form (Use Default Options)',
                                  'تطبيق في النموذج (استخدام الخيارات الافتراضية)',
                                )
                              : AuthService.tr(
                                  'Terapkan ke Form Tugas Sekarang ✨',
                                  'Apply to Task Form Now ✨',
                                  'تطبيق في نموذج المهمة الآن ✨',
                                ),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildKeywordBadge(
    String text,
    Color color, {
    bool isDone = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: isDone ? const Color(0xFF10B981).withValues(alpha: 0.2) : color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDone ? const Color(0xFF10B981) : color.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isDone ? Icons.check_circle_rounded : Icons.mic_none_rounded,
              color: isDone ? const Color(0xFF10B981) : color,
              size: 13,
            ),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                color: isDone ? const Color(0xFF10B981) : color,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickSampleChip({required String label, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF7C4DFF).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.35)),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 11.5, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildAiPreviewRow({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    VoidCallback? onSpeakField,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          SizedBox(
            width: 85,
            child: Text(
              '$label:',
              style: TextStyle(color: AuthService.textSecondary, fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: AuthService.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
          if (onSpeakField != null)
            GestureDetector(
              onTap: onSpeakField,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: color.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.mic_rounded, color: color, size: 13),
                    const SizedBox(width: 3),
                    Text(
                      AuthService.tr('Ucap', 'Speak', 'نطق'),
                      style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _simpanTugas() async {
    final judul = _judulController.text.trim();
    final deskripsi = _deskripsiController.text.trim();

    if (judul.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Judul tugas tidak boleh kosong!'), backgroundColor: Colors.red),
      );
      return;
    }

    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final int tempId = DateTime.now().millisecondsSinceEpoch;
      final String deadlineStr =
          '${_deadlineDate.year}-${_deadlineDate.month.toString().padLeft(2, '0')}-${_deadlineDate.day.toString().padLeft(2, '0')} '
          '${_deadlineTime.hour.toString().padLeft(2, '0')}:${_deadlineTime.minute.toString().padLeft(2, '0')}:00';

      final String reminderStr =
          '${_reminderDate.year}-${_reminderDate.month.toString().padLeft(2, '0')}-${_reminderDate.day.toString().padLeft(2, '0')} '
          '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}:00';

      final Map<String, dynamic> tugasBaru = {
        'id': tempId,
        'judul': judul,
        'deskripsi': deskripsi.isEmpty ? '-' : deskripsi,
        'tanggal_deadline': deadlineStr,
        'pengingat': reminderStr,
        'prioritas': 'Sedang',
        'status': 'Belum Selesai',
        'sumber': _matkulTerpilih,
      };

      // 1. Simpan langsung ke RAM & cache lokal HP seketika
      AuthService.ramTugas.insert(0, tugasBaru);
      AuthService.simpanCacheLokal();

      // 2. Daftarkan alarm pengingat Sistem Rewel
      AlarmService.registerNewTask(tugasBaru);

      // 3. Langsung tampilkan feedback & tutup layar seketika (UI instan tanpa freeze)
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Tugas "$judul" berhasil disimpan! Pengingat Sistem Rewel telah aktif ✨',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            duration: const Duration(seconds: 3),
          ),
        );
        Navigator.pop(context, true);
      }

      // 4. Sinkronisasi ke server di latar belakang tanpa menghambat UI
      Future.microtask(() async {
        try {
          final prefs = await SharedPreferences.getInstance();
          final token = prefs.getString('token');
          final Map<String, dynamic> payload = Map<String, dynamic>.from(tugasBaru)..remove('id');
          final cleanUrl = AuthService.baseUrl.replaceAll(' ', '').trim();
          final response = await http
              .post(
                Uri.parse('$cleanUrl/tugas'),
                headers: AuthService.getHeaders(token, isJson: true),
                body: jsonEncode(payload),
              )
              .timeout(const Duration(seconds: 3));

          if (response.statusCode == 201 || response.statusCode == 200) {
            final decoded = jsonDecode(response.body);
            final savedData = decoded['data'];
            if (savedData != null) {
              final idx = AuthService.ramTugas.indexWhere((t) => t['id'] == tempId);
              if (idx != -1) {
                AuthService.ramTugas[idx] = savedData;
              }
              await AuthService.simpanCacheLokal();
            }
          }
        } catch (e) {
          debugPrint('Sync server tertunda (Tugas tetap aman tersimpan di HP): $e');
        }
      });
    } catch (e) {
      debugPrint('Error saat simpan tugas: $e');
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildDateTimeBox({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AuthService.cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AuthService.borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: const Color(0xFF0EA5E9), size: 22),
                const SizedBox(width: 8),
                Text(label, style: TextStyle(color: AuthService.textSecondary, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(color: AuthService.textPrimary, fontSize: 15.5, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabelWithMiniMic({
    required String title,
    required String targetField,
    required String promptText,
    String? leadingEmoji,
  }) {
    return Row(
      children: [
        if (leadingEmoji != null) Text(leadingEmoji, style: const TextStyle(fontSize: 18)),
        Flexible(
          child: Text(
            title,
            style: TextStyle(
              color: AuthService.textPrimary,
              fontSize: leadingEmoji != null ? 14.5 : 15.5,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.appListenables,
      builder: (context, _) {
        final bool isDark = AuthService.isDarkMode;
        return Scaffold(
          backgroundColor: AuthService.bgColor,
          body: Stack(
            children: [
              Positioned(
                top: -40,
                right: -50,
                child: Container(
                  width: 230,
                  height: 230,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.25 : 0.14),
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
                      // --- HEADER ---
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 16),
                              child: Icon(Icons.arrow_back_rounded, color: AuthService.textPrimary, size: 26),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              AuthService.tr('Tambah Tugas Baru', 'Add New Task', 'إضافة مهمة جديدة'),
                              style: TextStyle(color: AuthService.textPrimary, fontSize: 21, fontWeight: FontWeight.bold),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _bukaAsistenSuaraAI(langsungRekam: true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFF0EA5E9)]),
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF7C4DFF).withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.mic_rounded, color: Colors.white, size: 18),
                                  const SizedBox(width: 5),
                                  Text(
                                    AuthService.tr('Suara AI', 'AI Voice', 'صوت AI'),
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),

                      // --- KARTU ASISTEN SUARA AI & PANDUAN UCAPAN ---
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isDark
                                ? [const Color(0xFF1E1B4B), const Color(0xFF0F172A)]
                                : [const Color(0xFFEDE9FE), const Color(0xFFE0F2FE)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.45), width: 1.3),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFF0EA5E9)]),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.mic_rounded, color: Colors.white, size: 24),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        AuthService.tr('Isi Otomatis dengan Suara AI ✨', 'Auto-Fill with AI Voice ✨', 'ملء تلقائي بصوت الذكاء الاصطناعي ✨'),
                                        style: TextStyle(color: AuthService.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w800),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        AuthService.tr(
                                          'Bisa bicara sekaligus ATAU satu-satu (Pause & Continue) tanpa takut teks hilang.',
                                          'Speak all at once OR step-by-step (Pause & Continue) without losing text.',
                                          'تحدث دفعة واحدة أو خطوة بخطوة دون فقدان النص.',
                                        ),
                                        style: TextStyle(color: AuthService.textSecondary, fontSize: 11.5, height: 1.3),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AuthService.tr(
                                      '💡 Format Ucapan (Bisa Jeda & Lanjut Satu per Satu):',
                                      '💡 Voice Format (Can Pause & Continue Step-by-Step):',
                                      '💡 صيغة النطق (يمكنك التوقف والمتابعة خطوة بخطوة):',
                                    ),
                                    style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 11.5, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '"Judul tugas [Judul]" ➔ Lanjut ➔ "Mata kuliah $_matkulTerpilih" ➔ Lanjut ➔ "Deskripsi [Detail]" ➔ Lanjut ➔ "Deadline [Kapan]" ➔ Lanjut ➔ "Ingatkan [Kapan]"',
                                    style: TextStyle(color: AuthService.textPrimary, fontSize: 11.5, fontStyle: FontStyle.italic, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF7C4DFF),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    onPressed: () => _bukaAsistenSuaraAI(langsungRekam: true),
                                    icon: const Icon(Icons.mic_rounded, size: 18),
                                    label: Text(
                                      AuthService.tr('Mulai Bicara Sekarang', 'Start Speaking Now', 'ابدأ التحدث الآن'),
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF7C4DFF),
                                    side: const BorderSide(color: Color(0xFF7C4DFF)),
                                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  onPressed: () => _bukaAsistenSuaraAI(langsungRekam: false),
                                  icon: const Icon(Icons.menu_book_rounded, size: 16),
                                  label: Text(
                                    AuthService.tr('Panduan & Tes', 'Guide & Test', 'الدليل والتجربة'),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // --- JUDUL TUGAS ---
                      _buildLabelWithMiniMic(
                        title: AuthService.tr('Judul Tugas', 'Task Title', 'عنوان المهمة'),
                        targetField: 'judul',
                        promptText: 'Sebutkan Judul Tugasnya saja (contoh: Makalah Bahasa Indonesia)...',
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: AuthService.inputColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AuthService.borderColor),
                        ),
                        child: TextField(
                          controller: _judulController,
                          style: TextStyle(color: AuthService.textPrimary, fontSize: 14.5),
                          decoration: InputDecoration(
                            hintText: AuthService.tr('Contoh: Project Akhir...', 'Example: Final Project...', 'مثال: المشروع النهائي...'),
                            hintStyle: TextStyle(color: AuthService.textHint, fontSize: 14),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // --- MATA KULIAH DROPDOWN ---
                      _buildLabelWithMiniMic(
                        title: AuthService.tr('Mata Kuliah', 'Course', 'المادة الدراسية'),
                        targetField: 'matkul',
                        promptText: 'Sebutkan Nama Mata Kuliahnya (contoh: $_matkulTerpilih)...',
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        decoration: BoxDecoration(
                          color: AuthService.inputColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AuthService.borderColor),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _matkulTerpilih,
                            isExpanded: true,
                            dropdownColor: AuthService.cardColor,
                            icon: Icon(Icons.keyboard_arrow_down_rounded, color: AuthService.textPrimary),
                            style: TextStyle(color: AuthService.textPrimary, fontSize: 14.5),
                            items: _daftarMatkul.map((nama) {
                              return DropdownMenuItem<String>(
                                value: nama,
                                child: Text(nama),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _matkulTerpilih = val);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // --- DESKRIPSI TUGAS ---
                      _buildLabelWithMiniMic(
                        title: AuthService.tr('Deskripsi Tugas', 'Task Description', 'وصف المهمة'),
                        targetField: 'deskripsi',
                        promptText: 'Sebutkan Deskripsi atau Detail Tugasnya...',
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: AuthService.inputColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AuthService.borderColor),
                        ),
                        child: TextField(
                          controller: _deskripsiController,
                          maxLines: 4,
                          style: TextStyle(color: AuthService.textPrimary, fontSize: 14.5),
                          decoration: InputDecoration(
                            hintText: AuthService.tr('Detail pengerjaan...', 'Work details...', 'تفاصيل العمل...'),
                            hintStyle: TextStyle(color: AuthService.textHint, fontSize: 14),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),

                      // --- TENGGAT TUGAS (DEADLINE) ---
                      _buildLabelWithMiniMic(
                        leadingEmoji: '📅 ',
                        title: AuthService.tr('Tenggat Tugas (Deadline)', 'Task Deadline', 'الموعد النهائي للمهمة'),
                        targetField: 'deadline',
                        promptText: 'Sebutkan Kapan Deadlinenya (contoh: minggu depan jam 1 siang)...',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _buildDateTimeBox(
                              icon: Icons.edit_calendar_rounded,
                              label: AuthService.tr('Tanggal', 'Date', 'التاريخ'),
                              value: '${_deadlineDate.day}/${_deadlineDate.month}/${_deadlineDate.year}',
                              onTap: () async {
                                FocusScope.of(context).unfocus();
                                final today = _today;
                                final initial = _deadlineDate.isBefore(today) ? today : _deadlineDate;
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: initial,
                                  firstDate: today,
                                  lastDate: DateTime(2100),
                                  selectableDayPredicate: (day) => !day.isBefore(today),
                                );
                                if (picked != null) {
                                  setState(() {
                                    _deadlineDate = picked;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildDateTimeBox(
                              icon: Icons.access_time_filled_rounded,
                              label: AuthService.tr('Jam', 'Time', 'الوقت'),
                              value: _formatTime12H(_deadlineTime),
                              onTap: () async {
                                FocusScope.of(context).unfocus();
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: _deadlineTime,
                                );
                                if (picked != null) setState(() => _deadlineTime = picked);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // --- MULAI INGATKAN SAYA (SISTEM REWEL) ---
                      _buildLabelWithMiniMic(
                        leadingEmoji: '🔔 ',
                        title: AuthService.tr('Mulai Ingatkan Saya (Sistem Rewel)', 'Start Reminding Me (Nagging Mode)', 'ابدأ بتذكيري (التذكير المتكرر)'),
                        targetField: 'reminder',
                        promptText: 'Sebutkan Kapan Minta Diingatkan (contoh: besok jam 8 pagi)...',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _buildDateTimeBox(
                              icon: Icons.notifications_active_rounded,
                              label: AuthService.tr('Tanggal', 'Date', 'التاريخ'),
                              value: '${_reminderDate.day}/${_reminderDate.month}/${_reminderDate.year}',
                              onTap: () async {
                                FocusScope.of(context).unfocus();
                                final today = _today;
                                final initial = _reminderDate.isBefore(today) ? today : _reminderDate;
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: initial,
                                  firstDate: today,
                                  lastDate: DateTime(2100),
                                  selectableDayPredicate: (day) => !day.isBefore(today),
                                );
                                if (picked != null) {
                                  setState(() {
                                    _reminderDate = picked;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildDateTimeBox(
                              icon: Icons.schedule_rounded,
                              label: AuthService.tr('Jam', 'Time', 'الوقت'),
                              value: _formatTime12H(_reminderTime),
                              onTap: () async {
                                FocusScope.of(context).unfocus();
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: _reminderTime,
                                );
                                if (picked != null) setState(() => _reminderTime = picked);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        AuthService.tr(
                          '*Aplikasi akan mengirim notifikasi tiap 2 jam sejak waktu ini.',
                          '*The app will send notifications every 2 hours starting from this time.',
                          '*سيرسل التطبيق إشعارات كل ساعتين بدءاً من هذا الوقت.',
                        ),
                        style: TextStyle(color: AuthService.textSecondary, fontSize: 11.5, fontStyle: FontStyle.italic),
                      ),
                      const SizedBox(height: 28),

                      // --- TOMBOL SIMPAN & AKTIFKAN ---
                      _isSaving
                          ? const Center(child: CircularProgressIndicator(color: Color(0xFF8B5CF6)))
                          : ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF7C4DFF),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 54),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                elevation: 4,
                              ),
                              onPressed: _simpanTugas,
                              child: Text(
                                AuthService.tr('SIMPAN & AKTIFKAN', 'SAVE & ACTIVATE', 'حفظ وتفعيل'),
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 0.6),
                              ),
                            ),
                      const SizedBox(height: 20),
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

class _ProgressRingPainter extends CustomPainter {
  final double selesaiRatio;
  final double pendingRatio;
  final Color trackColor;

  _ProgressRingPainter({
    required this.selesaiRatio,
    required this.pendingRatio,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeWidth = 11.5;
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = (size.width - strokeWidth) / 2;
    final Rect rect = Rect.fromCircle(center: center, radius: radius);

    final Paint trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    const double startAngle = -math.pi / 2;
    const double fullCircle = 2 * math.pi;

    // 1. Gambar segmen Selesai (Hijau) terlebih dahulu
    if (selesaiRatio > 0) {
      final Paint selesaiPaint = Paint()
        ..color = const Color(0xFF00E676)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        rect,
        startAngle,
        fullCircle * selesaiRatio.clamp(0.0, 1.0),
        false,
        selesaiPaint,
      );
    }

    // 2. Gambar segmen Pending (Oranye) melanjutkan setelah segmen Hijau
    if (pendingRatio > 0) {
      final Paint pendingPaint = Paint()
        ..color = const Color(0xFFFF9100)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;

      canvas.drawArc(
        rect,
        startAngle + fullCircle * selesaiRatio.clamp(0.0, 1.0),
        fullCircle * pendingRatio.clamp(0.0, 1.0),
        false,
        pendingPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) {
    return oldDelegate.selesaiRatio != selesaiRatio ||
        oldDelegate.pendingRatio != pendingRatio ||
        oldDelegate.trackColor != trackColor;
  }
}
