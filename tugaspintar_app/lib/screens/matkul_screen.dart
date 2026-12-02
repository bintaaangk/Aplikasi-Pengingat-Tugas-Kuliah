import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import 'dashboard_screen.dart';
import 'settings_screen.dart';
import 'riwayat_screen.dart';

class MatkulScreen extends StatefulWidget {
  const MatkulScreen({super.key});

  @override
  State<MatkulScreen> createState() => _MatkulScreenState();
}

class _MatkulScreenState extends State<MatkulScreen> with SingleTickerProviderStateMixin {
  List<dynamic> _semuaMatkul = [];
  bool _isLoading = true;

  late AnimationController _listAnimController;

  final List<Color> _pilihanWarna = [
    const Color(0xFF3B82F6),
    const Color(0xFFEF4444),
    const Color(0xFF10B981),
    const Color(0xFFF59E0B),
    const Color(0xFF8B5CF6),
    const Color(0xFF06B6D4),
    const Color(0xFFF97316),
    const Color(0xFF8B4513),
  ];

  @override
  void initState() {
    super.initState();
    _listAnimController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _ambilDataMatkul();
  }

  @override
  void dispose() {
    _listAnimController.dispose();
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

  Future<void> _ambilDataMatkul() async {
    if (AuthService.ramMatkul.isNotEmpty) {
      setState(() {
        _semuaMatkul = List.from(AuthService.ramMatkul);
        _isLoading = false;
      });
      _listAnimController.forward(from: 0.0);
    } else {
      setState(() => _isLoading = true);
    }

    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');

    try {
      final response = await http
          .get(
            Uri.parse('${AuthService.baseUrl}/mata-kuliah'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        AuthService.ramMatkul = jsonDecode(response.body)['data'] ?? [];
        if (mounted) {
          setState(() {
            _semuaMatkul = List.from(AuthService.ramMatkul);
            _isLoading = false;
          });
          if (_listAnimController.value == 0.0) {
            _listAnimController.forward(from: 0.0);
          }
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ===========================================================================
  // FUNGSI UNTUK MATA KULIAH / KATEGORI
  // ===========================================================================
  Future<void> _tambahMatkul(String nama, Color warna) async {
    String colorHex = warna.toARGB32().toRadixString(16);
    String namaDisimpan = "$nama|$colorHex";
    final int tempId = DateTime.now().millisecondsSinceEpoch;

    setState(() {
      _semuaMatkul.insert(0, {'id': tempId, 'nama_matkul': namaDisimpan});
      AuthService.ramMatkul = List.from(_semuaMatkul);
      _isLoading = false;
    });
    if (_listAnimController.value < 1.0 && !_listAnimController.isAnimating) {
      _listAnimController.value = 1.0;
    }

    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');

    try {
      final response = await http
          .post(
            Uri.parse('${AuthService.baseUrl}/mata-kuliah'),
            headers: AuthService.getHeaders(token, isJson: true),
            body: jsonEncode({'nama_matkul': namaDisimpan}),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 201 || response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final savedMatkul = decoded['data'];
        if (savedMatkul != null) {
          final idx = _semuaMatkul.indexWhere((m) => m['id'] == tempId);
          if (idx != -1) {
            _semuaMatkul[idx] = savedMatkul;
          } else {
            _semuaMatkul.insert(0, savedMatkul);
          }
          AuthService.ramMatkul = List.from(_semuaMatkul);
        }
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Mata Kuliah Ditambahkan!'),
              backgroundColor: Color(0xFF10B981),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        _semuaMatkul.removeWhere((m) => m['id'] == tempId);
        AuthService.ramMatkul = List.from(_semuaMatkul);
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Gagal di API: ${response.body}', style: const TextStyle(color: Colors.white)),
              backgroundColor: const Color(0xFFFF5252),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      _semuaMatkul.removeWhere((m) => m['id'] == tempId);
      AuthService.ramMatkul = List.from(_semuaMatkul);
      if (mounted) setState(() {});
    }
  }

  Future<void> _editMatkul(int id, String namaBaru, Color warnaBaru) async {
    String colorHex = warnaBaru.toARGB32().toRadixString(16);
    String namaDisimpan = "$namaBaru|$colorHex";

    setState(() {
      final idx = _semuaMatkul.indexWhere((m) => m['id'] == id);
      if (idx != -1) {
        _semuaMatkul[idx]['nama_matkul'] = namaDisimpan;
        AuthService.ramMatkul = List.from(_semuaMatkul);
      }
    });

    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');

    try {
      final response = await http
          .put(
            Uri.parse('${AuthService.baseUrl}/mata-kuliah/$id'),
            headers: AuthService.getHeaders(token, isJson: true),
            body: jsonEncode({'nama_matkul': namaDisimpan}),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200 && response.statusCode != 201) {
        _ambilDataMatkul();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal Edit: ${response.body}'), backgroundColor: Colors.red));
        }
      }
    } catch (e) {
      _ambilDataMatkul();
    }
  }

  Future<void> _hapusMatkul(int id) async {
    final idx = _semuaMatkul.indexWhere((m) => m['id'] == id);
    if (idx == -1) return;
    final deletedItem = _semuaMatkul[idx];
    setState(() {
      _semuaMatkul.removeWhere((m) => m['id'] == id);
      AuthService.ramMatkul = List.from(_semuaMatkul);
    });

    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');

    try {
      final response = await http
          .delete(
            Uri.parse('${AuthService.baseUrl}/mata-kuliah/$id'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        _semuaMatkul.insert(0, deletedItem);
        AuthService.ramMatkul = List.from(_semuaMatkul);
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal Hapus: ${response.body}'), backgroundColor: Colors.red));
        }
      }
    } catch (e) {
      _semuaMatkul.insert(0, deletedItem);
      AuthService.ramMatkul = List.from(_semuaMatkul);
      if (mounted) setState(() {});
    }
  }

  void _bukaFormMatkul({bool isEdit = false, dynamic matkulData}) {
    FocusScope.of(context).unfocus();
    String namaAsli = "";
    Color warnaTerpilih = _pilihanWarna[0];

    if (isEdit && matkulData != null) {
      String mentah = (matkulData['nama_matkul'] ?? '').toString();
      if (mentah.contains('|')) {
        var parts = mentah.split('|');
        namaAsli = parts[0];
        try {
          warnaTerpilih = Color(int.parse(parts[1], radix: 16));
        } catch (_) {}
      } else {
        namaAsli = mentah;
      }
    }

    final namaController = TextEditingController(text: namaAsli);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AuthService.cardColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(modalContext).viewInsets.bottom, left: 24, right: 24, top: 16),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AuthService.textMuted, borderRadius: BorderRadius.circular(10)))),
                    const SizedBox(height: 24),
                    Text(isEdit ? AuthService.tr('Edit Mata Kuliah ✏️', 'Edit Course ✏️', 'تعديل المادة ✏️') : AuthService.tr('Tambah Mata Kuliah 📚', 'Add Course 📚', 'إضافة مادة 📚'), style: TextStyle(color: AuthService.textPrimary, fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 20),
                    Container(
                      decoration: BoxDecoration(
                        color: AuthService.inputColor,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AuthService.borderColor),
                      ),
                      child: TextField(
                        controller: namaController,
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 16),
                        decoration: InputDecoration(
                          labelText: AuthService.tr('Nama Mata Kuliah', 'Course Name', 'اسم المادة'),
                          labelStyle: TextStyle(color: AuthService.textHint, fontSize: 12),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(AuthService.tr('Pilih Warna Label:', 'Select Label Color:', 'اختر لون التسمية:'), style: TextStyle(color: AuthService.textSecondary, fontSize: 14)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: _pilihanWarna.map((warna) {
                        bool isSelected = warnaTerpilih == warna;
                        return GestureDetector(
                          onTap: () {
                            FocusScope.of(modalContext).unfocus();
                            setModalState(() => warnaTerpilih = warna);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 45,
                            height: 45,
                            decoration: BoxDecoration(
                              color: warna,
                              shape: BoxShape.circle,
                              border: isSelected ? Border.all(color: AuthService.textPrimary, width: 2) : null,
                              boxShadow: isSelected ? [BoxShadow(color: warna.withValues(alpha: 0.6), blurRadius: 10, spreadRadius: 2)] : [],
                            ),
                            child: isSelected ? const Icon(Icons.check, color: Colors.white, size: 24) : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 40),
                    Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF60A5FA), Color(0xFF8B5CF6)]),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          minimumSize: const Size(double.infinity, 55),
                        ),
                        onPressed: () {
                          final namaInput = namaController.text.trim();
                          if (namaInput.isNotEmpty) {
                            FocusScope.of(modalContext).unfocus();
                            Navigator.pop(sheetContext);
                            if (isEdit) {
                              _editMatkul(matkulData['id'], namaInput, warnaTerpilih);
                            } else {
                              _tambahMatkul(namaInput, warnaTerpilih);
                            }
                          }
                        },
                        child: Text(AuthService.tr('SIMPAN', 'SAVE', 'حفظ'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _tampilkanDialogHapus(dynamic matkulData) {
    String mentah = (matkulData['nama_matkul'] ?? '').toString();
    String namaAsli = mentah.contains('|') ? mentah.split('|')[0] : mentah;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: AuthService.cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: AuthService.borderColor)),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AuthService.tr('Hapus Mata Kuliah?', 'Delete Course?', 'حذف المادة؟'), style: TextStyle(color: AuthService.textPrimary, fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Text(AuthService.tr("Apakah kamu yakin ingin\nmenghapus '$namaAsli'?", "Are you sure you want to\ndelete '$namaAsli'?", "هل أنت متأكد من حذف '$namaAsli'؟"), style: TextStyle(color: AuthService.textSecondary, fontSize: 15, height: 1.4)),
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(AuthService.tr('Batal', 'Cancel', 'إلغاء'), style: TextStyle(color: AuthService.textSecondary, fontSize: 16))),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF5252), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        _hapusMatkul(matkulData['id']);
                      },
                      child: Text(AuthService.tr('Hapus', 'Delete', 'حذف'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _bukaFormTambahTugas() async {
    FocusScope.of(context).unfocus();
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const TambahTugasScreen()),
    );
    if (result == true && mounted) {
      _pindahScreen(context, const DashboardScreen());
    }
  }

  // ===========================================================================
  // WIDGET UI
  // ===========================================================================
  Widget _buildNavItem(IconData icon, String label, bool isSelected, VoidCallback onTap) {
    final Color activeColor = const Color(0xFF0EA5E9);
    final Color color = isSelected ? activeColor : AuthService.textMuted;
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
        final bool isDark = AuthService.isDarkMode;
        return Scaffold(
          backgroundColor: AuthService.bgColor,
          floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
          floatingActionButton: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF7C4DFF),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C4DFF).withValues(alpha: 0.45),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: FloatingActionButton(
              heroTag: null,
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: const CircleBorder(),
              onPressed: _bukaFormTambahTugas,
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
                _buildNavItem(Icons.book_rounded, AuthService.tr('Matkul', 'Courses', 'المواد'), true, () {}),
                const SizedBox(width: 40),
                _buildNavItem(Icons.check_box_rounded, AuthService.tr('Riwayat', 'History', 'السجل'), false, () => _pindahScreen(context, const RiwayatScreen())),
                _buildNavItem(Icons.person_rounded, AuthService.tr('Profil', 'Profile', 'الملف'), false, () => _pindahScreen(context, const SettingsScreen())),
              ],
            ),
          ),
          body: Stack(
            children: [
              Positioned(
                top: -150,
                right: -100,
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
                bottom: -50,
                left: -100,
                child: Container(
                  width: 400,
                  height: 400,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [Colors.blue.withValues(alpha: isDark ? 0.15 : 0.10), Colors.transparent]),
                  ),
                ),
              ),
              SafeArea(
                child: RefreshIndicator(
                  color: const Color(0xFF8B5CF6),
                  backgroundColor: AuthService.cardColor,
                  onRefresh: _ambilDataMatkul,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(AuthService.tr('Mata Kuliah', 'Courses', 'المواد الدراسية'), style: TextStyle(color: AuthService.textPrimary, fontSize: 24, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 30),

                        // KARTU KELOLA MATA KULIAH
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: AuthService.cardColor,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: AuthService.borderColor),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(AuthService.tr('Kelola Mata Kuliah 📚', 'Manage Courses 📚', 'إدارة المواد الدراسية 📚'), style: TextStyle(color: AuthService.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  Text(AuthService.tr('Beri warna tugasmu agar lebih rapi.', 'Color-code your tasks to stay organized.', 'لوّن مهامك لتبدو أكثر تنظيماً.'), style: TextStyle(color: AuthService.textSecondary, fontSize: 12)),
                                ],
                              ),
                              GestureDetector(
                                onTap: () => _bukaFormMatkul(isEdit: false),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: const BoxDecoration(color: Color(0xFF8B5CF6), shape: BoxShape.circle),
                                  child: const Icon(Icons.add, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        if (_isLoading)
                          const Padding(
                            padding: EdgeInsets.only(top: 60.0),
                            child: Center(child: CircularProgressIndicator(color: Color(0xFF8B5CF6))),
                          )
                        else if (_semuaMatkul.isEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 60.0),
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(24),
                                    decoration: BoxDecoration(shape: BoxShape.circle, color: AuthService.cardColor),
                                    child: Icon(Icons.library_books_rounded, size: 60, color: AuthService.textMuted),
                                  ),
                                  const SizedBox(height: 20),
                                  Text(AuthService.tr('Belum Ada Mata Kuliah', 'No Courses Yet', 'لا توجد مواد دراسية بعد'), style: TextStyle(color: AuthService.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 8),
                                  Text(
                                    AuthService.tr(
                                      'Ketuk tombol + di atas untuk\nmenambah mata kuliah.',
                                      'Tap the + button above to\nadd a course.',
                                      'اضغط على زر + أعلاه لإضافة\nمادة دراسية.',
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
                              itemCount: _semuaMatkul.length,
                              itemBuilder: (context, index) {
                                final matkul = _semuaMatkul[index];
                                return _buildMatkulCard(matkul);
                              },
                            ),
                          ),
                        const SizedBox(height: 90),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMatkulCard(dynamic matkul) {
    String mentah = (matkul['nama_matkul'] ?? '').toString();
    String namaAsli = mentah;
    Color warnaLabel = const Color(0xFF3B82F6);

    if (mentah.contains('|')) {
      var parts = mentah.split('|');
      namaAsli = parts[0];
      try {
        warnaLabel = Color(int.parse(parts[1], radix: 16));
      } catch (_) {}
    }

    String hurufPertama = namaAsli.isNotEmpty ? namaAsli[0].toUpperCase() : 'M';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: AuthService.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuthService.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: AuthService.isDarkMode ? 0.2 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 45,
            height: 45,
            decoration: BoxDecoration(
              color: warnaLabel.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: warnaLabel, width: 1.5),
            ),
            child: Center(child: Text(hurufPertama, style: TextStyle(color: warnaLabel, fontSize: 18, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(width: 16),
          Expanded(child: Text(namaAsli, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AuthService.textPrimary))),
          IconButton(icon: Icon(Icons.edit_rounded, color: AuthService.textSecondary, size: 22), onPressed: () => _bukaFormMatkul(isEdit: true, matkulData: matkul)),
          IconButton(icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFFF5252), size: 24), onPressed: () => _tampilkanDialogHapus(matkul)),
        ],
      ),
    );
  }
}
