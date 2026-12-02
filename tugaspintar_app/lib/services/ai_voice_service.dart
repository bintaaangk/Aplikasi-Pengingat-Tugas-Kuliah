import 'package:flutter/material.dart';
import 'auth_service.dart';

class AiClarificationOption {
  final String label;
  final DateTime? date;
  final TimeOfDay? time;
  final String? courseName;
  final bool isCustomPicker;

  const AiClarificationOption({
    required this.label,
    this.date,
    this.time,
    this.courseName,
    this.isCustomPicker = false,
  });
}

class AiClarificationItem {
  final String id;
  final String field; // 'deadline_date', 'deadline_time', 'reminder_date', 'reminder_time', 'matkul'
  final String spokenPhrase;
  final String question;
  final List<AiClarificationOption> options;
  bool isResolved;
  int selectedOptionIndex;

  AiClarificationItem({
    required this.id,
    required this.field,
    required this.spokenPhrase,
    required this.question,
    required this.options,
    this.isResolved = false,
    this.selectedOptionIndex = 0,
  });
}

class AiParsedTaskResult {
  String rawTranscript;
  String judul;
  String matkul;
  String deskripsi;
  DateTime deadlineDate;
  TimeOfDay deadlineTime;
  DateTime reminderDate;
  TimeOfDay reminderTime;
  bool hasSpokenJudul;
  bool hasSpokenMatkul;
  bool hasSpokenDeskripsi;
  bool hasSpokenDeadline;
  bool hasSpokenReminder;
  List<AiClarificationItem> clarifications;

  AiParsedTaskResult({
    required this.rawTranscript,
    required this.judul,
    required this.matkul,
    required this.deskripsi,
    required this.deadlineDate,
    required this.deadlineTime,
    required this.reminderDate,
    required this.reminderTime,
    this.hasSpokenJudul = false,
    this.hasSpokenMatkul = false,
    this.hasSpokenDeskripsi = false,
    this.hasSpokenDeadline = false,
    this.hasSpokenReminder = false,
    required this.clarifications,
  });

  bool get hasUnresolvedClarifications =>
      clarifications.any((item) => !item.isResolved);

  /// Menentukan tahap/kolom berikutnya yang belum diucapkan (untuk fitur Pause & Lanjut Bicara bertahap)
  String get nextSuggestedStepKey {
    if (!hasSpokenJudul || judul.trim().isEmpty) return 'judul';
    if (!hasSpokenMatkul) return 'matkul';
    if (!hasSpokenDeskripsi || deskripsi.trim().isEmpty) return 'deskripsi';
    if (!hasSpokenDeadline) return 'deadline';
    if (!hasSpokenReminder) return 'ingatkan';
    return 'selesai';
  }

  String get nextSuggestedPromptLabel {
    switch (nextSuggestedStepKey) {
      case 'judul':
        return AuthService.tr(
          'Tahap 1/5: Sebutkan "Judul tugas [nama tugas]"',
          'Step 1/5: Say "Judul tugas [task title]"',
          'الخطوة ١/٥: قل عنوان المهمة',
        );
      case 'matkul':
        return AuthService.tr(
          'Tahap 2/5: Sebutkan "Mata kuliah [nama matkul]"',
          'Step 2/5: Say "Mata kuliah [course name]"',
          'الخطوة ٢/٥: قل اسم المادة الدراسية',
        );
      case 'deskripsi':
        return AuthService.tr(
          'Tahap 3/5: Sebutkan "Deskripsi [detail tugas]"',
          'Step 3/5: Say "Deskripsi [task details]"',
          'الخطوة ٣/٥: قل وصف المهمة',
        );
      case 'deadline':
        return AuthService.tr(
          'Tahap 4/5: Sebutkan "Deadline [hari/tanggal & jam]"',
          'Step 4/5: Say "Deadline [date & time]"',
          'الخطوة ٤/٥: قل الموعد النهائي',
        );
      case 'ingatkan':
        return AuthService.tr(
          'Tahap 5/5: Sebutkan "Ingatkan [hari/tanggal & jam]"',
          'Step 5/5: Say "Ingatkan [date & time]"',
          'الخطوة ٥/٥: قل وقت التذكير',
        );
      default:
        return AuthService.tr(
          'Semua bagian sudah terisi! Kamu masih bisa lanjut bicara untuk mengubah bagian tertentu.',
          'All fields filled! You can still speak to update any part.',
          'تم ملء جميع الحقول! يمكنك المتابعة لتعديل أي جزء.',
        );
    }
  }
}

