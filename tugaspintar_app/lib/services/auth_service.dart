import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  // Default menggunakan Ngrok Tunnel permanen agar bisa diakses dari mana saja & perangkat mana saja
  static String baseUrl = 'https://childish-demeanor-sustained.ngrok-free.dev/api';
  static bool _isDiscovering = false;
  static bool _hasVerifiedUrl = false;
  static Future<void>? _discoveryFuture;

  // Shared in-memory cache agar sinkron di Beranda, Matkul, dan Riwayat
  static List<dynamic> ramTugas = [];
  static List<dynamic> ramMatkul = [];

  // --- TEMA GLOBAL (AWAL MASUK MODE TERANG = false) ---
  static final ValueNotifier<bool> isDarkNotifier = ValueNotifier<bool>(false);
  static bool get isDarkMode => isDarkNotifier.value;

  static Future<void> toggleDarkMode(bool value) async {
    isDarkNotifier.value = value;
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_dark_mode', value);
  }

  // --- BAHASA GLOBAL (IND, ENG, ARB) ---
  static final ValueNotifier<String> langNotifier = ValueNotifier<String>('IND');
  static String get lang => langNotifier.value;

  static Future<void> setLanguage(String code) async {
    langNotifier.value = code;
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('bahasa_aplikasi', code);
  }

  /// Helper terjemahan 3 bahasa: Indonesia (IND), Inggris (ENG), Arab (ARB)
  static String tr(String idText, String enText, [String? arText]) {
    if (lang == 'ENG') return enText;
    if (lang == 'ARB') return arText ?? enText;
    return idText;
  }

  static Listenable get appListenables => Listenable.merge([isDarkNotifier, langNotifier]);

  // Warna dinamis sesuai Mode Terang / Mode Gelap dengan estetika tema yang sama
  static Color get bgColor => isDarkMode ? const Color(0xFF0A1D24) : const Color(0xFFF1F5F9);
  static Color get cardColor => isDarkMode ? const Color(0xFF283A42) : Colors.white;
  static Color get inputColor => isDarkMode ? const Color(0xFF0E252E) : const Color(0xFFF8FAFC);
  static Color get navColor => isDarkMode ? const Color(0xFF13262E) : Colors.white;
  static Color get textPrimary => isDarkMode ? Colors.white : const Color(0xFF0F172A);
  static Color get textSecondary => isDarkMode ? Colors.white70 : const Color(0xFF475569);
  static Color get textMuted => isDarkMode ? Colors.white54 : const Color(0xFF64748B);
  static Color get textHint => isDarkMode ? Colors.white30 : const Color(0xFF94A3B8);
  static Color get borderColor => isDarkMode ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0);
  static Color get dividerColor => isDarkMode ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0);

  static void clearCache() {
    ramTugas = [];
    ramMatkul = [];
  }

  /// Simpan cadangan data RAM ke SharedPreferences agar aman saat offline / server tidak aktif
  static Future<void> simpanCacheLokal() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString('cache_ram_tugas', jsonEncode(ramTugas));
      await prefs.setString('cache_ram_matkul', jsonEncode(ramMatkul));
    } catch (_) {}
  }

  /// Muat cadangan data dari SharedPreferences ke RAM
  static Future<void> muatCacheLokal() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      final strTugas = prefs.getString('cache_ram_tugas');
      if (strTugas != null && strTugas.isNotEmpty) {
        final decoded = jsonDecode(strTugas);
        if (decoded is List && decoded.isNotEmpty) {
          ramTugas = List<dynamic>.from(decoded);
        }
      }
      final strMatkul = prefs.getString('cache_ram_matkul');
      if (strMatkul != null && strMatkul.isNotEmpty) {
        final decoded = jsonDecode(strMatkul);
        if (decoded is List && decoded.isNotEmpty) {
          ramMatkul = List<dynamic>.from(decoded);
        }
      }
    } catch (_) {}
  }

  static Map<String, String> getHeaders(String? token, {bool isJson = false}) {
    return {
      if (isJson) 'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
      'ngrok-skip-browser-warning': 'true',
    };
  }

  /// Helper untuk membersihkan input user menjadi format http://IP:8000/api atau https://domain/api
  static String formatBaseUrl(String input) {
    String clean = input.replaceAll(' ', '').trim();
    if (clean.isEmpty) return baseUrl;

    // Jika memasukkan domain publik seperti ngrok atau domain ber-HTTPS
    if (clean.contains('ngrok') || clean.contains('.app') || clean.contains('.dev') || clean.contains('.io')) {
      if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
        clean = 'https://$clean';
      }
      clean = clean.replaceAll(RegExp(r'/+$'), '');
      if (!clean.endsWith('/api')) {
        clean = '$clean/api';
      }
      return clean;
    }

    // Untuk IP lokal (127.0.0.1, 192.168.x.x, 172.x.x.x, dll)
    if (!clean.startsWith('http://') && !clean.startsWith('https://')) {
      clean = 'http://$clean';
    }
    final withoutProtocol = clean.replaceFirst(RegExp(r'^https?://'), '');
    final hasPort = RegExp(r':\d+').hasMatch(withoutProtocol);
    if (!hasPort) {
      clean = '$clean:8000';
    }
    clean = clean.replaceAll(RegExp(r'/+$'), '');
    if (!clean.endsWith('/api')) {
      clean = '$clean/api';
    }
    return clean;
  }

  static Future<void> setManualBaseUrl(String input) async {
    final formatted = formatBaseUrl(input);
    baseUrl = formatted;
    _hasVerifiedUrl = true;
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('saved_base_url', formatted);
  }

  /// Dialog modal untuk melihat / mengubah IP server langsung dari aplikasi
  static Future<void> showServerConfigDialog(BuildContext context) async {
    final controller = TextEditingController(text: baseUrl);
    String statusMessage = '';
    Color statusColor = Colors.grey;
    bool isChecking = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              backgroundColor: cardColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: borderColor),
              ),
              title: Row(
                children: [
                  const Icon(Icons.dns_rounded, color: Color(0xFF7C4DFF)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr('Atur IP / Server Laptop', 'Server / Laptop IP Config', 'إعداد خادم الحاسوب'),
                      style: TextStyle(color: textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      'Masukkan IP server laptop (127.0.0.1:8000 via kabel USB, atau 192.168.110.127:8000 via Wi-Fi):',
                      'Enter laptop server IP (127.0.0.1:8000 via USB cable, or 192.168.110.127:8000 via Wi-Fi):',
                      'أدخل عنوان IP لخادم الكمبيوتر المحمول:',
                    ),
                    style: TextStyle(color: textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    style: TextStyle(color: textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: inputColor,
                      hintText: '127.0.0.1:8000 atau link ngrok',
                      hintStyle: TextStyle(color: textHint),
                      prefixIcon: Icon(Icons.link_rounded, color: textSecondary),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.content_paste_rounded, size: 20),
                        tooltip: 'Tempel dari Clipboard',
                        onPressed: () async {
                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                          if (data != null && data.text != null && data.text!.isNotEmpty) {
                            setDialogState(() {
                              controller.text = data.text!.trim();
                            });
                          }
                        },
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: borderColor),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.usb_rounded, size: 14, color: Color(0xFF10B981)),
                        label: const Text('Kabel USB (127.0.0.1)', style: TextStyle(fontSize: 11)),
                        backgroundColor: inputColor,
                        side: BorderSide(color: borderColor),
                        onPressed: () {
                          setDialogState(() {
                            controller.text = 'http://127.0.0.1:8000/api';
                          });
                        },
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.cloud_rounded, size: 14, color: Color(0xFF3B82F6)),
                        label: const Text('Link Ngrok (Online)', style: TextStyle(fontSize: 11)),
                        backgroundColor: inputColor,
                        side: BorderSide(color: borderColor),
                        onPressed: () {
                          setDialogState(() {
                            if (!controller.text.contains('ngrok')) {
                              controller.text = 'https://';
                            }
                          });
                        },
                      ),
                    ],
                  ),
                  if (statusMessage.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (isChecking)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF7C4DFF)),
                          )
                        else
                          Icon(statusColor == Colors.green ? Icons.check_circle_rounded : Icons.error_rounded, color: statusColor, size: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            statusMessage,
                            style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isChecking
                      ? null
                      : () async {
                          setDialogState(() {
                            isChecking = true;
                            statusMessage = tr('Mengecek koneksi ke port 8000...', 'Testing port 8000...', 'جارٍ الاختبار...');
                            statusColor = const Color(0xFF7C4DFF);
                          });
                          final candidate = formatBaseUrl(controller.text);
                          final hit = await _cekServer(candidate, timeout: const Duration(seconds: 3));
                          setDialogState(() {
                            isChecking = false;
                            if (hit != null) {
                              statusMessage = tr('Terhubung! Backend laptop aktif 🎉', 'Connected! Laptop backend active 🎉', 'متصل بنجاح');
                              statusColor = Colors.green;
                            } else {
                              statusMessage = tr('Gagal terhubung! Pastikan backend di laptop sudah dijalankan.', 'Connection failed! Start backend on laptop.', 'فشل الاتصال');
                              statusColor = Colors.red;
                            }
                          });
                        },
                  child: Text(tr('Tes Koneksi', 'Test', 'اختبار')),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C4DFF),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () async {
                    await setManualBaseUrl(controller.text);
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Alamat server disimpan: $baseUrl'),
                          backgroundColor: const Color(0xFF10B981),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  child: Text(tr('Simpan', 'Save', 'حفظ')),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Mengecek apakah candidateUrl adalah server TugasPintar yang aktif
  static Future<String?> _cekServer(String candidateBaseUrl, {Duration timeout = const Duration(milliseconds: 1500)}) async {
    try {
      final clean = candidateBaseUrl.replaceAll(' ', '').trim();
      final response = await http
          .get(
            Uri.parse('$clean/ping'),
            headers: {
              'Accept': 'application/json',
              'ngrok-skip-browser-warning': 'true',
            },
          )
          .timeout(timeout);
      if (response.statusCode == 200 && response.body.contains('tugaspintar')) {
        return clean;
      }
    } catch (_) {}
    return null;
  }

  /// Balapan paralel: langsung selesai begitu ada 1 kandidat URL yang merespons aktif (tanpa menunggu kandidat lain timeout!)
  static Future<String?> _raceCandidates(List<String> candidates, {Duration timeout = const Duration(milliseconds: 1500)}) async {
    if (candidates.isEmpty) return null;
    final completer = Completer<String?>();
    int remaining = candidates.length;

    for (final url in candidates) {
      final effectiveTimeout = url.startsWith('https://') ? const Duration(milliseconds: 3500) : timeout;
      _cekServer(url, timeout: effectiveTimeout).then((hit) {
        if (hit != null && !completer.isCompleted) {
          completer.complete(hit);
        } else {
          remaining--;
          if (remaining == 0 && !completer.isCompleted) {
            completer.complete(null);
          }
        }
      });
    }
    return completer.future;
  }

  /// Otomatis mendeteksi IP laptop yang menjalankan Docker di port 8000
  static Future<void> initBaseUrl({bool forceScan = false}) async {
    // Jika URL sudah terverifikasi aktif dan bukan forceScan, langsung jalan instan (0 ms)
    if (!forceScan && _hasVerifiedUrl) {
      return;
    }
    if (_isDiscovering && _discoveryFuture != null) {
      return _discoveryFuture;
    }
    _isDiscovering = true;
    _discoveryFuture = _jalankanAutoDiscovery(forceScan: forceScan);
    try {
      await _discoveryFuture;
    } finally {
      _isDiscovering = false;
    }
  }

  static Future<void> _jalankanAutoDiscovery({bool forceScan = false}) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? savedLang = prefs.getString('bahasa_aplikasi');
    if (savedLang != null && ['IND', 'ENG', 'ARB'].contains(savedLang)) {
      langNotifier.value = savedLang;
    }
    String? savedUrl = prefs.getString('saved_base_url');

    // Selalu pastikan data lokal sudah dimuat ke RAM agar aplikasi siap instan
    if (ramTugas.isEmpty) {
      await muatCacheLokal();
    }

    // 1. Cek kandidat utama dengan sistem Race (begitu 1 aktif dalam ~20ms, langsung lanjut tanpa tunggu timeout!)
    final List<String> fastCandidates = <String>{
      'http://127.0.0.1:8000/api', // USB ADB (Port 8000) - Prioritas #1!
      'https://childish-demeanor-sustained.ngrok-free.dev/api', // Ngrok Tunnel Permanen!
      'http://172.16.3.248:8000/api', // Wi-Fi Laptop saat ini
      if (savedUrl != null && savedUrl.isNotEmpty) savedUrl.replaceAll(' ', '').trim(),
      baseUrl.replaceAll(' ', '').trim(),
      'http://192.168.1.20:8000/api',
      'http://192.168.110.127:8000/api',
      'http://10.0.2.2:8000/api',
      'http://127.0.0.1:8080/api',
      'http://172.16.3.248:8080/api',
      'http://192.168.110.127:8080/api',
    }.toList();

    final String? fastHit = await _raceCandidates(
      fastCandidates,
      timeout: const Duration(milliseconds: 1500),
    );

    if (fastHit != null) {
      baseUrl = fastHit;
      _hasVerifiedUrl = true;
      await prefs.setString('saved_base_url', fastHit);
      debugPrint('Server TugasPintar ditemukan instan: $baseUrl');
      return;
    }

    // 2. Jika tidak ada yang merespons cepat, coba kandidat subnet terbatas (hindari banjir socket)
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );

      final Set<String> prefixes = {};
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4) {
            prefixes.add('${parts[0]}.${parts[1]}.${parts[2]}');
          }
        }
      }
      prefixes.add('192.168.110');
      prefixes.add('192.168.1');

      final List<String> targetedUrls = [];
      // Hanya cek host IP yang paling sering digunakan laptop (.1, .20, .100, .101, .127)
      for (final prefix in prefixes) {
        for (final hostNum in [1, 20, 100, 101, 127]) {
          targetedUrls.add('http://$prefix.$hostNum:8000/api');
          targetedUrls.add('http://$prefix.$hostNum:8080/api');
        }
      }

      final String? targetedHit = await _raceCandidates(
        targetedUrls,
        timeout: const Duration(milliseconds: 500),
      );
      if (targetedHit != null) {
        baseUrl = targetedHit;
        _hasVerifiedUrl = true;
        await prefs.setString('saved_base_url', targetedHit);
        debugPrint('Server TugasPintar ditemukan via targeted scan: $baseUrl');
        return;
      }
    } catch (e) {
      debugPrint('Targeted scan gagal: $e');
    }
  }

  /// Kirim request ke server dengan timeout yang aman untuk Ngrok & jaringan seluler
  static Future<http.Response> sendWithRetry(
    Future<http.Response> Function(String base) send, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    await initBaseUrl();
    try {
      final effectiveTimeout = baseUrl.startsWith('https://') && timeout.inSeconds < 8
          ? const Duration(seconds: 10)
          : timeout;
      return await send(baseUrl).timeout(effectiveTimeout);
    } catch (_) {
      rethrow;
    }
  }

  // Fungsi Login
  static Future<bool> login(String email, String password) async {
    await initBaseUrl();
    final String cleanEmail = email.trim().toLowerCase();
    final String cleanUrl = baseUrl.replaceAll(' ', '').trim();
    try {
      http.Response response;
      try {
        response = await http
            .post(
              Uri.parse('$cleanUrl/login'),
              headers: getHeaders(null, isJson: true),
              body: jsonEncode({
                'email': cleanEmail,
                'password': password,
              }),
            )
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        // Jika gagal konek, scan ulang otomatis lalu coba sekali lagi
        await initBaseUrl(forceScan: true);
        final String retryUrl = baseUrl.replaceAll(' ', '').trim();
        response = await http
            .post(
              Uri.parse('$retryUrl/login'),
              headers: getHeaders(null, isJson: true),
              body: jsonEncode({
                'email': cleanEmail,
                'password': password,
              }),
            )
            .timeout(const Duration(seconds: 12));
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('token', data['access_token']);
        if (data['data'] != null) {
          final user = data['data'];
          if (user['name'] != null) {
            await prefs.setString('user_name', user['name'].toString());
          }
          if (user['email'] != null) {
            await prefs.setString('user_email', user['email'].toString());
          }
        }
        return true;
      } else {
        return false;
      }
    } catch (e) {
      debugPrint('Error Login: $e');
      return false;
    }
  }
}