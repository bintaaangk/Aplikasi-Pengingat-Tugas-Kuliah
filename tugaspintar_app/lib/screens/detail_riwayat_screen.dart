import 'dart:io';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class DetailRiwayatScreen extends StatelessWidget {
  final dynamic tugas;
  final Color warnaMatkul;

  const DetailRiwayatScreen({super.key, required this.tugas, required this.warnaMatkul});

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

  void _bukaPreviewFoto(BuildContext context, Widget imageWidget, String judul) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: imageWidget,
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF1E293B),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.close_rounded, size: 22),
              ),
            ),
            Positioned(
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B).withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  judul,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBuktiFotoWidget(BuildContext context, String judul) {
    final String localPath = (tugas['local_bukti_foto'] ?? '').toString().trim();
    final String rawServerPath = (tugas['bukti_foto'] ?? '').toString().trim();

    // 1. Cek file lokal jika masih tersimpan di galeri/cache HP
    if (localPath.isNotEmpty && File(localPath).existsSync()) {
      final imgFile = Image.file(File(localPath), fit: BoxFit.cover, width: double.infinity);
      return GestureDetector(
        onTap: () => _bukaPreviewFoto(context, Image.file(File(localPath), fit: BoxFit.contain), judul),
        child: _wrapFotoContainer(imgFile),
      );
    }

    // 2. Cek file server Docker backend
    if (rawServerPath.isNotEmpty && rawServerPath != '-') {
      final String cleanPath = rawServerPath.replaceFirst(RegExp(r'^public/'), '');
      final cleanUrl = AuthService.baseUrl.replaceAll(' ', '').trim();
      final String imageUrl = '$cleanUrl/bukti-foto/$cleanPath';

      final networkImg = Image.network(
        imageUrl,
        fit: BoxFit.cover,
        width: double.infinity,
        headers: const {'ngrok-skip-browser-warning': 'true', 'Connection': 'close'},
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            color: AuthService.inputColor,
            height: 220,
            child: const Center(
              child: CircularProgressIndicator(color: Color(0xFF7C4DFF), strokeWidth: 2.5),
            ),
          );
        },
        errorBuilder: (context, error, stackTrace) {
          return _buildPlaceholderFoto(
            pesanUtama: AuthService.tr('Foto Tersimpan di Cloud Backend', 'Photo Saved in Backend Cloud', 'الصورة محفوظة في السحابة'),
            pesanSub: AuthService.tr('File foto tersimpan di server Docker Anda.', 'Photo file is securely saved on your Docker server.', 'الملف محفوظ في خادم Docker.'),
          );
        },
      );

      return GestureDetector(
        onTap: () => _bukaPreviewFoto(
          context,
          Image.network(
            imageUrl,
            fit: BoxFit.contain,
            headers: const {'ngrok-skip-browser-warning': 'true', 'Connection': 'close'},
          ),
          judul,
        ),
        child: _wrapFotoContainer(networkImg),
      );
    }

    // 3. Fallback jika tugas diselesaikan tanpa melampirkan foto
    return _buildPlaceholderFoto(
      pesanUtama: AuthService.tr('Tugas Selesai Tanpa Lampiran Foto', 'Completed Without Photo', 'تمت المهمة بدون صورة'),
      pesanSub: AuthService.tr('Tugas ini ditandai selesai tanpa menyertakan bukti foto.', 'This task was completed without photo attachment.', 'تم تحديد هذه المهمة كمكتملة بدون إرفاق صورة.'),
    );
  }

  Widget _wrapFotoContainer(Widget imageChild) {
    return Container(
      width: double.infinity,
      height: 220,
      decoration: BoxDecoration(
        color: AuthService.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuthService.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: AuthService.isDarkMode ? 0.25 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          fit: StackFit.expand,
          children: [
            imageChild,
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 55,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.transparent, Colors.black.withValues(alpha: 0.65)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 13),
                    const SizedBox(width: 5),
                    Text(
                      AuthService.tr('Bukti Otentik', 'Verified Proof', 'إثبات معتمد'),
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              bottom: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      AuthService.tr('Ketuk untuk perbesar', 'Tap to zoom', 'اضغط للتكبير'),
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderFoto({required String pesanUtama, required String pesanSub}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: AuthService.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuthService.borderColor),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF7C4DFF).withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.cloud_done_rounded, color: Color(0xFF7C4DFF), size: 28),
          ),
          const SizedBox(height: 10),
          Text(
            pesanUtama,
            textAlign: TextAlign.center,
            style: TextStyle(color: AuthService.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            pesanSub,
            textAlign: TextAlign.center,
            style: TextStyle(color: AuthService.textSecondary, fontSize: 12),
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
        final String judul = tugas['judul'] ?? 'Tanpa Judul';
        final String kategori = tugas['sumber'] ?? 'Umum';
        final String deskripsiAwal = tugas['deskripsi'] == null || tugas['deskripsi'] == '-' || tugas['deskripsi'] == ''
            ? AuthService.tr('Tidak ada instruksi khusus.', 'No special instructions.', 'لا توجد تعليمات خاصة.')
            : tugas['deskripsi'];

        final String rawLaporan = tugas['bukti_laporan']?.toString() ?? '';
        final String laporanKerja = rawLaporan.trim().isNotEmpty
            ? rawLaporan
            : AuthService.tr('Tugas telah diselesaikan dengan baik & tersimpan di sistem.', 'Task completed successfully and saved in the system.', 'تم إكمال المهمة بنجاح وحفظها في النظام.');

        return Scaffold(
          backgroundColor: AuthService.bgColor,
          body: SafeArea(
            child: Column(
              children: [
                // --- TOP APP BAR BERSIH & RAPI ---
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_ios_new_rounded, color: AuthService.textPrimary, size: 18),
                        onPressed: () => Navigator.pop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: AuthService.cardColor,
                          padding: const EdgeInsets.all(10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: AuthService.borderColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          AuthService.tr('Detail Riwayat Tugas', 'Completed Task Details', 'تفاصيل المهمة المكتملة'),
                          style: TextStyle(
                            color: AuthService.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 14),
                            const SizedBox(width: 4),
                            Text(
                              AuthService.tr('Selesai', 'Done', 'تم'),
                              style: const TextStyle(color: Color(0xFF10B981), fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // --- CONTENT UTAMA ---
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // --- 1. HERO BANNER UTAMA (MATKUL-TINTED EDITORIAL STYLE) ---
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isDark
                                  ? [warnaMatkul.withValues(alpha: 0.35), const Color(0xFF0F172A)]
                                  : [warnaMatkul, warnaMatkul.withValues(alpha: 0.82)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: isDark ? warnaMatkul.withValues(alpha: 0.4) : Colors.white.withValues(alpha: 0.25),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: warnaMatkul.withValues(alpha: isDark ? 0.25 : 0.28),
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
                                  right: -18,
                                  top: -18,
                                  child: Icon(
                                    Icons.workspace_premium_rounded,
                                    size: 115,
                                    color: Colors.white.withValues(alpha: 0.12),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(22),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.20),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.menu_book_rounded, color: Colors.white, size: 13),
                                                const SizedBox(width: 5),
                                                Text(
                                                  kategori,
                                                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF10B981).withValues(alpha: 0.28),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFF6EE7B7).withValues(alpha: 0.5)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.verified_rounded, color: Color(0xFF6EE7B7), size: 12),
                                                const SizedBox(width: 4),
                                                Text(
                                                  AuthService.tr('ARSIP TUNTAS', 'ARCHIVED', 'مكتمل'),
                                                  style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 10, fontWeight: FontWeight.w800),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        judul,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 21,
                                          fontWeight: FontWeight.w800,
                                          height: 1.3,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          Icon(Icons.cloud_done_rounded, color: Colors.white.withValues(alpha: 0.9), size: 15),
                                          const SizedBox(width: 6),
                                          Text(
                                            AuthService.tr('Diselesaikan & tersimpan rapi di riwayat', 'Completed & archived safely', 'مكتملة ومحفوظة بأمان'),
                                            style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12, fontWeight: FontWeight.w500),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // --- 2. WAKTU TENGGAT & PENGINGAT (1 KARTU GRID BERSIH) ---
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AuthService.cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AuthService.borderColor),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.04),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              children: [
                                // Kolom 1: Tenggat Waktu
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: const Icon(Icons.event_busy_rounded, color: Color(0xFFEF4444), size: 15),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            AuthService.tr('Deadline', 'Deadline', 'الموعد النهائي'),
                                            style: TextStyle(color: AuthService.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _formatDateTime(tugas['tanggal_deadline']?.toString()),
                                        style: TextStyle(
                                          color: AuthService.textPrimary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                VerticalDivider(
                                  width: 24,
                                  thickness: 1,
                                  color: AuthService.dividerColor,
                                ),

                                // Kolom 2: Pengingat
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: const Icon(Icons.alarm_on_rounded, color: Color(0xFFF59E0B), size: 15),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            AuthService.tr('Pengingat', 'Reminder', 'التذكير'),
                                            style: TextStyle(color: AuthService.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _formatDateTime(tugas['pengingat']?.toString()),
                                        style: TextStyle(
                                          color: AuthService.textPrimary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // --- 3. CATATAN & DESKRIPSI (TERINTEGRASI 1 KARTU RAPI) ---
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AuthService.cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AuthService.borderColor),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.04),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.sticky_note_2_rounded, color: Color(0xFF7C4DFF), size: 16),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    AuthService.tr('Catatan Pengerjaan & Deskripsi', 'Task Notes & Instructions', 'ملاحظات وتعليمات المهمة'),
                                    style: TextStyle(color: AuthService.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Sub 1: Catatan Hasil Pengerjaan
                              Text(
                                AuthService.tr('Laporan Hasil / Catatan:', 'Completion Summary:', 'تقرير الإنجاز:'),
                                style: TextStyle(color: AuthService.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AuthService.inputColor,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AuthService.borderColor),
                                ),
                                child: Text(
                                  laporanKerja,
                                  style: TextStyle(color: AuthService.textPrimary, fontSize: 13.5, height: 1.45),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Sub 2: Instruksi Awal
                              Text(
                                AuthService.tr('Instruksi Awal Tugas:', 'Initial Instructions:', 'التعليمات الأولية:'),
                                style: TextStyle(color: AuthService.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AuthService.inputColor,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AuthService.borderColor),
                                ),
                                child: Text(
                                  deskripsiAwal,
                                  style: TextStyle(color: AuthService.textSecondary, fontSize: 13, height: 1.45),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // --- 4. DOKUMENTASI BUKTI FOTO ---
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.photo_library_rounded, color: Color(0xFF0EA5E9), size: 16),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              AuthService.tr('Dokumentasi Bukti Tugas', 'Proof Documentation', 'توثيق إثبات المهمة'),
                              style: TextStyle(color: AuthService.textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildBuktiFotoWidget(context, judul),
                        const SizedBox(height: 30),
                      ],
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