class AiVoiceService {
  static const List<String> _namaHari = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  static const List<String> _namaBulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  // Regex lengkap yang mengenali akhiran "-nya" ("mata kuliahnya", "judul tugasnya", "deadlinenya", "minta diingatkan", dll.)
  static final RegExp keywordRegex = RegExp(
    r'\b(judul\s+tugas(?:nya)?|nama\s+tugas(?:nya)?|judul(?:nya)?|mata\s+kuliah(?:nya)?|matkul(?:nya)?|pelajaran(?:nya)?|deskripsi\s+tugas(?:nya)?|deskripsi(?:nya)?|detail\s+tugas(?:nya)?|detail(?:nya)?|instruksi(?:nya)?|catatan(?:nya)?|tenggat\s+tugas(?:nya)?|tenggat\s+waktu(?:nya)?|tenggat(?:nya)?|deadline(?:nya)?|batas\s+waktu(?:nya)?|dikumpulkan(?:nya)?|mulai\s+ingatkan(?:\s+saya)?|minta\s+diingatkan|tolong\s+diingatkan|tolong\s+ingatkan|diingatkan(?:nya)?|ingatkan(?:\s+saya)?|pengingat(?:nya)?|alarm(?:nya)?)\b',
    caseSensitive: false,
  );

  static String formatTanggalIndo(DateTime dt) {
    final hari = _namaHari[(dt.weekday - 1).clamp(0, 6)];
    final bulan = _namaBulan[(dt.month - 1).clamp(0, 11)];
    return '$hari, ${dt.day} $bulan ${dt.year}';
  }

  static String formatJam12H(TimeOfDay time) {
    final int hourOfPeriod = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final String minuteStr = time.minute.toString().padLeft(2, '0');
    final String period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hourOfPeriod:$minuteStr $period';
  }

  /// Menyambung ucapan baru (Pause & Continue) ke transkrip yang sudah ada dengan cerdas.
  /// Jika pengguna berbicara satu-satu tanpa mengucapkan kata kunci, otomatis diarahkan ke tahap berikutnya!
  static String appendSpokenChunk({
    required String existingTranscript,
    required String newSpokenChunk,
    required AiParsedTaskResult? currentResult,
    String? forceTargetField, // 'judul', 'matkul', 'deskripsi', 'deadline', 'ingatkan'
  }) {
    final String cleanChunk = newSpokenChunk.trim();
    if (cleanChunk.isEmpty) return existingTranscript;

    String formattedChunk = cleanChunk;
    final bool chunkHasKeyword = keywordRegex.hasMatch(cleanChunk);

    // Jika pengguna menekan tombol mic khusus per kolom, atau berbicara bertahap tanpa kata kunci
    final String? targetField = forceTargetField ??
        (!chunkHasKeyword
            ? (currentResult?.nextSuggestedStepKey ?? 'judul')
            : null);

    if (targetField != null && !chunkHasKeyword) {
      switch (targetField) {
        case 'judul':
          formattedChunk = 'Judul tugas $cleanChunk';
          break;
        case 'matkul':
          formattedChunk = 'Mata kuliah $cleanChunk';
          break;
        case 'deskripsi':
          formattedChunk = 'Deskripsi $cleanChunk';
          break;
        case 'deadline':
          formattedChunk = 'Deadline $cleanChunk';
          break;
        case 'ingatkan':
        case 'reminder':
          formattedChunk = 'Ingatkan $cleanChunk';
          break;
      }
    } else if (forceTargetField != null && chunkHasKeyword) {
      // Jika pengguna menekan mic spesifik kolom (misal kolom Matkul) dan tetap bilang "mata kuliahnya ...", biarkan apa adanya
      formattedChunk = cleanChunk;
    }

    if (existingTranscript.trim().isEmpty) {
      return formattedChunk;
    }
    return '${existingTranscript.trim()}, $formattedChunk';
  }

