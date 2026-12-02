import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'services/auth_service.dart';
import 'services/alarm_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Cek sesi login yang tersimpan agar pengguna yang sudah login tidak perlu login ulang
  final prefs = await SharedPreferences.getInstance();
  final String savedToken = (prefs.getString('token') ?? '').trim();
  final bool isLoggedIn = savedToken.isNotEmpty;

  // Pulihkan tema & bahasa aplikasi yang terakhir disimpan
  final bool? savedDark = prefs.getBool('is_dark_mode');
  if (savedDark != null) {
    AuthService.isDarkNotifier.value = savedDark;
  }
  final String? savedLang = prefs.getString('bahasa_aplikasi');
  if (savedLang != null && savedLang.isNotEmpty) {
    AuthService.langNotifier.value = savedLang;
  }

  // Otomatis cari IP server di background saat aplikasi mulai dibuka
  AuthService.initBaseUrl();
  // Inisialisasi sistem alarm & notifikasi pengingat tugas
  AlarmService.init();
  runApp(MyApp(isLoggedIn: isLoggedIn));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  const MyApp({super.key, this.isLoggedIn = false});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.appListenables,
      builder: (context, _) {
        final isDark = AuthService.isDarkMode;
        return MaterialApp(
          navigatorKey: AlarmService.navigatorKey,
          debugShowCheckedModeBanner: false,
          title: 'TugasPintar',
          builder: (context, child) {
            return Directionality(
              textDirection: AuthService.lang == 'ARB' ? TextDirection.rtl : TextDirection.ltr,
              child: child ?? const SizedBox.shrink(),
            );
          },
          theme: ThemeData(
            brightness: isDark ? Brightness.dark : Brightness.light,
            primarySwatch: Colors.blue,
            scaffoldBackgroundColor: AuthService.bgColor,
          ),
          home: isLoggedIn ? const DashboardScreen() : const LoginScreen(),
        );
      },
    );
  }
}