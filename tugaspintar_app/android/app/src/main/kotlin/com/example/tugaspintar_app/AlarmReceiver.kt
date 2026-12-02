package com.example.tugaspintar_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.Ringtone
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

class AlarmReceiver : BroadcastReceiver() {
    companion object {
        const val CHANNEL_ID = "tugaspintar_alarm_channel_v4"
        const val CHANNEL_NAME = "Pengingat Tugas & Alarm Rewel"
        var activeRingtone: Ringtone? = null
        var activeMediaPlayer: MediaPlayer? = null
        var activeToneGen: ToneGenerator? = null
        private val stopHandler = Handler(Looper.getMainLooper())

        fun stopSound() {
            stopHandler.removeCallbacksAndMessages(null)
            try {
                activeMediaPlayer?.let {
                    if (it.isPlaying) it.stop()
                    it.release()
                }
                activeMediaPlayer = null
            } catch (_: Exception) {}
            try {
                activeRingtone?.stop()
                activeRingtone = null
            } catch (_: Exception) {}
            try {
                activeToneGen?.stopTone()
                activeToneGen?.release()
                activeToneGen = null
            } catch (_: Exception) {}
        }

        fun playSoundAndVibrate(
            context: Context,
            soundType: String,
            customUri: String? = null,
            durationMs: Long = 8000L
        ) {
            stopSound()

            // Getar HP
            try {
                val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                    vm.defaultVibrator
                } else {
                    @Suppress("DEPRECATION")
                    context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                }
                val pattern = longArrayOf(0, 500, 250, 500, 250, 700)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(pattern, -1)
                }
            } catch (_: Exception) {}

            // 1. Jika pengguna memilih file MP3 atau Nada Bawaan HP (customUri tersedia)
            if (!customUri.isNullOrBlank()) {
                try {
                    val parsedUri = Uri.parse(customUri)
                    val mp = MediaPlayer()
                    mp.setDataSource(context.applicationContext, parsedUri)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                        mp.setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                                .build()
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        mp.setAudioStreamType(AudioManager.STREAM_ALARM)
                    }
                    mp.isLooping = true
                    mp.prepare()
                    mp.start()
                    activeMediaPlayer = mp

                    stopHandler.postDelayed({
                        stopSound()
                    }, durationMs)
                    return
                } catch (_: Exception) {
                    // Jika gagal memuat URI kustom, lanjutkan ke fallback di bawah
                }
            }

            // 2. Jika menggunakan pilihan preset (Hanya bunyikan 1 audio stream agar tidak bertabrakan)
            try {
                if (soundType == "Digital Beep") {
                    val toneGen = ToneGenerator(AudioManager.STREAM_ALARM, 95)
                    activeToneGen = toneGen
                    toneGen.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, durationMs.toInt())
                    stopHandler.postDelayed({ stopSound() }, durationMs)
                    return
                }

                val uri: Uri = when (soundType) {
                    "Lembut/Chime" -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    "Sirine Rewel" -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                    else -> RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                        ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                }

                val ringtone = RingtoneManager.getRingtone(context.applicationContext, uri)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                    ringtone.audioAttributes = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                }
                ringtone.play()
                activeRingtone = ringtone

                stopHandler.postDelayed({
                    stopSound()
                }, durationMs)
            } catch (_: Exception) {}
        }

        fun showNotificationNow(
            context: Context,
            notificationId: Int,
            title: String,
            body: String,
            soundType: String,
            customUri: String? = null,
            playSound: Boolean = true
        ) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    CHANNEL_NAME,
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Notifikasi pengingat tugas kuliah dan sistem rewel"
                    enableVibration(true)
                    vibrationPattern = longArrayOf(0, 500, 250, 500)
                    // Suara diputar langsung lewat playSoundAndVibrate agar mendukung MP3 & nada kustom
                    setSound(null, null)
                }
                manager.createNotificationChannel(channel)
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val contentIntent = PendingIntent.getActivity(context, notificationId, launchIntent, pendingFlags)

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }

            builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setAutoCancel(true)
                .setContentIntent(contentIntent)

            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                @Suppress("DEPRECATION")
                builder.setPriority(Notification.PRIORITY_MAX)
            }

            manager.notify(notificationId, builder.build())

            if (playSound) {
                playSoundAndVibrate(context, soundType, customUri, 8000L)
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val notificationId = intent.getIntExtra("id", 1001)
        val title = intent.getStringExtra("title") ?: "🔔 Pengingat Tugas Kuliah!"
        val body = intent.getStringExtra("body") ?: "Jangan lupa kerjakan tugas kuliahmu sekarang!"
        val soundType = intent.getStringExtra("soundType") ?: "Default/kring"
        val customUri = intent.getStringExtra("customUri")

        showNotificationNow(context, notificationId, title, body, soundType, customUri, true)
    }
}