  /// Parse kalimat suara pengguna menjadi data tugas + daftar pertanyaan klarifikasi otomatis
  static AiParsedTaskResult parseVoiceCommand(
    String rawText,
    List<String> daftarMatkul,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    String cleaned = rawText.trim();
    final matches = keywordRegex.allMatches(cleaned).toList();

    String extractedJudul = '';
    String extractedMatkul = '';
    String extractedDeskripsi = '';
    String extractedDeadline = '';
    String extractedReminder = '';

    bool hasSpokenJudul = false;
    bool hasSpokenMatkul = false;
    bool hasSpokenDeskripsi = false;
    bool hasSpokenDeadline = false;
    bool hasSpokenReminder = false;

    if (matches.isEmpty) {
      if (cleaned.isNotEmpty) {
        extractedJudul = cleaned;
        hasSpokenJudul = true;
      }
    } else {
      // Jika ada kalimat sebelum kata kunci pertama dan belum ada judul, jadikan kandidat judul
      if (matches.first.start > 0) {
        String prefix = cleaned.substring(0, matches.first.start).trim();
        prefix = prefix
            .replaceFirst(
              RegExp(r'^(tolong\s+)?(buatkan|buat|tambah|input|masukkan)\s+(tugas\s+)?', caseSensitive: false),
              '',
            )
            .replaceFirst(RegExp(r'[\.,;]+\s*$'), '')
            .trim();
        if (prefix.isNotEmpty) {
          extractedJudul = prefix;
          hasSpokenJudul = true;
        }
      }

      for (int i = 0; i < matches.length; i++) {
        final match = matches[i];
        final String key = match.group(0)!.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        final int contentStart = match.end;
        final int contentEnd = (i + 1 < matches.length) ? matches[i + 1].start : cleaned.length;
        String value = cleaned.substring(contentStart, contentEnd).trim();
        // Bersihkan kata penghubung di awal/akhir segmen
        value = value
            .replaceFirst(RegExp(r'^(:|-|adalah|yaitu|itu|untuk|nya)\s*', caseSensitive: false), '')
            .replaceFirst(RegExp(r'[\.,;]+\s*$'), '')
            .replaceFirst(RegExp(r'\s+(terus|lalu|kemudian|dan|sama)\s*$', caseSensitive: false), '')
            .trim();

        if (key.startsWith('judul') || key.startsWith('nama tugas')) {
          if (value.isNotEmpty) {
            extractedJudul = value;
            hasSpokenJudul = true;
          }
        } else if (key.startsWith('mata kuliah') || key.startsWith('matkul') || key.startsWith('pelajaran')) {
          if (value.isNotEmpty) {
            extractedMatkul = value;
            hasSpokenMatkul = true;
          }
        } else if (key.startsWith('deskripsi') || key.startsWith('detail') || key.startsWith('instruksi') || key.startsWith('catatan')) {
          if (value.isNotEmpty) {
            extractedDeskripsi = value;
            hasSpokenDeskripsi = true;
          }
        } else if (key.startsWith('deadline') || key.startsWith('tenggat') || key.startsWith('batas waktu') || key.startsWith('dikumpulkan')) {
          if (value.isNotEmpty) {
            extractedDeadline = value;
            hasSpokenDeadline = true;
          }
        } else if (key.startsWith('ingatkan') ||
            key.startsWith('mulai ingatkan') ||
            key.startsWith('minta diingatkan') ||
            key.startsWith('tolong diingatkan') ||
            key.startsWith('tolong ingatkan') ||
            key.startsWith('diingatkan') ||
            key.startsWith('pengingat') ||
            key.startsWith('alarm')) {
          if (value.isNotEmpty) {
            extractedReminder = value;
            hasSpokenReminder = true;
          }
        }
      }
    }

    // Kapitalisasi huruf awal judul & deskripsi
    extractedJudul = _capitalizeSentence(extractedJudul);
    extractedDeskripsi = _capitalizeSentence(extractedDeskripsi);

    final List<AiClarificationItem> clarifications = [];

    // 1. Cek & Sinkronisasi Mata Kuliah
    String finalMatkul = daftarMatkul.isNotEmpty ? daftarMatkul.first : 'Umum';
    if (extractedMatkul.isNotEmpty) {
      final matched = _findBestCourseMatch(extractedMatkul, daftarMatkul);
      if (matched != null) {
        finalMatkul = matched;
      } else {
        final cleanSpokenMatkul = _capitalizeWords(extractedMatkul);
        finalMatkul = cleanSpokenMatkul;
        clarifications.add(
          AiClarificationItem(
            id: 'clarify_matkul',
            field: 'matkul',
            spokenPhrase: extractedMatkul,
            question: AuthService.tr(
              'Mata kuliah "$cleanSpokenMatkul" belum ada di daftar matkulmu. Apakah ingin menggunakan nama ini atau pilih matkul yang sudah ada?',
              'Course "$cleanSpokenMatkul" is not in your course list yet. Use this new name or pick an existing course?',
              'المادة "$cleanSpokenMatkul" غير موجودة في قائمتك. هل تريد استخدامها أم اختيار مادة موجودة؟',
            ),
            options: [
              AiClarificationOption(
                label: '➕ Gunakan "$cleanSpokenMatkul"',
                courseName: cleanSpokenMatkul,
              ),
              ...daftarMatkul.take(4).map(
                    (m) => AiClarificationOption(
                      label: '📚 $m',
                      courseName: m,
                    ),
                  ),
            ],
          ),
        );
      }
    } else if (daftarMatkul.length > 1 && hasSpokenDeadline) {
      clarifications.add(
        AiClarificationItem(
          id: 'clarify_matkul_missing',
          field: 'matkul',
          spokenPhrase: AuthService.tr('Belum disebutkan', 'Not mentioned', 'لم يذكر'),
          question: AuthService.tr(
            'Kamu belum menyebutkan nama Mata Kuliah. Pilih mata kuliah untuk tugas ini:',
            'You did not mention the Course name. Please select a course for this task:',
            'لم تذكر اسم المادة الدراسية. اختر المادة لهذه المهمة:',
          ),
          options: daftarMatkul
              .map((m) => AiClarificationOption(label: '📚 $m', courseName: m))
              .toList(),
        ),
      );
    }

    // 2. Parse Tanggal & Jam Deadline + Deteksi Ambiguitas ("minggu depan", dll.)
    final deadlineParsed = _parseDateAndTime(
      phrase: extractedDeadline,
      today: today,
      defaultDate: today.add(const Duration(days: 1)),
      defaultTime: const TimeOfDay(hour: 13, minute: 0),
      isDeadline: true,
      onlyClarifyIfSpoken: !hasSpokenDeadline,
    );

    DateTime finalDeadlineDate = deadlineParsed.date;
    TimeOfDay finalDeadlineTime = deadlineParsed.time;
    if (hasSpokenDeadline) {
      clarifications.addAll(deadlineParsed.clarifications);
    }

    // 3. Parse Tanggal & Jam Pengingat ("Ingatkan Saya")
    final reminderParsed = _parseReminderDateAndTime(
      phrase: extractedReminder,
      today: today,
      deadlineDate: finalDeadlineDate,
      deadlineTime: finalDeadlineTime,
    );

    DateTime finalReminderDate = reminderParsed.date;
    TimeOfDay finalReminderTime = reminderParsed.time;
    if (hasSpokenReminder) {
      clarifications.addAll(reminderParsed.clarifications);
    }

    return AiParsedTaskResult(
      rawTranscript: cleaned,
      judul: extractedJudul,
      matkul: finalMatkul,
      deskripsi: extractedDeskripsi,
      deadlineDate: finalDeadlineDate,
      deadlineTime: finalDeadlineTime,
      reminderDate: finalReminderDate,
      reminderTime: finalReminderTime,
      hasSpokenJudul: hasSpokenJudul,
      hasSpokenMatkul: hasSpokenMatkul,
      hasSpokenDeskripsi: hasSpokenDeskripsi,
      hasSpokenDeadline: hasSpokenDeadline,
      hasSpokenReminder: hasSpokenReminder,
      clarifications: clarifications,
    );
  }

