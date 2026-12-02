import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';
import '../screens/detail_task_screen.dart';

class AlarmService {
  static const MethodChannel _channel = MethodChannel('com.example.tugaspintar_app/alarm');
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  static Timer? _checkerTimer;
  static Timer? _fallbackToneTimer;
  static bool _isDialogShowing = false;
  static final ValueNotifier<bool> isPlayingPreview = ValueNotifier<bool>(false);
  static Timer? _previewAutoStopTimer;
  static final Set<String> _triggeredKeys = <String>{};
  static final Map<int, DateTime> _snoozedTasks = <int, DateTime>{};

  /// Inisialisasi layanan alarm & mulai pengecekan berkala (Sistem Rewel)
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedKeys = prefs.getStringList('triggered_alarm_keys') ?? [];
      _triggeredKeys.addAll(savedKeys);
    } catch (_) {}

    await requestPermission();

    _checkerTimer?.cancel();
    _checkerTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      checkDueTasks();
    });
  }

  /// Meminta izin notifikasi Android 13+
  static Future<void> requestPermission() async {
    try {
      await _channel.invokeMethod('requestPermission');
    } catch (_) {}
  }

  /// Ambil pengaturan suara alarm yang dipilih user
  static Future<String> _getSelectedSound() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('suara_alarm') ?? 'Default/kring';
    } catch (_) {
      return 'Default/kring';
    }
  }

  /// Ambil URI kustom (Nada Bawaan HP atau File MP3) jika ada
  static Future<String?> _getCustomUri() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uri = prefs.getString('custom_alarm_uri');
      if (uri != null && uri.trim().isNotEmpty) return uri.trim();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Pilih nada dari daftar alarm/ringtone bawaan HP Android
  static Future<String?> pickSystemRingtone() async {
    try {
      await stopAlarmSound();
      final currentUri = await _getCustomUri();
      final res = await _channel.invokeMethod('pickSystemRingtone', {
        'currentUri': currentUri,
      });
      if (res is Map) {
        final String? uri = res['uri']?.toString();
        final String? name = res['name']?.toString();
        if (uri != null && uri.isNotEmpty && name != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('custom_alarm_uri', uri);
          await prefs.setString('suara_alarm', name);
          await syncAllTaskAlarms();
          return name;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Pilih file audio / MP3 dari penyimpanan HP
  static Future<String?> pickMp3File() async {
    try {
      await stopAlarmSound();
      final res = await _channel.invokeMethod('pickMp3File');
      if (res is Map) {
        final String? uri = res['uri']?.toString();
        final String? name = res['name']?.toString();
        if (uri != null && uri.isNotEmpty && name != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('custom_alarm_uri', uri);
          await prefs.setString('suara_alarm', name);
          await syncAllTaskAlarms();
          return name;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Pilih nada preset bawaan aplikasi
  static Future<void> selectPresetSound(String presetName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('custom_alarm_uri');
    await prefs.setString('suara_alarm', presetName);
    await syncAllTaskAlarms();
  }

  /// Buka mikrofon suara native Android (Speech-to-Text) untuk Asisten AI
  static Future<String?> startVoiceInput({
    String locale = 'id-ID',
    String? prompt,
  }) async {
    try {
      final res = await _channel.invokeMethod('startVoiceInput', {
        'locale': locale,
        'prompt': prompt ??
            'Ucapkan: Judul tugas, Mata kuliah, Deskripsi, Deadline, dan Pengingat...',
      }).timeout(const Duration(seconds: 12), onTimeout: () => null);
      if (res != null && res.toString().trim().isNotEmpty) {
        return res.toString().trim();
      }
    } catch (_) {}
    return null;
  }

  /// Bunyikan suara alarm (Native Ringtone/MP3/Alarm + Fallback System Sound & Getar)
  static Future<void> playAlarmSound({
    String? customSound,
    String? customUri,
    int durationMs = 6000,
  }) async {
    await stopAlarmSound();

    final soundType = customSound ?? await _getSelectedSound();
    final uriToUse = customUri ?? (customSound == null ? await _getCustomUri() : null);

    isPlayingPreview.value = true;
    _previewAutoStopTimer?.cancel();
    _previewAutoStopTimer = Timer(Duration(milliseconds: durationMs), () {
      isPlayingPreview.value = false;
    });

    bool nativeWorked = false;
    try {
      await _channel.invokeMethod('playAlarmSound', {
        'soundType': soundType,
        'customUri': uriToUse,
        'durationMs': durationMs,
      });
      nativeWorked = true;
    } catch (_) {
      nativeWorked = false;
    }

    // Hanya aktifkan fallback audio timer JIKA native Android MethodChannel gagal
    if (!nativeWorked) {
      _fallbackToneTimer?.cancel();
      int elapsed = 0;
      const int stepMs = 700;
      _fallbackToneTimer = Timer.periodic(const Duration(milliseconds: stepMs), (timer) {
        elapsed += stepMs;
        if (elapsed > durationMs) {
          timer.cancel();
          isPlayingPreview.value = false;
          return;
        }
        HapticFeedback.vibrate();
        SystemSound.play(SystemSoundType.alert);
      });
    }
  }

  /// Hentikan suara alarm yang sedang berbunyi
  static Future<void> stopAlarmSound() async {
    _previewAutoStopTimer?.cancel();
    _previewAutoStopTimer = null;
    isPlayingPreview.value = false;
    _fallbackToneTimer?.cancel();
    _fallbackToneTimer = null;
    try {
      await _channel.invokeMethod('stopAlarmSound');
    } catch (_) {}
  }

  /// Toggle tes bunyi suara alarm yang dipilih user di halaman Pengaturan
  static Future<void> toggleTestAlarmSound({int durationMs = 8000}) async {
    if (isPlayingPreview.value) {
      await stopAlarmSound();
    } else {
      await playAlarmSound(durationMs: durationMs);
    }
  }

  /// Tampilkan notifikasi sistem HP + bunyikan alarm
  static Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    bool playSound = true,
  }) async {
    final soundType = await _getSelectedSound();
    final customUri = await _getCustomUri();
    bool nativeWorked = false;
    try {
      await _channel.invokeMethod('showNotification', {
        'id': id,
        'title': title,
        'body': body,
        'soundType': soundType,
        'customUri': customUri,
        'playSound': playSound,
      });
      nativeWorked = true;
    } catch (_) {
      nativeWorked = false;
    }

    if (playSound && !nativeWorked) {
      await playAlarmSound(customSound: soundType, customUri: customUri, durationMs: 6000);
    }
  }

  /// Daftarkan tugas baru tanpa memicu dering alarm seketika saat tombol simpan ditekan
  static Future<void> registerNewTask(Map<String, dynamic> tugas) async {
    final int taskId = (tugas['id'] is int)
        ? tugas['id'] as int
        : int.tryParse(tugas['id'].toString()) ?? 0;
    final DateTime? reminderDt = _parseDateTime(tugas['pengingat']?.toString());
    final DateTime now = DateTime.now();

    // Jika waktu pengingat yang dipilih sudah lewat dari menit sekarang saat baru dibuat,
    // tandai slot yang sudah lewat agar tidak langsung berdering saat tombol Simpan ditekan
    if (taskId != 0 && reminderDt != null && !now.isBefore(reminderDt)) {
      final int diffMinutes = now.difference(reminderDt).inMinutes;
      final int currentSlot = diffMinutes ~/ 120;
      for (int s = 0; s <= currentSlot; s++) {
        await _markKeyTriggered('rewel_${taskId}_slot_$s');
      }
    }

    await scheduleTaskAlarms(tugas);
  }

  /// Buat kalimat judul & isi notifikasi yang menarik dan memotivasi mahasiswa
  static Map<String, String> _buildEngagingCopy({
    required String judul,
    required String matkul,
    required String deadlineStr,
    required int slotIndex,
    bool isDeadlineWarning = false,
    bool isSnooze = false,
  }) {
    if (isDeadlineWarning) {
      return {
        'label': '⏰ Panggilan Terakhir Sebelum Deadline!',
        'title': '🚨 Yuk Tuntaskan "$judul" Sekarang!',
        'body': '⚡ Batas waktu matkul $matkul ($deadlineStr) tinggal sebentar lagi! Ayo selesaikan dan unggah buktinya biar hati tenang ✨',
      };
    }

    if (isSnooze) {
      return {
        'label': '🔔 Waktunya Lanjut Produktif!',
        'title': '🔥 Istirahat Selesai, Yuk Garap "$judul"!',
        'body': '📚 Tugas mata kuliah $matkul sudah menunggumu kembali. Cicil sedikit sekarang jauh lebih ringan daripada ditumpuk! 💪',
      };
    }

    if (slotIndex <= 0) {
      return {
        'label': '🚀 Saatnya Eksekusi Tugas Kuliah!',
        'title': '✨ Yuk Mulai Cicil Tugas "$judul"!',
        'body': '📖 Mata kuliah $matkul memanggilmu nih! Kerjakan dari sekarang yuk supaya bebas panik menjelang tenggat ($deadlineStr) 🌟',
      };
    } else if (slotIndex == 1) {
      return {
        'label': '🔔 Sistem Rewel • Pengingat Rutin',
        'title': '⏳ Hey, Tugas "$judul" Jangan Dilupakan Ya!',
        'body': '💡 Sudah 2 jam berlalu! Yuk buka materi $matkul dan selesaikan satu bagian dulu hari ini. Kamu pasti bisa! 🔥',
      };
    } else if (slotIndex == 2) {
      return {
        'label': '⚡ Sistem Rewel • Ayo Tetap Fokus!',
        'title': '🎯 "$judul" Masih Menunggu Sentuhanmu!',
        'body': '🚀 Jangan biarkan tugas $matkul menumpuk! Yuk luangkan waktu sebentar agar waktu istirahatmu nanti lebih tenang ✨',
      };
    } else {
      return {
        'label': '🚨 Sistem Rewel • Anti Menunda Tugas!',
        'title': '🔥 Yuk Gas Selesaikan "$judul" Sekarang!',
        'body': '⏰ Tenggat matkul $matkul ($deadlineStr) makin dekat lho! Lebih cepat beres, lebih cepat santai tanpa beban kuliah 💯',
      };
    }
  }

  /// Jam tenang / waktu tidur: pukul 21:00 malam sampai sebelum 09:00 pagi.
  /// Pengingat hanya aktif pada pukul 09:00 pagi s/d 20:59 malam.
  static bool isQuietHours(DateTime dt) {
    return dt.hour >= 21 || dt.hour < 9;
  }

  /// Jadwalkan alarm native Android untuk 1 tugas (Pengingat awal + Sistem Rewel tiap 2 jam)
  static Future<void> scheduleTaskAlarms(Map<String, dynamic> tugas) async {
    if (tugas['status'] == 'Selesai') return;

    final int baseId = (tugas['id'] is int)
        ? tugas['id'] as int
        : int.tryParse(tugas['id'].toString()) ?? DateTime.now().millisecondsSinceEpoch;
    final String judul = (tugas['judul'] ?? 'Tugas Kuliah').toString();
    final String matkul = (tugas['sumber'] ?? 'Umum').toString();
    final String reminderRaw = (tugas['pengingat'] ?? '').toString().trim();
    final String deadlineRaw = (tugas['tanggal_deadline'] ?? '').toString().trim();
    final String soundType = await _getSelectedSound();
    final String? customUri = await _getCustomUri();

    DateTime? reminderDt = _parseDateTime(reminderRaw);
    DateTime? deadlineDt = _parseDateTime(deadlineRaw);
    final DateTime now = DateTime.now();

    if (reminderDt != null) {
      // Jadwalkan pengingat awal dan kelipatan 2 jam (Sistem Rewel), lewati jam tidur (21:00 - 09:00)
      int scheduledCount = 0;
      for (int i = 0; i < 14 && scheduledCount < 6; i++) {
        final DateTime triggerTime = reminderDt.add(Duration(hours: i * 2));
        if (deadlineDt != null && triggerTime.isAfter(deadlineDt)) break;
        if (isQuietHours(triggerTime)) continue;
        if (triggerTime.isAfter(now)) {
          scheduledCount++;
          final int alarmId = (baseId % 100000) * 10 + (i % 9);
          final copy = _buildEngagingCopy(
            judul: judul,
            matkul: matkul,
            deadlineStr: deadlineRaw.isEmpty ? '-' : deadlineRaw,
            slotIndex: i,
          );
          try {
            await _channel.invokeMethod('scheduleAlarm', {
              'id': alarmId,
              'triggerAtMillis': triggerTime.millisecondsSinceEpoch,
              'title': copy['title']!,
              'body': copy['body']!,
              'soundType': soundType,
              'customUri': customUri,
            });
          } catch (_) {}
        }
      }
    }

    if (deadlineDt != null && deadlineDt.isAfter(now)) {
      final int deadlineAlarmId = (baseId % 100000) * 10 + 9;
      final copy = _buildEngagingCopy(
        judul: judul,
        matkul: matkul,
        deadlineStr: deadlineRaw.isEmpty ? '-' : deadlineRaw,
        slotIndex: 9,
        isDeadlineWarning: true,
      );
      try {
        await _channel.invokeMethod('scheduleAlarm', {
          'id': deadlineAlarmId,
          'triggerAtMillis': deadlineDt.millisecondsSinceEpoch,
          'title': copy['title']!,
          'body': copy['body']!,
          'soundType': soundType,
          'customUri': customUri,
        });
      } catch (_) {}
    }
  }

  /// Batalkan semua jadwal alarm untuk tugas yang sudah selesai / dihapus
  static Future<void> cancelTaskAlarms(int taskId) async {
    _snoozedTasks.remove(taskId);
    for (int i = 0; i <= 9; i++) {
      final int alarmId = (taskId % 100000) * 10 + i;
      try {
        await _channel.invokeMethod('cancelAlarm', {'id': alarmId});
      } catch (_) {}
    }
  }

  /// Sinkronisasi seluruh tugas aktif di RAM dengan AlarmManager
  static Future<void> syncAllTaskAlarms() async {
    for (final item in AuthService.ramTugas) {
      if (item is Map<String, dynamic>) {
        if (item['status'] != 'Selesai') {
          await scheduleTaskAlarms(item);
        }
      } else if (item is Map) {
        final map = Map<String, dynamic>.from(item);
        if (map['status'] != 'Selesai') {
          await scheduleTaskAlarms(map);
        }
      }
    }
  }

  /// Cek secara real-time apakah ada tugas yang waktunya berbunyi sekarang
  static Future<void> checkDueTasks() async {
    if (AuthService.ramTugas.isEmpty) return;
    final DateTime now = DateTime.now();
    // Jangan ganggu saat jam tidur (21:00 - 08:59)
    if (isQuietHours(now)) return;

    for (final raw in AuthService.ramTugas) {
      if (raw is! Map) continue;
      final Map<String, dynamic> tugas = Map<String, dynamic>.from(raw);
      if (tugas['status'] == 'Selesai') continue;

      final int taskId = (tugas['id'] is int)
          ? tugas['id'] as int
          : int.tryParse(tugas['id'].toString()) ?? 0;
      if (taskId == 0) continue;

      final String judul = (tugas['judul'] ?? 'Tugas Kuliah').toString();
      final String matkul = (tugas['sumber'] ?? 'Umum').toString();
      final String deadlineStr = tugas['tanggal_deadline']?.toString() ?? '-';
      final DateTime? reminderDt = _parseDateTime(tugas['pengingat']?.toString());
      final DateTime? deadlineDt = _parseDateTime(deadlineStr);

      // 1. Cek jika tugas sedang di-snooze (Tunda 5 Menit)
      if (_snoozedTasks.containsKey(taskId)) {
        final DateTime snoozeTarget = _snoozedTasks[taskId]!;
        if (!now.isBefore(snoozeTarget)) {
          _snoozedTasks.remove(taskId);
          final copy = _buildEngagingCopy(
            judul: judul,
            matkul: matkul,
            deadlineStr: deadlineStr,
            slotIndex: 0,
            isSnooze: true,
          );
          await _triggerAlarmForTask(
            taskId: taskId,
            judul: judul,
            matkul: matkul,
            deadlineStr: deadlineStr,
            label: copy['label']!,
            notifTitle: copy['title']!,
            notifBody: copy['body']!,
          );
          return;
        }
      }

      // 2. Cek waktu Mulai Ingatkan Saya + kelipatan 2 jam (Sistem Rewel)
      if (reminderDt != null && !now.isBefore(reminderDt)) {
        if (deadlineDt == null || now.isBefore(deadlineDt.add(const Duration(hours: 24)))) {
          final int diffMinutes = now.difference(reminderDt).inMinutes;
          final int slot2Hours = diffMinutes ~/ 120; // Tiap 120 menit (2 jam)
          final String slotKey = 'rewel_${taskId}_slot_$slot2Hours';

          if (!_triggeredKeys.contains(slotKey)) {
            await _markKeyTriggered(slotKey);
            final copy = _buildEngagingCopy(
              judul: judul,
              matkul: matkul,
              deadlineStr: deadlineStr,
              slotIndex: slot2Hours,
            );
            await _triggerAlarmForTask(
              taskId: taskId,
              judul: judul,
              matkul: matkul,
              deadlineStr: deadlineStr,
              label: copy['label']!,
              notifTitle: copy['title']!,
              notifBody: copy['body']!,
            );
            return;
          }
        }
      }

      // 3. Cek jika sudah masuk 1 jam sebelum deadline
      if (deadlineDt != null) {
        final int minutesToDeadline = deadlineDt.difference(now).inMinutes;
        if (minutesToDeadline <= 60 && minutesToDeadline >= -5) {
          final String deadlineKey = 'deadline_warn_$taskId';
          if (!_triggeredKeys.contains(deadlineKey)) {
            await _markKeyTriggered(deadlineKey);
            final copy = _buildEngagingCopy(
              judul: judul,
              matkul: matkul,
              deadlineStr: deadlineStr,
              slotIndex: 9,
              isDeadlineWarning: true,
            );
            await _triggerAlarmForTask(
              taskId: taskId,
              judul: judul,
              matkul: matkul,
              deadlineStr: deadlineStr,
              label: copy['label']!,
              notifTitle: copy['title']!,
              notifBody: copy['body']!,
            );
            return;
          }
        }
      }
    }
  }

  static Future<void> _markKeyTriggered(String key) async {
    _triggeredKeys.add(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('triggered_alarm_keys', _triggeredKeys.toList());
    } catch (_) {}
  }

  static Color _resolveWarnaMatkul(String namaMatkul) {
    for (final matkul in AuthService.ramMatkul) {
      if (matkul is! Map) continue;
      final String mentah = (matkul['nama_matkul'] ?? '').toString();
      if (mentah.contains('|')) {
        final parts = mentah.split('|');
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

  /// Fungsi untuk memicu Notifikasi HP + Suara Alarm + Dialog Pop-up Interaktif
  static Future<void> _triggerAlarmForTask({
    required int taskId,
    required String judul,
    required String matkul,
    required String deadlineStr,
    required String label,
    required String notifTitle,
    required String notifBody,
  }) async {
    if (_isDialogShowing) return;

    await stopAlarmSound();
    await showNotification(
      id: taskId % 100000,
      title: notifTitle,
      body: notifBody,
      playSound: true,
    );

    final BuildContext? ctx = navigatorKey.currentContext;
    if (ctx != null && ctx.mounted && !_isDialogShowing) {
      _isDialogShowing = true;
      showDialog(
        context: ctx,
        barrierDismissible: false,
        builder: (dialogCtx) {
          return Dialog(
            backgroundColor: AuthService.cardColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: Color(0xFF7C4DFF), width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.notifications_active_rounded, color: Color(0xFF7C4DFF), size: 44),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF7C4DFF), fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    judul,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AuthService.textPrimary, fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '📚 ${AuthService.tr('Mata Kuliah', 'Course', 'المادة')}: $matkul',
                      style: const TextStyle(color: Color(0xFF0EA5E9), fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    notifBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AuthService.textSecondary, fontSize: 13, height: 1.45),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      stopAlarmSound();
                      _isDialogShowing = false;
                      Navigator.pop(dialogCtx);

                      // Cari data tugas yang sesuai di RAM lalu buka halaman Detail Tugas otomatis
                      dynamic targetTugas;
                      for (final item in AuthService.ramTugas) {
                        if (item is Map && (item['id'] == taskId || item['id'].toString() == taskId.toString())) {
                          targetTugas = item;
                          break;
                        }
                      }
                      targetTugas ??= {
                        'id': taskId,
                        'judul': judul,
                        'sumber': matkul,
                        'tanggal_deadline': deadlineStr,
                        'status': 'Belum Selesai',
                        'deskripsi': '-',
                      };

                      final Color warnaMatkul = _resolveWarnaMatkul(matkul);
                      navigatorKey.currentState?.push(
                        MaterialPageRoute(
                          builder: (_) => DetailTaskScreen(
                            tugas: targetTugas,
                            warnaMatkul: warnaMatkul,
                            autoStartWorking: true,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.rocket_launch_rounded, size: 20),
                    label: Text(
                      AuthService.tr('Mulai Kerjakan Sekarang', 'Start Working Now', 'ابدأ العمل الآن'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () {
                      stopAlarmSound();
                      _snoozedTasks[taskId] = DateTime.now().add(const Duration(minutes: 5));
                      _isDialogShowing = false;
                      Navigator.pop(dialogCtx);
                    },
                    icon: Icon(Icons.snooze_rounded, color: AuthService.textSecondary, size: 18),
                    label: Text(
                      AuthService.tr('Snooze 5 Menit Lagi', 'Snooze 5 Minutes', 'تأجيل ٥ دقائق'),
                      style: TextStyle(color: AuthService.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ).then((_) {
        _isDialogShowing = false;
      });
    }
  }

  /// Tes langsung bunyi alarm & notifikasi dari menu Pengaturan
  static Future<void> testAlarmAndNotification() async {
    await _triggerAlarmForTask(
      taskId: 99999,
      judul: 'Siap Jadi Mahasiswa Anti-Deadliner! 🎓',
      matkul: 'Simulasi Sistem Rewel',
      deadlineStr: 'Tepat Waktu',
      label: '✨ TES ALARM & NOTIFIKASI PINTAR',
      notifTitle: '🚀 Halo Pejuang SKS! Alarm TugasPintar Siap Beraksi 🔔',
      notifBody: '💡 Nantinya setiap tugas kuliahmu akan diingatkan seperti ini agar semua tugas tuntas tepat waktu tanpa drama begadang! 🔥',
    );
  }

  static DateTime? _parseDateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty || raw == '-') return null;
    try {
      return DateTime.parse(raw.trim());
    } catch (_) {
      return null;
    }
  }
}

