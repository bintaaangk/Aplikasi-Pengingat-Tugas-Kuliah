import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import '../services/auth_service.dart';
import '../services/alarm_service.dart';

class DetailTaskScreen extends StatefulWidget {
  final dynamic tugas;
  final Color warnaMatkul;
  final bool autoStartWorking;

  const DetailTaskScreen({
    super.key,
    required this.tugas,
    required this.warnaMatkul,
    this.autoStartWorking = false,
  });

  @override
  State<DetailTaskScreen> createState() => _DetailTaskScreenState();
}

class _DetailTaskScreenState extends State<DetailTaskScreen> {
  bool _isLoading = false;
  bool _sedangDikerjakan = false;

  File? _buktiFoto;
  final TextEditingController _laporanController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    if (widget.autoStartWorking) {
      _sedangDikerjakan = true;
    }
  }

  @override
  void dispose() {
    _laporanController.dispose();
    super.dispose();
  }

  void _mulaiKerjakan() {
    setState(() {
      _sedangDikerjakan = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Semangat mengerjakan tugas! 🔥'),
        backgroundColor: Color(0xFF8B5CF6),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // LOGIKA KAMERA ANTI-FREEZE
  Future<void> _ambilFotoBukti() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        preferredCameraDevice: CameraDevice.rear,
      );
      if (photo != null && mounted) {
        setState(() {
          _buktiFoto = File(photo.path);
        });
      }
    } catch (e) {
      debugPrint('Error Kamera: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Akses kamera gagal atau dibatalkan.'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  Future<void> _selesaikanTugas() async {
    setState(() => _isLoading = true);
    await AuthService.initBaseUrl();
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');

    int taskId = widget.tugas['id'];

    // 1. Batalkan alarm dan tandai selesai di memori HP terlebih dahulu
    await AlarmService.cancelTaskAlarms(taskId);

    final idx = AuthService.ramTugas.indexWhere((t) => t['id'] == taskId);
    if (idx != -1) {
      final updatedData = Map<String, dynamic>.from(AuthService.ramTugas[idx]);
      updatedData['status'] = 'Selesai';
      updatedData['bukti_laporan'] = _laporanController.text.trim();
      if (_buktiFoto != null) {
        updatedData['local_bukti_foto'] = _buktiFoto!.path;
      }
      AuthService.ramTugas[idx] = updatedData;
    }
    await AuthService.simpanCacheLokal();

    // 2. Kirim update status dan bukti foto ke server
    try {
      var request = http.MultipartRequest('POST', Uri.parse('${AuthService.baseUrl}/tugas/$taskId'));

      request.headers.addAll(AuthService.getHeaders(token));

      request.fields['_method'] = 'PUT';
      request.fields['status'] = 'Selesai';
      request.fields['bukti_laporan'] = _laporanController.text.trim();

      if (_buktiFoto != null) {
        request.files.add(await http.MultipartFile.fromPath(
          'bukti_foto',
          _buktiFoto!.path,
        ));
      }

      var streamedResponse = await request.send().timeout(const Duration(seconds: 10));
      var response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        try {
          final decoded = jsonDecode(response.body);
          if (decoded['data'] != null) {
            final serverData = Map<String, dynamic>.from(decoded['data']);
            if (_buktiFoto != null) {
              serverData['local_bukti_foto'] = _buktiFoto!.path;
            }
            final rIdx = AuthService.ramTugas.indexWhere((t) => t['id'] == taskId);
            if (rIdx != -1) {
              AuthService.ramTugas[rIdx] = serverData;
            }
            await AuthService.simpanCacheLokal();
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Sync bukti ke server tertunda (Tugas tetap selesai lokal): $e');
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AuthService.tr('Tugas selesai! Dicatat di Riwayat Tugas ✨', 'Task completed! Added to History ✨', 'اكتملت المهمة وتم تسجيلها في السجل ✨'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.pop(context, true);
    }
  }

  void _bukaFormBuktiSelesai() {
    FocusScope.of(context).unfocus();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Container(
              decoration: BoxDecoration(
                color: AuthService.cardColor,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              ),
              padding: EdgeInsets.only(bottom: MediaQuery.of(modalContext).viewInsets.bottom),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(child: Container(width: 48, height: 5, decoration: BoxDecoration(color: AuthService.textMuted, borderRadius: BorderRadius.circular(10)))),
                      const SizedBox(height: 24),
                      Text(AuthService.tr('Validasi Penyelesaian Tugas', 'Task Completion Validation', 'التحقق من إكمال المهمة'), style: TextStyle(color: AuthService.textPrimary, fontSize: 22, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text(AuthService.tr('Sistem wajib menerima bukti hasil kerjamu.', 'The system requires proof of your completed work.', 'يتطلب النظام إثباتاً لعملك المكتمل.'), style: TextStyle(color: AuthService.textSecondary, fontSize: 14)),
                      const SizedBox(height: 24),

                      Text(AuthService.tr('Bukti Foto (Wajib)', 'Photo Proof (Required)', 'صورة الإثبات (مطلوب)'), style: TextStyle(color: AuthService.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () async {
                          FocusScope.of(modalContext).unfocus();
                          await _ambilFotoBukti();
                          setModalState(() {});
                        },
                        child: Container(
                          width: double.infinity,
                          height: 160,
                          decoration: BoxDecoration(
                            color: AuthService.inputColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _buktiFoto == null ? AuthService.borderColor : const Color(0xFF00E676),
                              width: 1.5,
                              style: BorderStyle.solid,
                            ),
                          ),
                          child: _buktiFoto == null
                              ? Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(color: AuthService.cardColor, shape: BoxShape.circle),
                                      child: Icon(Icons.camera_alt_rounded, color: AuthService.textSecondary, size: 32),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(AuthService.tr('Ketuk untuk memotret tugas', 'Tap to take a photo of the task', 'اضغط لالتقاط صورة للمهمة'), style: TextStyle(color: AuthService.textSecondary, fontSize: 14)),
                                  ],
                                )
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.file(_buktiFoto!, fit: BoxFit.cover, width: double.infinity),
                                ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      Text(AuthService.tr('Laporan Pengerjaan (Wajib)', 'Work Report (Required)', 'تقرير العمل (مطلوب)'), style: TextStyle(color: AuthService.textPrimary, fontSize: 13, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _laporanController,
                        maxLines: 4,
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 15),
                        decoration: InputDecoration(
                          hintText: AuthService.tr('Jelaskan apa saja yang sudah kamu kerjakan atau kumpulkan...', 'Describe what you have worked on or submitted...', 'اشرح ما قمت بإنجازه أو تسليمه...'),
                          hintStyle: TextStyle(color: AuthService.textHint),
                          filled: true,
                          fillColor: AuthService.inputColor,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AuthService.borderColor)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AuthService.borderColor)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF00E676), width: 1.5)),
                        ),
                      ),
                      const SizedBox(height: 32),

                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00E676),
                          foregroundColor: Colors.black,
                          minimumSize: const Size(double.infinity, 55),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () {
                          if (_buktiFoto == null) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AuthService.tr('Foto bukti wajib dilampirkan! 📸', 'Photo proof is required! 📸', 'صورة الإثبات مطلوبة! 📸')), backgroundColor: Colors.red));
                            return;
                          }
                          if (_laporanController.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AuthService.tr('Laporan pengerjaan wajib diisi! 📝', 'Work report is required! 📝', 'تقرير العمل مطلوب! 📝')), backgroundColor: Colors.red));
                            return;
                          }
                          FocusScope.of(modalContext).unfocus();
                          Navigator.pop(sheetContext);
                          _selesaikanTugas();
                        },
                        child: Text(AuthService.tr('Tugas Selesai & Kirim Bukti', 'Complete Task & Submit Proof', 'إكمال المهمة وإرسال الإثبات'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatDateTime(String? raw) {
    if (raw == null || raw.isEmpty || raw == '-') {
      return AuthService.tr('Tidak diatur', 'Not set', 'غير محدد');
    }
    try {
      final dt = DateTime.parse(raw);
      const bulanId = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
      final jam = dt.hour.toString().padLeft(2, '0');
      final menit = dt.minute.toString().padLeft(2, '0');
      return '${dt.day} ${bulanId[dt.month - 1]} ${dt.year}\n$jam:$menit WITA';
    } catch (_) {
      return raw;
    }
  }

  String _getCountdownText(String? deadlineStr) {
    if (deadlineStr == null || deadlineStr.isEmpty || deadlineStr == '-') {
      return AuthService.tr('Tenggat waktu fleksibel', 'Flexible deadline', 'موعد نهائي مرن');
    }
    try {
      final deadline = DateTime.parse(deadlineStr);
      final diff = deadline.difference(DateTime.now());
      if (diff.isNegative) {
        return AuthService.tr('⚠️ Melewati batas waktu tenggat!', '⚠️ Past the deadline!', '⚠️ تجاوز الموعد النهائي!');
      }
      final days = diff.inDays;
      final hours = diff.inHours % 24;
      final minutes = diff.inMinutes % 60;
      if (days > 0) {
        return AuthService.tr(
          '⏳ Sisa waktu: $days hari $hours jam lagi',
          '⏳ Time left: $days days $hours hours',
          '⏳ الوقت المتبقي: $days يوم و $hours ساعة',
        );
      } else if (hours > 0) {
        return AuthService.tr(
          '🔥 Sisa waktu: $hours jam $minutes menit lagi!',
          '🔥 Time left: $hours hrs $minutes mins!',
          '🔥 الوقت المتبقي: $hours ساعة و $minutes دقيقة!',
        );
      } else {
        return AuthService.tr(
          '🚨 Kurang dari $minutes menit lagi!',
          '🚨 Less than $minutes minutes left!',
          '🚨 أقل من $minutes دقيقة متبقية!',
        );
      }
    } catch (_) {
      return deadlineStr;
    }
  }

  BoxDecoration _unifiedGlowCardDecoration(bool isDark) {
    const Color themeAccent = Color(0xFF7C4DFF);
    return BoxDecoration(
      gradient: LinearGradient(
        colors: isDark
            ? [Color.alphaBlend(themeAccent.withValues(alpha: 0.11), AuthService.cardColor), AuthService.cardColor]
            : [Color.alphaBlend(themeAccent.withValues(alpha: 0.045), Colors.white), Colors.white],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: themeAccent.withValues(alpha: isDark ? 0.34 : 0.22), width: 1.3),
      boxShadow: [
        BoxShadow(color: themeAccent.withValues(alpha: isDark ? 0.16 : 0.08), blurRadius: 18, offset: const Offset(0, 6)),
      ],
    );
  }

  Widget _buildGlowIconBadge(IconData icon) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7C4DFF), Color(0xFF0EA5E9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(color: const Color(0xFF7C4DFF).withValues(alpha: 0.32), blurRadius: 8, offset: const Offset(0, 3)),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 17),
    );
  }

  Widget _buildInfoTile({required bool isDark, required IconData icon, required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _unifiedGlowCardDecoration(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildGlowIconBadge(icon),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(color: AuthService.textPrimary, fontSize: 13, fontWeight: FontWeight.w800, height: 1.35),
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
        final t = widget.tugas;
        bool sudahSelesai = t['status'] == 'Selesai';
        String judul = t['judul'] ?? 'Tanpa Judul';
        String kategori = t['sumber'] ?? 'Umum';
        String deskripsi = t['deskripsi'] == null || t['deskripsi'] == '-' || t['deskripsi'] == ''
            ? AuthService.tr('Tidak ada deskripsi untuk tugas ini.', 'No description for this task.', 'لا يوجد وصف لهذه المهمة.')
            : t['deskripsi'];

        String deadlineStr = (t['tanggal_deadline'] ?? '').toString();
        String prioritasDinamis = AuthService.tr('Rendah 🟢', 'Low 🟢', 'منخفض 🟢');
        Color warnaPrioritas = const Color(0xFF10B981);

        if (deadlineStr.isNotEmpty && deadlineStr != '-') {
          try {
            DateTime deadline = DateTime.parse(deadlineStr);
            Duration selisih = deadline.difference(DateTime.now());

            if (selisih.inDays > 4) {
              prioritasDinamis = AuthService.tr('Rendah 🟢', 'Low 🟢', 'منخفض 🟢');
              warnaPrioritas = const Color(0xFF10B981);
            } else if (selisih.inDays > 1 && selisih.inDays <= 4) {
              prioritasDinamis = AuthService.tr('Sedang 🟡', 'Medium 🟡', 'متوسط 🟡');
              warnaPrioritas = const Color(0xFFF59E0B);
            } else {
              prioritasDinamis = AuthService.tr('Mendesak 🔴', 'Urgent 🔴', 'عاجل 🔴');
              warnaPrioritas = const Color(0xFFF43F5E);
            }
          } catch (e) {
            // Abaikan
          }
        }

        return Scaffold(
          backgroundColor: AuthService.bgColor,
          body: Stack(
            children: [
              Positioned(
                top: -100,
                left: -80,
                child: Container(
                  width: 340,
                  height: 340,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [const Color(0xFF7C4DFF).withValues(alpha: isDark ? 0.22 : 0.14), Colors.transparent]),
                  ),
                ),
              ),
              Positioned(
                bottom: 40,
                right: -90,
                child: Container(
                  width: 360,
                  height: 360,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [const Color(0xFF0EA5E9).withValues(alpha: isDark ? 0.18 : 0.11), Colors.transparent]),
                  ),
                ),
              ),
              SafeArea(
            child: Column(
              children: [
                // --- TOP APP BAR ---
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_ios_new_rounded, color: AuthService.textPrimary, size: 20),
                        onPressed: () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: AuthService.cardColor,
                          padding: const EdgeInsets.all(12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: AuthService.borderColor),
                          ),
                        ),
                      ),
                      Text(
                        AuthService.tr('Detail Tugas', 'Task Details', 'تفاصيل المهمة'),
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7C4DFF).withValues(alpha: isDark ? 0.18 : 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.35)),
                        ),
                        child: const Icon(Icons.assignment_rounded, color: Color(0xFF7C4DFF), size: 22),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // --- 1. HERO CARD UTAMA (GLOW TEMA KONSISTEN) ---
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? [const Color(0xFF2E1065), const Color(0xFF1E1B4B), const Color(0xFF0F172A)]
                                  : [const Color(0xFF6366F1), const Color(0xFF7C4DFF), const Color(0xFF0EA5E9)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(color: const Color(0xFFA78BFA).withValues(alpha: isDark ? 0.45 : 0.65), width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF7C4DFF).withValues(alpha: isDark ? 0.32 : 0.28),
                                blurRadius: 22,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(25),
                            child: Stack(
                              children: [
                                Positioned(
                                  top: -35,
                                  right: -25,
                                  child: Container(
                                    width: 130,
                                    height: 130,
                                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.10)),
                                  ),
                                ),
                                Positioned(
                                  bottom: -45,
                                  left: -30,
                                  child: Container(
                                    width: 110,
                                    height: 110,
                                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(22),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.20),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.menu_book_rounded, color: Colors.white, size: 13),
                                                const SizedBox(width: 5),
                                                Text(kategori, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  width: 7,
                                                  height: 7,
                                                  decoration: BoxDecoration(color: warnaPrioritas, shape: BoxShape.circle),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  prioritasDinamis,
                                                  style: const TextStyle(color: Color(0xFF1E1B4B), fontSize: 12, fontWeight: FontWeight.w800),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (_sedangDikerjakan && !sudahSelesai)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF10B981),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(Icons.bolt_rounded, color: Colors.white, size: 14),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    AuthService.tr('Sedang Dikerjakan', 'In Progress', 'قيد التنفيذ'),
                                                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 18),
                                      Text(
                                        judul,
                                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.3),
                                      ),
                                      const SizedBox(height: 16),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: isDark ? 0.12 : 0.18),
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.timer_rounded, color: Colors.white, size: 17),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _getCountdownText(deadlineStr),
                                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800),
                                              ),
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
                        ),
                        const SizedBox(height: 18),

                        // --- 2. TENGGAT WAKTU & PENGINGAT (SATU TEMA GLOW SERAGAM) ---
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoTile(
                                isDark: isDark,
                                icon: Icons.calendar_today_rounded,
                                label: AuthService.tr('Tenggat Waktu', 'Deadline', 'الموعد النهائي'),
                                value: _formatDateTime(t['tanggal_deadline']?.toString()),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: _buildInfoTile(
                                isDark: isDark,
                                icon: Icons.notifications_active_rounded,
                                label: AuthService.tr('Pengingat', 'Reminder', 'التذكير'),
                                value: _formatDateTime(t['pengingat']?.toString()),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // --- 3. DESKRIPSI / INSTRUKSI TUGAS ---
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: _unifiedGlowCardDecoration(isDark),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _buildGlowIconBadge(Icons.description_rounded),
                                  const SizedBox(width: 10),
                                  Text(
                                    AuthService.tr('Instruksi / Deskripsi Tugas', 'Task Instructions', 'تعليمات المهمة'),
                                    style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 14, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                deskripsi,
                                style: TextStyle(color: AuthService.textPrimary, fontSize: 14.5, height: 1.6),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // --- 4. INFO PENGINGAT OTOMATIS ---
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: _unifiedGlowCardDecoration(isDark),
                          child: Row(
                            children: [
                              _buildGlowIconBadge(Icons.campaign_rounded),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      AuthService.tr('Pengingat Otomatis Aktif', 'Automatic Reminder Active', 'التذكير التلقائي مفعل'),
                                      style: TextStyle(color: AuthService.textPrimary, fontSize: 13, fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      AuthService.tr(
                                        'Alarm akan berbunyi setiap 2 jam sejak waktu pengingat hingga tugas diselesaikan.',
                                        'Alarm will ring every 2 hours from reminder time until the task is completed.',
                                        'سيرن المنبه كل ساعتين من وقت التذكير حتى إكمال المهمة.',
                                      ),
                                      style: TextStyle(color: AuthService.textSecondary, fontSize: 11.5, height: 1.4),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),

                // --- BOTTOM ACTION BAR ---
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 26),
                  decoration: BoxDecoration(
                    color: AuthService.cardColor,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                    border: Border(top: BorderSide(color: AuthService.borderColor)),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08), blurRadius: 20, offset: const Offset(0, -5))],
                  ),
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF7C4DFF)))
                      : sudahSelesai
                          ? Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFF10B981)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 24),
                                  const SizedBox(width: 10),
                                  Text(
                                    AuthService.tr('TUGAS SUDAH DISELESAIKAN', 'TASK COMPLETED', 'تم إكمال المهمة'),
                                    style: const TextStyle(color: Color(0xFF10B981), fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                                  ),
                                ],
                              ),
                            )
                          : _sedangDikerjakan
                              ? ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF10B981),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    minimumSize: const Size(double.infinity, 56),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                  ),
                                  onPressed: _bukaFormBuktiSelesai,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.camera_alt_rounded, size: 22),
                                      const SizedBox(width: 10),
                                      Text(
                                        AuthService.tr('Kumpulkan Bukti & Selesaikan', 'Submit Proof & Complete', 'إرسال الإثبات وإكمال المهمة'),
                                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                )
                              : ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF7C4DFF),
                                    foregroundColor: Colors.white,
                                    elevation: 6,
                                    shadowColor: const Color(0xFF7C4DFF).withValues(alpha: 0.5),
                                    minimumSize: const Size(double.infinity, 56),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                  ),
                                  onPressed: _mulaiKerjakan,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.play_arrow_rounded, size: 24),
                                      const SizedBox(width: 8),
                                      Text(
                                        AuthService.tr('Mulai Kerjakan Tugas', 'Start Working on Task', 'ابدأ العمل على المهمة'),
                                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ),
                ),
              ],
            ),
          ),
            ],
          ),
        );
      },
    );
  }
}