  static String? _findBestCourseMatch(String spoken, List<String> daftarMatkul) {
    final s = spoken.toLowerCase().trim();
    if (s.isEmpty) return null;
    for (final m in daftarMatkul) {
      if (m.toLowerCase() == s) return m;
    }
    for (final m in daftarMatkul) {
      final ml = m.toLowerCase();
      if (ml.contains(s) || s.contains(ml)) return m;
    }
    final spokenWords = s.split(RegExp(r'\s+')).where((w) => w.length > 2).toList();
    for (final m in daftarMatkul) {
      final mlWords = m.toLowerCase().split(RegExp(r'\s+'));
      if (spokenWords.any((sw) => mlWords.contains(sw))) {
        return m;
      }
    }
    return null;
  }

  static _DateTimeParseOutput _parseDateAndTime({
    required String phrase,
    required DateTime today,
    required DateTime defaultDate,
    required TimeOfDay defaultTime,
    required bool isDeadline,
    bool onlyClarifyIfSpoken = false,
  }) {
    final List<AiClarificationItem> items = [];
    final String lower = phrase.toLowerCase().trim();

    if (lower.isEmpty) {
      return _DateTimeParseOutput(date: defaultDate, time: defaultTime, clarifications: items);
    }

    DateTime resolvedDate = defaultDate;
    bool dateClarificationAdded = false;

    // 1. Cek "minggu depan" / "pekan depan" -> HARUS DIKLARIFIKASI SESUAI PERMINTAAN USER
    if (lower.contains('minggu depan') || lower.contains('pekan depan') || lower.contains('next week')) {
      final DateTime plus7Days = today.add(const Duration(days: 7));
      final int daysUntilNextMonday = ((DateTime.monday - today.weekday + 7) % 7) == 0
          ? 7
          : ((DateTime.monday - today.weekday + 7) % 7);
      final DateTime nextMonday = today.add(Duration(days: daysUntilNextMonday));
      final int daysUntilSunday = ((DateTime.sunday - today.weekday + 7) % 7) == 0
          ? 7
          : ((DateTime.sunday - today.weekday + 7) % 7);
      final DateTime upcomingSunday = today.add(Duration(days: daysUntilSunday));

      resolvedDate = plus7Days;
      dateClarificationAdded = true;
      items.add(
        AiClarificationItem(
          id: 'clarify_deadline_minggu_depan',
          field: 'deadline_date',
          spokenPhrase: phrase,
          question: AuthService.tr(
            'AI mendengar kamu menyebutkan deadline "Minggu Depan". Agar tidak salah paham, tanggal mana tepatnya yang kamu maksud?',
            'AI heard you say "Next Week" for the deadline. To avoid any misunderstanding, which exact date do you mean?',
            'سمع الذكاء الاصطناعي أن الموعد النهائي "الأسبوع القادم". لتجنب سوء الفهم، أي تاريخ تقصد بالضبط؟',
          ),
          options: [
            AiClarificationOption(
              label: '📅 7 Hari Lagi (${formatTanggalIndo(plus7Days)})',
              date: plus7Days,
            ),
            if (nextMonday != plus7Days)
              AiClarificationOption(
                label: '📅 Awal Pekan Depan (${formatTanggalIndo(nextMonday)})',
                date: nextMonday,
              ),
            AiClarificationOption(
              label: '📅 Hari Minggu (${formatTanggalIndo(upcomingSunday)})',
              date: upcomingSunday,
            ),
            AiClarificationOption(
              label: AuthService.tr('🗓️ Pilih Tanggal Sendiri', '🗓️ Pick Custom Date', '🗓️ اختر تاريخاً مخصصاً'),
              isCustomPicker: true,
            ),
          ],
        ),
      );
    } else if (lower.contains('bulan depan') || lower.contains('next month')) {
      final DateTime nextMonthSameDay = DateTime(today.year, today.month + 1, today.day);
      final DateTime firstOfNextMonth = DateTime(today.year, today.month + 1, 1);
      resolvedDate = nextMonthSameDay;
      dateClarificationAdded = true;
      items.add(
        AiClarificationItem(
          id: 'clarify_deadline_bulan_depan',
          field: 'deadline_date',
          spokenPhrase: phrase,
          question: AuthService.tr(
            'Kamu menyebutkan "Bulan Depan". Tanggal berapa di bulan depan yang kamu maksud?',
            'You mentioned "Next Month". Which exact date next month do you mean?',
            'لقد ذكرت "الشهر القادم". أي تاريخ في الشهر القادم تقصد؟',
          ),
          options: [
            AiClarificationOption(
              label: '📅 1 Bulan Lagi (${formatTanggalIndo(nextMonthSameDay)})',
              date: nextMonthSameDay,
            ),
            AiClarificationOption(
              label: '📅 Awal Bulan Depan (${formatTanggalIndo(firstOfNextMonth)})',
              date: firstOfNextMonth,
            ),
            AiClarificationOption(
              label: AuthService.tr('🗓️ Pilih Tanggal Sendiri', '🗓️ Pick Custom Date', '🗓️ اختر تاريخاً مخصصاً'),
              isCustomPicker: true,
            ),
          ],
        ),
      );
    } else if (lower.contains('akhir pekan') || lower.contains('akhir minggu') || lower.contains('weekend')) {
      final int daysToSat = ((DateTime.saturday - today.weekday + 7) % 7) == 0 ? 7 : ((DateTime.saturday - today.weekday + 7) % 7);
      final DateTime saturday = today.add(Duration(days: daysToSat));
      final DateTime sunday = saturday.add(const Duration(days: 1));
      resolvedDate = saturday;
      dateClarificationAdded = true;
      items.add(
        AiClarificationItem(
          id: 'clarify_deadline_weekend',
          field: 'deadline_date',
          spokenPhrase: phrase,
          question: AuthService.tr(
            'Kamu menyebutkan "Akhir Minggu / Weekend". Apakah hari Sabtu atau Minggu?',
            'You mentioned "Weekend". Do you mean Saturday or Sunday?',
            'لقد ذكرت "عطلة نهاية الأسبوع". هل تقصد السبت أم الأحد؟',
          ),
          options: [
            AiClarificationOption(
              label: '📅 Sabtu (${formatTanggalIndo(saturday)})',
              date: saturday,
            ),
            AiClarificationOption(
              label: '📅 Minggu (${formatTanggalIndo(sunday)})',
              date: sunday,
            ),
            AiClarificationOption(
              label: AuthService.tr('🗓️ Pilih Tanggal Sendiri', '🗓️ Pick Custom Date', '🗓️ اختر تاريخاً مخصصاً'),
              isCustomPicker: true,
            ),
          ],
        ),
      );
    } else if (lower.contains('hari ini') || lower.contains('today') || lower.contains('sekarang')) {
      resolvedDate = today;
    } else if (lower.contains('lusa')) {
      resolvedDate = today.add(const Duration(days: 2));
    } else if (lower.contains('besok') || lower.contains('tomorrow')) {
      resolvedDate = today.add(const Duration(days: 1));
    } else {
      final nHariMatch = RegExp(r'(\d+|satu|dua|tiga|empat|lima|enam|tujuh)\s+hari(?:\s+lagi)?').firstMatch(lower);
      if (nHariMatch != null) {
        final int n = _wordOrDigitsToInt(nHariMatch.group(1)!) ?? 1;
        resolvedDate = today.add(Duration(days: n));
      } else {
        final Map<String, int> mapHari = {
          'senin': DateTime.monday,
          'selasa': DateTime.tuesday,
          'rabu': DateTime.wednesday,
          'kamis': DateTime.thursday,
          'jumat': DateTime.friday,
          "jum'at": DateTime.friday,
          'sabtu': DateTime.saturday,
          'minggu': DateTime.sunday,
          'ahad': DateTime.sunday,
        };
        int? matchedWeekday;
        String? matchedDayName;
        for (final entry in mapHari.entries) {
          if (RegExp('\\b${entry.key}\\b').hasMatch(lower)) {
            matchedWeekday = entry.value;
            matchedDayName = _capitalizeWords(entry.key);
            break;
          }
        }
        if (matchedWeekday != null) {
          int diff = (matchedWeekday - today.weekday + 7) % 7;
          if (diff == 0) diff = 7;
          final DateTime thisComing = today.add(Duration(days: diff));
          final DateTime nextWeekDay = thisComing.add(const Duration(days: 7));
          resolvedDate = lower.contains('depan') && diff < 4 ? nextWeekDay : thisComing;
          dateClarificationAdded = true;
          items.add(
            AiClarificationItem(
              id: 'clarify_weekday_deadline',
              field: 'deadline_date',
              spokenPhrase: phrase,
              question: AuthService.tr(
                'Kamu menyebutkan hari "$matchedDayName". Apakah maksudmu hari $matchedDayName terdekat atau pekan berikutnya?',
                'You mentioned "$matchedDayName". Do you mean this coming $matchedDayName or the following week?',
                'لقد ذكرت يوم "$matchedDayName". هل تقصد هذا الأسبوع أم الأسبوع القادم؟',
              ),
              options: [
                AiClarificationOption(
                  label: '📅 ${formatTanggalIndo(thisComing)}',
                  date: thisComing,
                ),
                AiClarificationOption(
                  label: '📅 ${formatTanggalIndo(nextWeekDay)}',
                  date: nextWeekDay,
                ),
                AiClarificationOption(
                  label: AuthService.tr('🗓️ Pilih Tanggal Lain', '🗓️ Pick Another Date', '🗓️ اختر تاريخاً آخر'),
                  isCustomPicker: true,
                ),
              ],
            ),
          );
        } else {
          final explicitDate = _tryParseExplicitDate(lower, today);
          if (explicitDate != null) {
            resolvedDate = explicitDate;
          } else if (!dateClarificationAdded) {
            items.add(
              AiClarificationItem(
                id: 'clarify_unrecognized_date',
                field: 'deadline_date',
                spokenPhrase: phrase,
                question: AuthService.tr(
                  'AI mendengar "$phrase" untuk tanggal deadline. Silakan konfirmasi tanggal pastinya:',
                  'AI heard "$phrase" for the deadline date. Please confirm the exact date:',
                  'سمع الذكاء الاصطناعي "$phrase" للموعد النهائي. يرجى تأكيد التاريخ الدقيق:',
                ),
                options: [
                  AiClarificationOption(
                    label: '📅 Besok (${formatTanggalIndo(today.add(const Duration(days: 1)))})',
                    date: today.add(const Duration(days: 1)),
                  ),
                  AiClarificationOption(
                    label: '📅 3 Hari Lagi (${formatTanggalIndo(today.add(const Duration(days: 3)))})',
                    date: today.add(const Duration(days: 3)),
                  ),
                  AiClarificationOption(
                    label: '📅 7 Hari Lagi (${formatTanggalIndo(today.add(const Duration(days: 7)))})',
                    date: today.add(const Duration(days: 7)),
                  ),
                  AiClarificationOption(
                    label: AuthService.tr('🗓️ Pilih di Kalender', '🗓️ Pick on Calendar', '🗓️ اختر من التقويم'),
                    isCustomPicker: true,
                  ),
                ],
              ),
            );
          }
        }
      }
    }

    // 2. Parse Jam (Time) dari kalimat deadline
    final parsedTime = _extractTimeFromPhrase(lower);
    TimeOfDay resolvedTime = parsedTime ?? defaultTime;

    if (parsedTime == null) {
      items.add(
        AiClarificationItem(
          id: 'clarify_deadline_time',
          field: 'deadline_time',
          spokenPhrase: phrase,
          question: AuthService.tr(
            'Jam berapa batas pengumpulan (deadline) tugas ini?',
            'What time is the deadline for this task?',
            'في أي ساعة ينتهي موعد تسليم هذه المهمة؟',
          ),
          options: [
            const AiClarificationOption(label: '🕘 09:00 AM (Pagi)', time: TimeOfDay(hour: 9, minute: 0)),
            const AiClarificationOption(label: '🕐 01:00 PM (Siang)', time: TimeOfDay(hour: 13, minute: 0)),
            const AiClarificationOption(label: '🕔 05:00 PM (Sore)', time: TimeOfDay(hour: 17, minute: 0)),
            const AiClarificationOption(label: '🕚 11:59 PM (Malam)', time: TimeOfDay(hour: 23, minute: 59)),
            AiClarificationOption(
              label: AuthService.tr('⏰ Pilih Jam Sendiri', '⏰ Pick Custom Time', '⏰ اختر وقتاً مخصصاً'),
              isCustomPicker: true,
            ),
          ],
        ),
      );
    }

    return _DateTimeParseOutput(
      date: resolvedDate,
      time: resolvedTime,
      clarifications: items,
    );
  }

