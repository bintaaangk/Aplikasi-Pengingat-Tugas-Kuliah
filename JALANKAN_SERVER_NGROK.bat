@echo off
title TugasPintar Server (Ngrok Online - Tanpa Docker)
color 0a
echo =======================================================================
echo          TUGASPINTAR - SERVER ONLINE DENGAN NGROK
echo      (Bisa Diakses HP dari Mana Saja, Bebas Wi-Fi & Kuota HP)
echo =======================================================================
echo.
echo [*] Mode: PHP Native XAMPP + Ngrok Tunnel (Ringan, Tanpa Docker!)
echo.

:: Pastikan PHP XAMPP selalu terdeteksi
set "PATH=C:\xampp\php;%PATH%"

:: 0. Tutup ngrok atau server lama jika masih nyangkut agar tidak bentrok (ERR_NGROK_334)
taskkill /f /im ngrok.exe >nul 2>&1
taskkill /f /im php.exe >nul 2>&1

:: 1. Pasang Tunnel ADB USB jaga-jaga jika HP sedang dicolok kabel
echo [*] Memeriksa koneksi USB Android (ADB)...
adb reverse tcp:8000 tcp:8000 >nul 2>&1
if %errorlevel% equ 0 (
    echo     [OK] Kabel USB terdeteksi aktif!
) else (
    echo     [INFO] Kabel USB tidak terdeteksi, koneksi via Ngrok Online.
)
echo.

:: 2. Masuk ke folder backend dan jalankan PHP Server di jendela terpisah
echo [*] Menyalakan Backend Laravel di Port 8000...
cd /d "%~dp0tugaspintar-backend"
start "TugasPintar Backend Engine" /min cmd /c "php artisan serve --host=0.0.0.0 --port=8000"

:: Tunggu 2 detik agar server siap
timeout /t 2 /nobreak >nul

echo.
echo =======================================================================
echo [*] Menjalankan Ngrok Tunnel Publik...
echo.
echo CARA PAKAI DI HP:
echo 1. Lihat baris "Forwarding" di bawah ini yang ada tulisan https://...
echo    (Contoh: https://xxxx-xxxx.ngrok-free.app)
echo 2. Buka aplikasi TugasPintar di HP
echo 3. Di pojok kanan atas layar Login/Profil, klik ikon Server / DNS
echo 4. Masukkan link https://... tersebut, lalu klik SIMPAN!
echo 5. HP kamu langsung terhubung ke server laptop dari mana saja!
echo =======================================================================
echo.

ngrok http 8000
pause
