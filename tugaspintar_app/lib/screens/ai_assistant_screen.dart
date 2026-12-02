import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/alarm_service.dart';
import 'detail_task_screen.dart';

class AiChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final List<Map<String, dynamic>> matchedTasks;
  final String? intent;
  final Uint8List? attachmentBytes;
  final String? attachmentName;
  final bool attachmentIsImage;

  AiChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.matchedTasks = const [],
    this.intent,
    this.attachmentBytes,
    this.attachmentName,
    this.attachmentIsImage = false,
  });
}

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final TextEditingController _questionController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<AiChatMessage> _messages = [];

  bool _isSending = false;
  bool _isSyncingDb = false;
  List<dynamic> _cloudTasks = [];
  List<dynamic> _cloudCourses = [];

  Uint8List? _pendingAttachmentBytes;
  String? _pendingAttachmentName;
  String? _pendingAttachmentMime;
  bool _pendingAttachmentIsImage = false;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _cloudTasks = List.from(AuthService.ramTugas);
    _cloudCourses = List.from(AuthService.ramMatkul);
    _tampilkanPesanSambutan();
    _sinkronkanDataCloudDatabase();
  }

  @override
  void dispose() {
    _questionController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _tampilkanPesanSambutan() {
    _messages.add(
      AiChatMessage(
        isUser: false,
        timestamp: DateTime.now(),
        text: AuthService.tr(
          'Halo! Saya TugasPintar AI ✨\n\n'
          'Seperti Gemini, kamu bisa bertanya bebas apa saja kepada saya untuk membantu kuliahmu:\n'
          '• 📝 Cek apakah jawaban tugasmu sudah betul\n'
          '• 💡 Jelaskan materi kuliah yang sulit\n'
          '• 💻 Bantu cari solusi & perbaiki error coding\n'
          '• 📄 Susun kerangka makalah, esai, atau presentasi\n\n'
          'Silakan ketik pertanyaan atau tempelkan jawaban tugasmu di bawah!',
          'Hello! I am TugasPintar AI ✨\n\n'
          'Just like Gemini, feel free to ask me anything to help with your studies:\n'
          '• 📝 Check if your assignment answer is correct\n'
          '• 💡 Explain difficult course topics\n'
          '• 💻 Debug and fix coding errors\n'
          '• 📄 Draft outlines for essays or presentations\n\n'
          'Type your question or paste your answer below!',
          'مرحباً! أنا TugasPintar AI ✨\n\n'
          'اسألني أي شيء لمساعدتك في دراستك الجامعية!',
        ),
      ),
    );
  }

  /// Mengambil data tugas & mata kuliah paling aktual milik mahasiswa yang sedang login dari Cloud Database
  Future<void> _sinkronkanDataCloudDatabase() async {
    setState(() => _isSyncingDb = true);
    try {
      await AuthService.initBaseUrl();
      final prefs = await SharedPreferences.getInstance();
      final String? token = prefs.getString('token');
      if (token == null) return;

      final resTugas = await http
          .get(
            Uri.parse('${AuthService.baseUrl}/tugas'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 8));

      if (resTugas.statusCode == 200) {
        final decoded = jsonDecode(resTugas.body);
        AuthService.ramTugas = decoded['data'] ?? [];
      }

      final resMatkul = await http
          .get(
            Uri.parse('${AuthService.baseUrl}/mata-kuliah'),
            headers: AuthService.getHeaders(token),
          )
          .timeout(const Duration(seconds: 8));

      if (resMatkul.statusCode == 200) {
        final decoded = jsonDecode(resMatkul.body);
        AuthService.ramMatkul = decoded['data'] ?? [];
      }

      if (mounted) {
        setState(() {
          _cloudTasks = List.from(AuthService.ramTugas);
          _cloudCourses = List.from(AuthService.ramMatkul);
        });
      }
    } catch (_) {
      // Tetap gunakan cache terakhir dari Cloud Database jika jaringan lambat
    } finally {
      if (mounted) {
        setState(() => _isSyncingDb = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  String _guessMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.csv')) return 'text/csv';
    if (lower.endsWith('.json')) return 'application/json';
    return 'text/plain';
  }

  Future<void> _pilihGambar(ImageSource source) async {
    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1600,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pendingAttachmentBytes = bytes;
        _pendingAttachmentName = picked.name;
        _pendingAttachmentMime = _guessMimeType(picked.name);
        _pendingAttachmentIsImage = true;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.tr('Gagal mengambil gambar.', 'Failed to pick image.', 'فشل اختيار الصورة.'))),
        );
      }
    }
  }

  Future<void> _pilihFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'txt', 'md', 'csv', 'json', 'dart', 'php', 'py', 'js', 'html', 'css', 'sql', 'jpg', 'jpeg', 'png'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      if (file.path == null) return;
      final Uint8List bytes = await File(file.path!).readAsBytes();
      if (!mounted) return;

      // Batasi ukuran 4MB agar ringan dikirim via API
      if (bytes.lengthInBytes > 4 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AuthService.tr('Ukuran file maksimal 4 MB.', 'Maximum file size is 4 MB.', 'الحد الأقصى لحجم الملف ٤ ميجابايت.')),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final String mime = _guessMimeType(file.name);
      setState(() {
        _pendingAttachmentBytes = bytes;
        _pendingAttachmentName = file.name;
        _pendingAttachmentMime = mime;
        _pendingAttachmentIsImage = mime.startsWith('image/');
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.tr('Gagal memilih file.', 'Failed to pick file.', 'فشل اختيار الملف.'))),
        );
      }
    }
  }

  void _bukaPilihanLampiran() {
    FocusScope.of(context).unfocus();
    showModalBottomSheet(
      context: context,
      backgroundColor: AuthService.cardColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AuthService.tr('Kirim Hasil Tugas ke AI', 'Send Assignment to AI', 'إرسال الواجب إلى الذكاء الاصطناعي'),
                  style: TextStyle(color: AuthService.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFF7C4DFF).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.camera_alt_rounded, color: Color(0xFF7C4DFF)),
                  ),
                  title: Text(AuthService.tr('Ambil Foto (Kamera)', 'Take Photo (Camera)', 'التقاط صورة'), style: TextStyle(color: AuthService.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text(AuthService.tr('Foto catatan atau lembar jawaban', 'Snap notes or answer sheet', 'تصوير الملاحظات أو الإجابة'), style: TextStyle(color: AuthService.textSecondary, fontSize: 12)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pilihGambar(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFF0EA5E9).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.photo_library_rounded, color: Color(0xFF0EA5E9)),
                  ),
                  title: Text(AuthService.tr('Pilih Gambar (Galeri)', 'Choose Image (Gallery)', 'اختيار صورة من المعرض'), style: TextStyle(color: AuthService.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text(AuthService.tr('Screenshot kode, soal, atau hasil kerja', 'Screenshot of code, questions, or work', 'لقطة شاشة أو صورة'), style: TextStyle(color: AuthService.textSecondary, fontSize: 12)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pilihGambar(ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.description_rounded, color: Color(0xFF10B981)),
                  ),
                  title: Text(AuthService.tr('Pilih File / Dokumen', 'Choose File / Document', 'اختيار ملف'), style: TextStyle(color: AuthService.textPrimary, fontWeight: FontWeight.w600)),
                  subtitle: Text(AuthService.tr('PDF, TXT, atau file kode (.py, .php, .dart)', 'PDF, TXT, or code files', 'ملفات PDF أو نصوص أو أكواد'), style: TextStyle(color: AuthService.textSecondary, fontSize: 12)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pilihFile();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Alur Kerja Utama:
  /// 1. Mahasiswa mengetik pertanyaan atau melampirkan foto/file di halaman AI Assistant.
  /// 2. Pertanyaan + lampiran dikirim melalui REST API (POST /api/ai-assistant/ask) ke backend.
  /// 3. AI menganalisis & menyusun jawaban yang ditampilkan di aplikasi.
  Future<void> _kirimPertanyaan([String? presetQuestion]) async {
    final String rawText = (presetQuestion ?? _questionController.text).trim();
    final Uint8List? attBytes = presetQuestion == null ? _pendingAttachmentBytes : null;
    final String? attName = presetQuestion == null ? _pendingAttachmentName : null;
    final String? attMime = presetQuestion == null ? _pendingAttachmentMime : null;
    final bool attIsImage = presetQuestion == null ? _pendingAttachmentIsImage : false;

    if ((rawText.isEmpty && attBytes == null) || _isSending) return;
    final String question = rawText.isNotEmpty
        ? rawText
        : AuthService.tr(
            'Tolong periksa dan evaluasi hasil tugas pada lampiran ini apakah sudah betul atau perlu diperbaiki.',
            'Please review and check if the assignment result in this attachment is correct.',
            'يرجى مراجعة هذا المرفق.',
          );

    FocusScope.of(context).unfocus();
    if (presetQuestion == null) {
      _questionController.clear();
      _pendingAttachmentBytes = null;
      _pendingAttachmentName = null;
      _pendingAttachmentMime = null;
      _pendingAttachmentIsImage = false;
    }

    setState(() {
      _messages.add(
        AiChatMessage(
          text: question,
          isUser: true,
          timestamp: DateTime.now(),
          attachmentBytes: attBytes,
          attachmentName: attName,
          attachmentIsImage: attIsImage,
        ),
      );
      _isSending = true;
    });
    _scrollToBottom();

    try {
      await AuthService.initBaseUrl();
      final prefs = await SharedPreferences.getInstance();
      final String? token = prefs.getString('token');

      final historyPayload = _messages
          .skip(_messages.length > 9 ? _messages.length - 9 : 1)
          .where((m) => m.text.isNotEmpty)
          .map((m) => {'isUser': m.isUser, 'text': m.text})
          .toList();

      final Map<String, dynamic> payload = {
        'question': question,
        'history': historyPayload,
        'client_now': DateTime.now().toIso8601String(),
        if (attBytes != null) 'attachment_base64': base64Encode(attBytes),
        'attachment_mime': ?attMime,
        'attachment_name': ?attName,
      };

      http.Response? response;
      try {
        response = await http
            .post(
              Uri.parse('${AuthService.baseUrl}/ai-assistant/ask'),
              headers: AuthService.getHeaders(token, isJson: true),
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 30));
      } catch (_) {
        // Jika baru pindah jaringan, scan ulang IP server lalu kirim lagi ke REST API
        await AuthService.initBaseUrl(forceScan: true);
        response = await http
            .post(
              Uri.parse('${AuthService.baseUrl}/ai-assistant/ask'),
              headers: AuthService.getHeaders(token, isJson: true),
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 30));
      }

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final String answer = (decoded['answer'] ?? '').toString();
        final String? intent = decoded['intent']?.toString();
        final List<dynamic> rawTasks = decoded['matched_tasks'] ?? [];
        final List<Map<String, dynamic>> matchedTasks = rawTasks
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();

        if (!mounted) return;
        setState(() {
          _messages.add(
            AiChatMessage(
              text: answer,
              isUser: false,
              timestamp: DateTime.now(),
              matchedTasks: matchedTasks,
              intent: intent,
            ),
          );
          _isSending = false;
        });
        _scrollToBottom();
        return;
      }

      // Jika endpoint /ai-assistant/ask belum ter-reload di container Docker lama,
      // tarik dulu data aktual terbaru dari REST API GET /api/tugas (Cloud Database) lalu proses jawaban berbasis data aktual tersebut
      await _sinkronkanDataCloudDatabase();
      final fallbackResult = _susunJawabanDariDataAktualCloud(question, _cloudTasks, _cloudCourses);

      if (!mounted) return;
      setState(() {
        _messages.add(
          AiChatMessage(
            text: fallbackResult['answer'] as String,
            isUser: false,
            timestamp: DateTime.now(),
            matchedTasks: fallbackResult['matched_tasks'] as List<Map<String, dynamic>>,
            intent: fallbackResult['intent'] as String?,
          ),
        );
        _isSending = false;
      });
      _scrollToBottom();
    } catch (_) {
      // Pastikan tetap menggunakan data aktual dari Cloud Database yang sudah disinkronkan
      await _sinkronkanDataCloudDatabase();
      final fallbackResult = _susunJawabanDariDataAktualCloud(question, _cloudTasks, _cloudCourses);

      if (!mounted) return;
      setState(() {
        _messages.add(
          AiChatMessage(
            text: fallbackResult['answer'] as String,
            isUser: false,
            timestamp: DateTime.now(),
            matchedTasks: fallbackResult['matched_tasks'] as List<Map<String, dynamic>>,
            intent: fallbackResult['intent'] as String?,
          ),
        );
        _isSending = false;
      });
      _scrollToBottom();
    }
  }

  Future<void> _tanyaLewatSuara() async {
    final String localeCode = AuthService.lang == 'ENG'
        ? 'en-US'
        : (AuthService.lang == 'ARB' ? 'ar-SA' : 'id-ID');
    final String? spoken = await AlarmService.startVoiceInput(
      locale: localeCode,
      prompt: AuthService.tr(
        'Ucapkan pertanyaanmu (contoh: "Tugas saya minggu ini apa saja?")',
        'Speak your question (e.g. "Tugas saya minggu ini apa saja?")',
        'انطق سؤالك حول مهامك الدراسية',
      ),
    );
    if (spoken != null && spoken.trim().isNotEmpty && mounted) {
      await _kirimPertanyaan(spoken.trim());
    }
  }

  // ===========================================================================
  // ENGINE PEMROSES DATA AKTUAL CLOUD DATABASE (ZERO HALLUCINATION)
  // ===========================================================================
  Map<String, dynamic> _susunJawabanDariDataAktualCloud(
    String questionRaw,
    List<dynamic> rawTasks,
    List<dynamic> rawCourses,
  ) {
    final String q = questionRaw.trim().toLowerCase();
    final DateTime now = DateTime.now();
    final DateTime startOfToday = DateTime(now.year, now.month, now.day);
    final DateTime endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final DateTime startOfTomorrow = startOfToday.add(const Duration(days: 1));
    final DateTime endOfTomorrow = endOfToday.add(const Duration(days: 1));
    final DateTime endOfWeek = endOfToday.add(const Duration(days: 7));

    final List<Map<String, dynamic>> daftarTugas = [];
    for (final item in rawTasks) {
      if (item is! Map) continue;
      final mapItem = Map<String, dynamic>.from(item);
      final DateTime? dt = _parseDeadline(mapItem['tanggal_deadline']?.toString(), mapItem['waktu_deadline']?.toString());
      final String status = (mapItem['status'] ?? 'Belum Selesai').toString().trim();
      final bool isSelesai = status.toLowerCase() == 'selesai';
      String matkul = (mapItem['sumber'] ?? 'Umum').toString().trim();
      if (matkul.isEmpty || matkul.toLowerCase() == 'manual') {
        matkul = 'Umum';
      }
      mapItem['sumber'] = matkul;
      mapItem['_deadline_dt'] = dt;
      mapItem['_is_selesai'] = isSelesai;
      daftarTugas.add(mapItem);
    }

    daftarTugas.sort((a, b) {
      final DateTime? dtA = a['_deadline_dt'] as DateTime?;
      final DateTime? dtB = b['_deadline_dt'] as DateTime?;
      if (dtA == null && dtB == null) return 0;
      if (dtA == null) return 1;
      if (dtB == null) return -1;
      return dtA.compareTo(dtB);
    });

    final List<Map<String, dynamic>> tugasBelumSelesai =
        daftarTugas.where((t) => !(t['_is_selesai'] as bool)).toList();
    final List<Map<String, dynamic>> tugasSelesai =
        daftarTugas.where((t) => t['_is_selesai'] as bool).toList();

    List<Map<String, dynamic>> cleanTasks(List<Map<String, dynamic>> list) {
      return list.map((t) {
        final copy = Map<String, dynamic>.from(t);
        copy.remove('_deadline_dt');
        copy.remove('_is_selesai');
        return copy;
      }).toList();
    }

    if (daftarTugas.isEmpty) {
      return {
        'intent': 'kosong',
        'answer': 'Berdasarkan data aktual di Cloud Database saat ini, kamu belum memiliki data tugas sama sekali (0 tugas).',
        'matched_tasks': <Map<String, dynamic>>[],
      };
    }

    // Deteksi intent pertanyaan
    String intentType = 'semua_tugas';
    String courseQuery = '';

    final RegExp matkulExp = RegExp(r'(?:mata\s*kuliah|matkul|pelajaran|kuliah)\s+([a-zA-Z0-9\s\-\_\.]+)', caseSensitive: false);
    final matkulMatch = matkulExp.firstMatch(q);
    if (matkulMatch != null) {
      String candidate = (matkulMatch.group(1) ?? '').trim();
      candidate = candidate.replaceAll(
        RegExp(r'\b(apa\s+saja|apa|yang\s+ada|saya|aku|ku|minggu\s+ini|besok|hari\s+ini|belum\s+selesai|dong|ya|tolong)\b', caseSensitive: false),
        '',
      );
      candidate = candidate.replaceAll(RegExp(r'[?.!,"' "'" r']'), '').trim();
      if (candidate.isNotEmpty) {
        intentType = 'matkul';
        courseQuery = candidate;
      }
    }

    if (intentType != 'matkul') {
      final Set<String> knownCourses = {};
      for (final mk in rawCourses) {
        if (mk is Map) {
          final String rawName = (mk['nama_matkul'] ?? '').toString();
          final String cleanName = rawName.split('|').first.trim();
          if (cleanName.isNotEmpty) knownCourses.add(cleanName);
        }
      }
      for (final t in daftarTugas) {
        final String s = (t['sumber'] ?? '').toString().trim();
        if (s.isNotEmpty && s != 'Umum') knownCourses.add(s);
      }
      for (final cName in knownCourses) {
        if (cName.length >= 3 && q.contains(cName.toLowerCase())) {
          intentType = 'matkul';
          courseQuery = cName;
          break;
        }
      }
    }

    if (intentType != 'matkul') {
      if (RegExp(r'\b(besok|esok)\b').hasMatch(q)) {
        intentType = 'besok';
      } else if (RegExp(r'\b(hari\s+ini|malam\s+ini|siang\s+ini|sore\s+ini|sekarang)\b').hasMatch(q)) {
        intentType = 'hari_ini';
      } else if (RegExp(r'\b(minggu\s+ini|pekan\s+ini|seminggu|7\s+hari)\b').hasMatch(q)) {
        intentType = 'minggu_ini';
      } else if (RegExp(r'\b(paling\s+dekat|terdekat|paling\s+mendesak|mendesak|duluan|prioritas|segera|paling\s+cepat)\b').hasMatch(q)) {
        intentType = 'deadline_terdekat';
      } else if (RegExp(r'\b(berapa|jumlah|total)\b').hasMatch(q) &&
          RegExp(r'\b(belum\s+selesai|pending|aktif|tersisa|kurang|tugas)\b').hasMatch(q)) {
        if (RegExp(r'\b(sudah\s+selesai|beres|tuntas)\b').hasMatch(q) && !RegExp(r'\b(belum)\b').hasMatch(q)) {
          intentType = 'tugas_selesai';
        } else {
          intentType = 'jumlah_belum_selesai';
        }
      } else if (RegExp(r'\b(belum\s+selesai|pending|belum\s+dikerjakan|belum\s+dikumpul)\b').hasMatch(q)) {
        intentType = 'jumlah_belum_selesai';
      } else if (RegExp(r'\b(sudah\s+selesai|selesai|riwayat|tuntas)\b').hasMatch(q)) {
        intentType = 'tugas_selesai';
      } else if (RegExp(r'\b(terlambat|telat|lewat\s+deadline|overdue|hangus)\b').hasMatch(q)) {
        intentType = 'terlambat';
      }
    }

    switch (intentType) {
      case 'minggu_ini': {
        final tugasMingguIni = tugasBelumSelesai.where((t) {
          final dt = t['_deadline_dt'] as DateTime?;
          if (dt == null) return false;
          return !dt.isBefore(startOfToday) && !dt.isAfter(endOfWeek);
        }).toList();

        if (tugasMingguIni.isEmpty) {
          final String extra = tugasBelumSelesai.isNotEmpty
              ? ' Namun, kamu memiliki ${_angkaKeKata(tugasBelumSelesai.length)} tugas aktif lainnya di luar rentang minggu ini.'
              : ' Semua tugasmu sudah selesai!';
          return {
            'intent': 'minggu_ini',
            'answer': 'Kamu tidak memiliki tugas yang harus dikumpulkan minggu ini berdasarkan data tugasmu.$extra',
            'matched_tasks': cleanTasks(tugasBelumSelesai),
          };
        }

        final String kataJumlah = _angkaKeKata(tugasMingguIni.length);
        final List<String> rincian = [];
        for (int i = 0; i < tugasMingguIni.length; i++) {
          final t = tugasMingguIni[i];
          final frasaTugas = _formatFrasaTugasMatkul(t);
          final frasaWaktu = _formatWaktuDeadlineNatural(t['_deadline_dt'] as DateTime?, now, isFirst: i == 0);
          final kalimat = '${i == 0 ? _capitalize(frasaTugas) : frasaTugas} $frasaWaktu';
          rincian.add(kalimat);
        }

        return {
          'intent': 'minggu_ini',
          'answer': 'Kamu memiliki $kataJumlah tugas minggu ini. ${_gabungKalimatList(rincian)}.',
          'matched_tasks': cleanTasks(tugasMingguIni),
        };
      }

      case 'besok': {
        final tugasBesok = tugasBelumSelesai.where((t) {
          final dt = t['_deadline_dt'] as DateTime?;
          if (dt == null) return false;
          return !dt.isBefore(startOfTomorrow) && !dt.isAfter(endOfTomorrow);
        }).toList();

        if (tugasBesok.isEmpty) {
          String terdekatInfo = '';
          if (tugasBelumSelesai.isNotEmpty) {
            final terdekat = tugasBelumSelesai.first;
            final dt = terdekat['_deadline_dt'] as DateTime?;
            terdekatInfo =
                ' Tugas terdekatmu berikutnya adalah "${terdekat['judul']}" (mata kuliah ${terdekat['sumber']}) dengan deadline ${_formatTanggalJamLengkap(dt)}.';
          }
          return {
            'intent': 'besok',
            'answer':
                'Kamu tidak memiliki tugas yang deadline-nya besok (${_namaHariIndo(startOfTomorrow)}, ${startOfTomorrow.day}/${startOfTomorrow.month}/${startOfTomorrow.year}).$terdekatInfo',
            'matched_tasks': cleanTasks(tugasBelumSelesai.take(3).toList()),
          };
        }

        final String kataJumlah = _angkaKeKata(tugasBesok.length);
        final List<String> rincian = tugasBesok.map((t) {
          final dt = t['_deadline_dt'] as DateTime?;
          final jam = dt != null ? _formatJamTitik(dt) : '-';
          return 'tugas ${t['sumber']} ("${t['judul']}") pukul $jam';
        }).toList();

        return {
          'intent': 'besok',
          'answer': 'Kamu memiliki $kataJumlah tugas yang harus dikerjakan/dikumpulkan besok: ${_gabungKalimatList(rincian)}.',
          'matched_tasks': cleanTasks(tugasBesok),
        };
      }

      case 'hari_ini': {
        final tugasHariIni = tugasBelumSelesai.where((t) {
          final dt = t['_deadline_dt'] as DateTime?;
          if (dt == null) return false;
          return !dt.isBefore(startOfToday) && !dt.isAfter(endOfToday);
        }).toList();

        if (tugasHariIni.isEmpty) {
          return {
            'intent': 'hari_ini',
            'answer':
                'Tidak ada tugas yang harus dikumpulkan hari ini (${_namaHariIndo(now)}, ${now.day}/${now.month}/${now.year}). Saat ini kamu memiliki total ${tugasBelumSelesai.length} tugas aktif yang belum selesai.',
            'matched_tasks': cleanTasks(tugasBelumSelesai.take(3).toList()),
          };
        }

        final String kataJumlah = _angkaKeKata(tugasHariIni.length);
        final List<String> rincian = tugasHariIni.map((t) {
          final dt = t['_deadline_dt'] as DateTime?;
          final jam = dt != null ? _formatJamTitik(dt) : '-';
          return 'tugas ${t['sumber']} ("${t['judul']}") pukul $jam';
        }).toList();

        return {
          'intent': 'hari_ini',
          'answer': 'Kamu memiliki $kataJumlah tugas yang harus dikumpulkan hari ini: ${_gabungKalimatList(rincian)}.',
          'matched_tasks': cleanTasks(tugasHariIni),
        };
      }

      case 'deadline_terdekat': {
        if (tugasBelumSelesai.isEmpty) {
          return {
            'intent': 'deadline_terdekat',
            'answer': 'Semua tugasmu sudah selesai! Saat ini tidak ada tugas aktif yang menunggu deadline.',
            'matched_tasks': <Map<String, dynamic>>[],
          };
        }

        final upcoming = tugasBelumSelesai.where((t) {
          final dt = t['_deadline_dt'] as DateTime?;
          return dt != null && !dt.isBefore(now);
        }).toList();

        final terdekat = upcoming.isNotEmpty ? upcoming.first : tugasBelumSelesai.first;
        final dt = terdekat['_deadline_dt'] as DateTime?;
        final waktuStr = dt != null ? _formatTanggalJamLengkap(dt) : (terdekat['tanggal_deadline'] ?? '-').toString();
        final relatifStr = dt != null ? _formatSelisihRelatif(dt, now) : '';

        String jawaban =
            'Tugas yang deadline-nya paling dekat adalah "${terdekat['judul']}" pada mata kuliah ${terdekat['sumber']}, yang harus dikumpulkan $relatifStr ($waktuStr).';

        if (upcoming.length > 1) {
          final kedua = upcoming[1];
          final dt2 = kedua['_deadline_dt'] as DateTime?;
          final waktuStr2 = dt2 != null ? _formatTanggalJamLengkap(dt2) : (kedua['tanggal_deadline'] ?? '-').toString();
          jawaban += ' Setelah itu, ada tugas "${kedua['judul']}" (${kedua['sumber']}) dengan deadline $waktuStr2.';
        }

        return {
          'intent': 'deadline_terdekat',
          'answer': jawaban,
          'matched_tasks': cleanTasks((upcoming.isNotEmpty ? upcoming : tugasBelumSelesai).take(3).toList()),
        };
      }

      case 'jumlah_belum_selesai': {
        final int jmlBelum = tugasBelumSelesai.length;
        final int jmlSelesai = tugasSelesai.length;

        if (jmlBelum == 0) {
          return {
            'intent': 'jumlah_belum_selesai',
            'answer': 'Kamu memiliki 0 tugas yang belum selesai. Seluruh $jmlSelesai tugasmu tercatat sudah selesai di database!',
            'matched_tasks': <Map<String, dynamic>>[],
          };
        }

        final String kataBelum = _angkaKeKata(jmlBelum);
        final List<String> rincian = [];
        for (int i = 0; i < tugasBelumSelesai.length; i++) {
          final t = tugasBelumSelesai[i];
          final frasaTugas = _formatFrasaTugasMatkul(t);
          final frasaWaktu = _formatWaktuDeadlineNatural(t['_deadline_dt'] as DateTime?, now, isFirst: i == 0);
          rincian.add('${i == 0 ? _capitalize(frasaTugas) : frasaTugas} $frasaWaktu');
        }

        return {
          'intent': 'jumlah_belum_selesai',
          'answer':
              'Kamu memiliki $kataBelum ($jmlBelum) tugas yang belum selesai dan $jmlSelesai tugas yang sudah selesai. Rinciannya: ${_gabungKalimatList(rincian)}.',
          'matched_tasks': cleanTasks(tugasBelumSelesai),
        };
      }

      case 'matkul': {
        final String cq = courseQuery.toLowerCase();
        final tugasMatkul = daftarTugas.where((t) {
          return (t['sumber'] ?? '').toString().toLowerCase().contains(cq) ||
              (t['judul'] ?? '').toString().toLowerCase().contains(cq);
        }).toList();

        if (tugasMatkul.isEmpty) {
          return {
            'intent': 'matkul',
            'answer': 'Berdasarkan data di Cloud Database, kamu tidak memiliki tugas untuk mata kuliah "$courseQuery" saat ini.',
            'matched_tasks': <Map<String, dynamic>>[],
          };
        }

        final aktifMatkul = tugasMatkul.where((t) => !(t['_is_selesai'] as bool)).toList();
        final selesaiMatkul = tugasMatkul.where((t) => t['_is_selesai'] as bool).toList();
        final String namaMatkulAsli = (tugasMatkul.first['sumber'] ?? courseQuery).toString();

        if (aktifMatkul.isEmpty) {
          return {
            'intent': 'matkul',
            'answer': 'Untuk mata kuliah $namaMatkulAsli, terdapat ${selesaiMatkul.length} tugas dan semuanya sudah selesai dikerjakan!',
            'matched_tasks': cleanTasks(tugasMatkul),
          };
        }

        final String kataAktif = _angkaKeKata(aktifMatkul.length);
        final List<String> rincian = [];
        for (int i = 0; i < aktifMatkul.length; i++) {
          final t = aktifMatkul[i];
          final frasaWaktu = _formatWaktuDeadlineNatural(t['_deadline_dt'] as DateTime?, now, isFirst: i == 0);
          rincian.add('tugas "${t['judul']}" $frasaWaktu');
        }

        String jawaban =
            'Untuk mata kuliah $namaMatkulAsli, kamu memiliki $kataAktif tugas yang belum selesai: ${_gabungKalimatList(rincian)}.';
        if (selesaiMatkul.isNotEmpty) {
          jawaban += ' (Serta ${selesaiMatkul.length} tugas lainnya pada mata kuliah ini sudah selesai).';
        }

        return {
          'intent': 'matkul',
          'answer': jawaban,
          'matched_tasks': cleanTasks(tugasMatkul),
        };
      }

      case 'tugas_selesai': {
        if (tugasSelesai.isEmpty) {
          return {
            'intent': 'tugas_selesai',
            'answer':
                'Saat ini kamu belum memiliki tugas yang berstatus selesai (0 selesai), dan ada ${tugasBelumSelesai.length} tugas yang masih belum selesai.',
            'matched_tasks': cleanTasks(tugasBelumSelesai),
          };
        }
        final judulList = tugasSelesai.take(5).map((t) => '"${t['judul']}" (${t['sumber']})').toList();
        return {
          'intent': 'tugas_selesai',
          'answer':
              'Kamu telah menyelesaikan ${_angkaKeKata(tugasSelesai.length)} (${tugasSelesai.length}) tugas sejauh ini, yaitu: ${_gabungKalimatList(judulList)}.',
          'matched_tasks': cleanTasks(tugasSelesai),
        };
      }

      case 'terlambat': {
        final terlambat = tugasBelumSelesai.where((t) {
          final dt = t['_deadline_dt'] as DateTime?;
          return dt != null && dt.isBefore(now);
        }).toList();

        if (terlambat.isEmpty) {
          return {
            'intent': 'terlambat',
            'answer':
                'Hebat! Kamu tidak memiliki tugas yang melewati batas waktu (terlambat). Semua tugas aktifmu masih dalam batas waktu pengerjaan.',
            'matched_tasks': <Map<String, dynamic>>[],
          };
        }

        final rincian = terlambat.map((t) {
          final waktu = _formatTanggalJamLengkap(t['_deadline_dt'] as DateTime?);
          return '"${t['judul']}" (${t['sumber']}, deadline $waktu)';
        }).toList();

        return {
          'intent': 'terlambat',
          'answer':
              'Perhatian, kamu memiliki ${_angkaKeKata(terlambat.length)} tugas yang sudah melewati waktu deadline dan belum selesai: ${_gabungKalimatList(rincian)}.',
          'matched_tasks': cleanTasks(terlambat),
        };
      }

      default: {
        if (tugasBelumSelesai.isEmpty) {
          return {
            'intent': 'semua_tugas',
            'answer': 'Saat ini semua tugasmu (${tugasSelesai.length} tugas) sudah selesai dikerjakan! Tidak ada tanggungan tugas aktif.',
            'matched_tasks': cleanTasks(tugasSelesai),
          };
        }

        final String kataBelum = _angkaKeKata(tugasBelumSelesai.length);
        final List<String> rincian = [];
        for (int i = 0; i < tugasBelumSelesai.length; i++) {
          final t = tugasBelumSelesai[i];
          final frasaTugas = _formatFrasaTugasMatkul(t);
          final frasaWaktu = _formatWaktuDeadlineNatural(t['_deadline_dt'] as DateTime?, now, isFirst: i == 0);
          rincian.add('${i == 0 ? _capitalize(frasaTugas) : frasaTugas} $frasaWaktu');
        }

        return {
          'intent': 'semua_tugas',
          'answer': 'Kamu memiliki $kataBelum tugas aktif yang perlu dikerjakan. ${_gabungKalimatList(rincian)}.',
          'matched_tasks': cleanTasks(tugasBelumSelesai),
        };
      }
    }
  }

  DateTime? _parseDeadline(String? tanggal, String? waktu) {
    final String raw = (tanggal ?? '').trim();
    if (raw.isEmpty || raw == '-') return null;
    try {
      String full = raw;
      if (waktu != null && waktu.trim().isNotEmpty && !raw.contains(':')) {
        full = '$raw ${waktu.trim()}';
      }
      return DateTime.parse(full);
    } catch (_) {
      return null;
    }
  }

  String _formatFrasaTugasMatkul(Map<String, dynamic> t) {
    final String matkul = (t['sumber'] ?? 'Umum').toString().trim();
    final String judul = (t['judul'] ?? '').toString().trim();
    if (matkul.toLowerCase() == judul.toLowerCase() || matkul == 'Umum') {
      return 'tugas $judul';
    }
    return 'tugas $matkul ("$judul")';
  }

  String _formatWaktuDeadlineNatural(DateTime? dt, DateTime now, {bool isFirst = false}) {
    if (dt == null) return 'belum memiliki tanggal deadline spesifik';
    final String prefix = isFirst ? 'harus dikumpulkan' : 'dikumpulkan';
    final String jam = _formatJamTitik(dt);
    final DateTime startToday = DateTime(now.year, now.month, now.day);
    final DateTime startTarget = DateTime(dt.year, dt.month, dt.day);
    final int diffDays = startTarget.difference(startToday).inDays;

    if (diffDays < 0) {
      return 'sudah melewati deadline ${diffDays.abs()} hari lalu (${_namaHariIndo(dt)}, ${dt.day}/${dt.month}/${dt.year} pukul $jam)';
    }
    if (diffDays == 0) {
      return '$prefix hari ini pukul $jam';
    }
    if (diffDays == 1) {
      return '$prefix besok pukul $jam';
    }
    if (diffDays >= 2 && diffDays <= 3) {
      return '$prefix dalam ${_angkaKeKata(diffDays)} hari (hari ${_namaHariIndo(dt)} pukul $jam)';
    }
    if (diffDays >= 4 && diffDays <= 7) {
      return '$prefix hari ${_namaHariIndo(dt)} pukul $jam';
    }
    return '$prefix pada hari ${_namaHariIndo(dt)}, ${dt.day} ${_namaBulanIndo(dt.month)} ${dt.year} pukul $jam';
  }

  String _formatSelisihRelatif(DateTime dt, DateTime now) {
    final DateTime startToday = DateTime(now.year, now.month, now.day);
    final DateTime startTarget = DateTime(dt.year, dt.month, dt.day);
    final int diffDays = startTarget.difference(startToday).inDays;
    final String jam = _formatJamTitik(dt);

    if (diffDays < 0) return 'sudah lewat ${diffDays.abs()} hari yang lalu';
    if (diffDays == 0) return 'hari ini pukul $jam';
    if (diffDays == 1) return 'besok pukul $jam';
    return 'dalam ${_angkaKeKata(diffDays)} hari lagi pada hari ${_namaHariIndo(dt)} pukul $jam';
  }

  String _formatTanggalJamLengkap(DateTime? dt) {
    if (dt == null) return '-';
    return 'hari ${_namaHariIndo(dt)}, ${dt.day} ${_namaBulanIndo(dt.month)} ${dt.year} pukul ${_formatJamTitik(dt)}';
  }

  String _formatJamTitik(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}.${dt.minute.toString().padLeft(2, '0')}';
  }

  String _namaHariIndo(DateTime dt) {
    const hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
    return hari[(dt.weekday - 1).clamp(0, 6)];
  }

  String _namaBulanIndo(int month) {
    const bulan = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    return bulan[(month - 1).clamp(0, 11)];
  }

  String _angkaKeKata(int n) {
    const map = {
      0: 'nol',
      1: 'satu',
      2: 'dua',
      3: 'tiga',
      4: 'empat',
      5: 'lima',
      6: 'enam',
      7: 'tujuh',
      8: 'delapan',
      9: 'sembilan',
      10: 'sepuluh',
      11: 'sebelas',
      12: 'dua belas',
    };
    return map[n] ?? n.toString();
  }

  String _gabungKalimatList(List<String> items) {
    if (items.isEmpty) return '';
    if (items.length == 1) return items.first;
    if (items.length == 2) return '${items[0]} dan ${items[1]}';
    final copy = List<String>.from(items);
    final last = copy.removeLast();
    return '${copy.join(', ')}, dan $last';
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  List<String> _daftarContohPertanyaan() {
    return [
      AuthService.tr(
        'Tolong cek apakah jawaban tugas saya ini sudah betul:',
        'Please check if my assignment answer is correct:',
        'تحقق من إجابتي:',
      ),
      AuthService.tr(
        'Jelaskan konsep materi kuliah ini dengan bahasa sederhana',
        'Explain this course topic in simple terms',
        'اشرح هذا الموضوع ببساطة',
      ),
      AuthService.tr(
        'Buatkan kerangka makalah yang rapi untuk topik...',
        'Create a neat paper outline for the topic...',
        'أنشئ مخطط بحث لموضوع...',
      ),
      AuthService.tr(
        'Bantu cek kenapa kode program ini bisa error',
        'Help check why this code has an error',
        'ساعدني في إصلاح هذا الكود',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.appListenables,
      builder: (context, _) {
        final bool isDark = AuthService.isDarkMode;

        return Scaffold(
          backgroundColor: AuthService.bgColor,
          appBar: AppBar(
            backgroundColor: AuthService.cardColor,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_ios_new_rounded, color: AuthService.textPrimary, size: 19),
              onPressed: () => Navigator.pop(context),
            ),
            titleSpacing: 0,
            title: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6D28D9), Color(0xFF8B5CF6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7C4DFF).withValues(alpha: 0.30),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AuthService.tr('TugasPintar AI', 'TugasPintar AI', 'مساعد TugasPintar'),
                        style: TextStyle(color: AuthService.textPrimary, fontSize: 16.5, fontWeight: FontWeight.w900),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              _isSyncingDb
                                  ? AuthService.tr('Menyiapkan asisten...', 'Preparing assistant...', 'جاري التحضير...')
                                  : AuthService.tr(
                                      'Asisten Belajar & Cek Tugas • Siap Membantu',
                                      'Study & Task Assistant • Ready',
                                      'مساعد الدراسة الذكي • جاهز',
                                    ),
                              style: TextStyle(color: AuthService.textSecondary, fontSize: 11, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: AuthService.tr('Mulai Chat Baru', 'New Chat', 'محادثة جديدة'),
                onPressed: () {
                  setState(() {
                    _messages.clear();
                    _tampilkanPesanSambutan();
                  });
                },
                icon: Icon(Icons.refresh_rounded, color: AuthService.textSecondary),
              ),
            ],
          ),
          body: Column(
            children: [
              Divider(height: 1, thickness: 1, color: AuthService.dividerColor),

              // AREA PERCAKAPAN CHAT
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  itemCount: _messages.length + (_isSending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length) {
                      return _buildTypingIndicator(isDark);
                    }
                    final msg = _messages[index];
                    return _buildChatBubble(msg, isDark);
                  },
                ),
              ),

              // PILIHAN PERTANYAAN CEPAT (SARAN PROMPT)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                decoration: BoxDecoration(
                  color: AuthService.cardColor,
                  border: Border(top: BorderSide(color: AuthService.borderColor)),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: _daftarContohPertanyaan().map((qText) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () {
                            if (qText.endsWith(':') || qText.endsWith('...')) {
                              _questionController.text = '$qText ';
                              _questionController.selection = TextSelection.fromPosition(
                                TextPosition(offset: _questionController.text.length),
                              );
                            } else {
                              _kirimPertanyaan(qText);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF7C4DFF).withValues(alpha: isDark ? 0.18 : 0.08),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.28)),
                            ),
                            child: Text(
                              qText,
                              style: TextStyle(
                                color: isDark ? const Color(0xFFDDD6FE) : const Color(0xFF6D28D9),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              // PREVIEW LAMPIRAN (FOTO / GAMBAR / FILE) SEBELUM DIKIRIM
              if (_pendingAttachmentBytes != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  color: AuthService.cardColor,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF7C4DFF).withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        if (_pendingAttachmentIsImage)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _pendingAttachmentBytes!,
                              width: 42,
                              height: 42,
                              fit: BoxFit.cover,
                            ),
                          )
                        else
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.description_rounded, color: Color(0xFF10B981)),
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _pendingAttachmentName ?? 'Lampiran',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AuthService.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: AuthService.textSecondary, size: 18),
                          onPressed: () {
                            setState(() {
                              _pendingAttachmentBytes = null;
                              _pendingAttachmentName = null;
                              _pendingAttachmentMime = null;
                              _pendingAttachmentIsImage = false;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),

              // INPUT PERTANYAAN GAYA GEMINI + TOMBOL LAMPIRAN, SUARA & KIRIM
              Container(
                padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.of(context).padding.bottom + 12),
                decoration: BoxDecoration(
                  color: AuthService.cardColor,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: _bukaPilihanLampiran,
                      child: Container(
                        width: 42,
                        height: 42,
                        margin: const EdgeInsets.only(bottom: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.add_photo_alternate_rounded, color: Color(0xFF10B981), size: 21),
                      ),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: _tanyaLewatSuara,
                      child: Container(
                        width: 42,
                        height: 42,
                        margin: const EdgeInsets.only(bottom: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7C4DFF).withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.mic_rounded, color: Color(0xFF7C4DFF), size: 21),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AuthService.inputColor,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AuthService.borderColor),
                        ),
                        child: TextField(
                          controller: _questionController,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.newline,
                          style: TextStyle(color: AuthService.textPrimary, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: AuthService.tr(
                              'Tanya bebas atau tempel jawabanmu...',
                              'Ask anything or paste your answer...',
                              'اسأل أي شيء أو الصق إجابتك...',
                            ),
                            hintStyle: TextStyle(color: AuthService.textHint, fontSize: 13.5),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => _kirimPertanyaan(),
                      child: Container(
                        width: 46,
                        height: 46,
                        margin: const EdgeInsets.only(bottom: 1),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6D28D9), Color(0xFF7C4DFF)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF7C4DFF).withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 22),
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

  Widget _buildTypingIndicator(bool isDark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AuthService.cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AuthService.borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF7C4DFF)),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                AuthService.tr(
                  'TugasPintar AI sedang menganalisis...',
                  'TugasPintar AI is thinking...',
                  'يقوم المساعد الذكي بالتحليل...',
                ),
                style: TextStyle(color: AuthService.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatBubble(AiChatMessage msg, bool isDark) {
    final bool isUser = msg.isUser;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isUser) ...[
                Container(
                  width: 32,
                  height: 32,
                  margin: const EdgeInsets.only(right: 8, top: 2),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF6D28D9), Color(0xFF8B5CF6)]),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 17),
                ),
              ],
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    gradient: isUser
                        ? const LinearGradient(
                            colors: [Color(0xFF7C4DFF), Color(0xFF6366F1)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isUser ? null : AuthService.cardColor,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isUser ? 18 : 4),
                      bottomRight: Radius.circular(isUser ? 4 : 18),
                    ),
                    border: isUser ? null : Border.all(color: AuthService.borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (msg.attachmentBytes != null) ...[
                        if (msg.attachmentIsImage)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              msg.attachmentBytes!,
                              width: 210,
                              height: 160,
                              fit: BoxFit.cover,
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: isUser ? 0.18 : 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.insert_drive_file_rounded, color: isUser ? Colors.white : const Color(0xFF10B981), size: 18),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    msg.attachmentName ?? 'Dokumen',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: isUser ? Colors.white : AuthService.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        msg.text,
                        style: TextStyle(
                          color: isUser ? Colors.white : AuthService.textPrimary,
                          fontSize: 14,
                          height: 1.48,
                          fontWeight: isUser ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                      if (!isUser && msg.matchedTasks.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Divider(color: AuthService.dividerColor, height: 1),
                        const SizedBox(height: 10),
                        Text(
                          AuthService.tr(
                            '📋 Data Aktual dari Cloud Database (Ketuk untuk buka detail):',
                            '📋 Actual Cloud Database Records (Tap to open details):',
                            '📋 البيانات الفعلية من قاعدة البيانات (اضغط للتفاصيل):',
                          ),
                          style: TextStyle(
                            color: AuthService.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...msg.matchedTasks.map((t) => _buildMiniTaskCard(t, isDark)),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _getWarnaMatkul(String namaMatkul) {
    for (final matkul in _cloudCourses) {
      if (matkul is Map) {
        final String mentah = (matkul['nama_matkul'] ?? '').toString();
        if (mentah.contains('|')) {
          final parts = mentah.split('|');
          if (parts[0] == namaMatkul) {
            try {
              return Color(int.parse(parts[1], radix: 16));
            } catch (_) {}
          }
        }
      }
    }
    return const Color(0xFF7C4DFF);
  }

  Widget _buildMiniTaskCard(Map<String, dynamic> tugas, bool isDark) {
    final String judul = (tugas['judul'] ?? '-').toString();
    final String matkul = (tugas['sumber'] ?? 'Umum').toString();
    final String deadlineRaw = (tugas['tanggal_deadline'] ?? '-').toString();
    final bool isSelesai = (tugas['status'] ?? '').toString().toLowerCase() == 'selesai';
    final DateTime? dt = _parseDeadline(deadlineRaw, tugas['waktu_deadline']?.toString());
    final String deadlineFormatted = dt != null ? _formatTanggalJamLengkap(dt) : deadlineRaw;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => DetailTaskScreen(
              tugas: tugas,
              warnaMatkul: _getWarnaMatkul(matkul),
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AuthService.inputColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelesai
                ? const Color(0xFF10B981).withValues(alpha: 0.45)
                : const Color(0xFF7C4DFF).withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: (isSelesai ? const Color(0xFF10B981) : const Color(0xFF7C4DFF)).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isSelesai ? Icons.check_circle_rounded : Icons.assignment_rounded,
                color: isSelesai ? const Color(0xFF10B981) : const Color(0xFF7C4DFF),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0EA5E9).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          matkul,
                          style: const TextStyle(
                            color: Color(0xFF0EA5E9),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: (isSelesai ? const Color(0xFF10B981) : const Color(0xFFF59E0B)).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isSelesai ? 'Selesai' : 'Belum Selesai',
                          style: TextStyle(
                            color: isSelesai ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    judul,
                    style: TextStyle(
                      color: AuthService.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '⏰ Deadline: $deadlineFormatted',
                    style: TextStyle(
                      color: AuthService.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AuthService.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