  static _DateTimeParseOutput _parseReminderDateAndTime({
    required String phrase,
    required DateTime today,
    required DateTime deadlineDate,
    required TimeOfDay deadlineTime,
  }) {
    final List<AiClarificationItem> items = [];
    final String lower = phrase.toLowerCase().trim();
    final now = DateTime.now();

    DateTime defaultReminderDate = deadlineDate.subtract(const Duration(days: 1));
    if (defaultReminderDate.isBefore(today)) {
      defaultReminderDate = today;
    }
    TimeOfDay defaultReminderTime = const TimeOfDay(hour: 8, minute: 0);
    if (defaultReminderDate == today) {
      final plus1Hour = now.add(const Duration(minutes: 30));
      defaultReminderTime = TimeOfDay(hour: plus1Hour.hour, minute: plus1Hour.minute);
    }

    if (lower.isEmpty) {
      return _DateTimeParseOutput(
        date: defaultReminderDate,
        time: defaultReminderTime,
        clarifications: items,
      );
    }

    DateTime resolvedDate = defaultReminderDate;
    if (lower.contains('sehari sebelum') || lower.contains('1 hari sebelum') || lower.contains('satu hari sebelum') || lower.contains('h-1') || lower.contains('h min 1')) {
      final d = deadlineDate.subtract(const Duration(days: 1));
      resolvedDate = d.isBefore(today) ? today : d;
    } else if (lower.contains('2 hari sebelum') || lower.contains('dua hari sebelum') || lower.contains('h-2')) {
      final d = deadlineDate.subtract(const Duration(days: 2));
      resolvedDate = d.isBefore(today) ? today : d;
    } else if (lower.contains('hari ini') || lower.contains('sekarang')) {
      resolvedDate = today;
    } else if (lower.contains('besok')) {
      resolvedDate = today.add(const Duration(days: 1));
    } else if (lower.contains('lusa')) {
      resolvedDate = today.add(const Duration(days: 2));
    } else if (lower.contains('minggu depan') || lower.contains('pekan depan')) {
      final plus7 = today.add(const Duration(days: 7));
      resolvedDate = plus7;
      items.add(
        AiClarificationItem(
          id: 'clarify_reminder_minggu_depan',
          field: 'reminder_date',
          spokenPhrase: phrase,
          question: AuthService.tr(
            'Kamu meminta pengingat "Minggu Depan". Tanggal berapa pengingat mulai diaktifkan?',
            'You asked for the reminder "Next Week". Which date should the reminder start?',
            'طلبت التذكير "الأسبوع القادم". في أي تاريخ يبدأ التذكير؟',
          ),
          options: [
            AiClarificationOption(
              label: '🔔 ${formatTanggalIndo(plus7)}',
              date: plus7,
            ),
            AiClarificationOption(
              label: '🔔 H-1 Deadline (${formatTanggalIndo(defaultReminderDate)})',
              date: defaultReminderDate,
            ),
            AiClarificationOption(
              label: AuthService.tr('🗓️ Pilih di Kalender', '🗓️ Pick on Calendar', '🗓️ اختر من التقويم'),
              isCustomPicker: true,
            ),
          ],
        ),
      );
    } else {
      final explicit = _tryParseExplicitDate(lower, today);
      if (explicit != null) {
        resolvedDate = explicit;
      }
    }

    final parsedTime = _extractTimeFromPhrase(lower);
    final TimeOfDay resolvedTime = parsedTime ?? defaultReminderTime;

    return _DateTimeParseOutput(
      date: resolvedDate,
      time: resolvedTime,
      clarifications: items,
    );
  }

  static TimeOfDay? _extractTimeFromPhrase(String lower) {
    if (lower.contains('tengah malam')) {
      return const TimeOfDay(hour: 23, minute: 59);
    }
    if (lower.contains('tengah hari') || lower.contains('siang bolong')) {
      return const TimeOfDay(hour: 12, minute: 0);
    }

    final setengahMatch = RegExp(r'(?:jam|pukul)\s+setengah\s+(\d{1,2})(?:\s*(pagi|siang|sore|malam))?').firstMatch(lower);
    if (setengahMatch != null) {
      int targetHour = int.tryParse(setengahMatch.group(1)!) ?? 1;
      int hour = (targetHour - 1) <= 0 ? 12 : (targetHour - 1);
      final String? meridiem = setengahMatch.group(2);
      hour = _adjustHourWithMeridiem(hour, meridiem);
      return TimeOfDay(hour: hour, minute: 30);
    }

    final jamMatch = RegExp(r'(?:jam|pukul)\s+(\d{1,2})(?:[:\.](\d{1,2}))?(?:\s*(pagi|siang|sore|malam|am|pm))?').firstMatch(lower);
    if (jamMatch != null) {
      int hour = int.tryParse(jamMatch.group(1)!) ?? 12;
      int minute = int.tryParse(jamMatch.group(2) ?? '0') ?? 0;
      final String? meridiem = jamMatch.group(3);
      hour = _adjustHourWithMeridiem(hour, meridiem);
      return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
    }

    if (RegExp(r'\bpagi\b').hasMatch(lower)) return const TimeOfDay(hour: 8, minute: 0);
    if (RegExp(r'\bsiang\b').hasMatch(lower)) return const TimeOfDay(hour: 13, minute: 0);
    if (RegExp(r'\bsore\b').hasMatch(lower)) return const TimeOfDay(hour: 16, minute: 30);
    if (RegExp(r'\bmalam\b').hasMatch(lower)) return const TimeOfDay(hour: 20, minute: 0);

    return null;
  }

  static int _adjustHourWithMeridiem(int hour, String? meridiem) {
    if (meridiem == null) return hour;
    final m = meridiem.toLowerCase();
    if (m == 'pm' || m == 'siang' || m == 'sore' || m == 'malam') {
      if (hour < 12) {
        if (m == 'siang' && hour == 11) return 11;
        return hour + 12;
      }
    } else if (m == 'am' || m == 'pagi') {
      if (hour == 12) return 0;
    }
    return hour;
  }

  static DateTime? _tryParseExplicitDate(String lower, DateTime today) {
    final slashMatch = RegExp(r'\b(\d{1,2})[\/\-](\d{1,2})(?:[\/\-](\d{2,4}))?\b').firstMatch(lower);
    if (slashMatch != null) {
      final int d = int.tryParse(slashMatch.group(1)!) ?? today.day;
      final int m = int.tryParse(slashMatch.group(2)!) ?? today.month;
      int y = int.tryParse(slashMatch.group(3) ?? '') ?? today.year;
      if (y < 100) y += 2000;
      try {
        final candidate = DateTime(y, m, d);
        return candidate.isBefore(today) ? DateTime(y + 1, m, d) : candidate;
      } catch (_) {}
    }

    final Map<String, int> bulanMap = {
      'januari': 1,
      'jan': 1,
      'februari': 2,
      'feb': 2,
      'maret': 3,
      'mar': 3,
      'april': 4,
      'apr': 4,
      'mei': 5,
      'juni': 6,
      'jun': 6,
      'juli': 7,
      'jul': 7,
      'agustus': 8,
      'agu': 8,
      'september': 9,
      'sep': 9,
      'oktober': 10,
      'okt': 10,
      'november': 11,
      'nov': 11,
      'desember': 12,
      'des': 12,
    };

    for (final entry in bulanMap.entries) {
      final regex = RegExp('(?:tanggal\\s+)?(\\d{1,2})\\s+${entry.key}(?:\\s+(\\d{4}))?');
      final match = regex.firstMatch(lower);
      if (match != null) {
        final int d = int.tryParse(match.group(1)!) ?? today.day;
        final int m = entry.value;
        final int y = int.tryParse(match.group(2) ?? '') ?? today.year;
        try {
          DateTime candidate = DateTime(y, m, d);
          if (candidate.isBefore(today) && match.group(2) == null) {
            candidate = DateTime(y + 1, m, d);
          }
          return candidate.isBefore(today) ? today : candidate;
        } catch (_) {}
      }
    }

    final tglOnly = RegExp(r'tanggal\s+(\d{1,2})\b').firstMatch(lower);
    if (tglOnly != null) {
      final int d = int.tryParse(tglOnly.group(1)!) ?? today.day;
      DateTime candidate = DateTime(today.year, today.month, d);
      if (candidate.isBefore(today)) {
        candidate = DateTime(today.year, today.month + 1, d);
      }
      return candidate;
    }

    return null;
  }

  static int? _wordOrDigitsToInt(String raw) {
    final map = {
      'satu': 1,
      'dua': 2,
      'tiga': 3,
      'empat': 4,
      'lima': 5,
      'enam': 6,
      'tujuh': 7,
    };
    return int.tryParse(raw) ?? map[raw.toLowerCase()];
  }

  static String _capitalizeSentence(String input) {
    final s = input.trim();
    if (s.isEmpty) return '';
    return s[0].toUpperCase() + s.substring(1);
  }

  static String _capitalizeWords(String input) {
    final s = input.trim();
    if (s.isEmpty) return '';
    return s
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }
}

class _DateTimeParseOutput {
  final DateTime date;
  final TimeOfDay time;
  final List<AiClarificationItem> clarifications;

  const _DateTimeParseOutput({
    required this.date,
    required this.time,
    required this.clarifications,
  });
}
