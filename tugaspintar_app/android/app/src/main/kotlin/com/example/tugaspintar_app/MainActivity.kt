package com.example.tugaspintar_app

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.speech.RecognizerIntent
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.tugaspintar_app/alarm"
    private val REQ_PICK_RINGTONE = 201
    private val REQ_PICK_MP3 = 202
    private val REQ_SPEECH_TO_TEXT = 203
    private var pendingPickerResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                101
                            )
                        }
                    }
                    result.success(true)
                }
                "showNotification" -> {
                    val id = call.argument<Int>("id") ?: 1001
                    val title = call.argument<String>("title") ?: "🔔 Pengingat Tugas Kuliah!"
                    val body = call.argument<String>("body") ?: "Waktunya mengerjakan tugas!"
                    val soundType = call.argument<String>("soundType") ?: "Default/kring"
                    val customUri = call.argument<String>("customUri")
                    val playSound = call.argument<Boolean>("playSound") ?: true

                    AlarmReceiver.showNotificationNow(applicationContext, id, title, body, soundType, customUri, playSound)
                    result.success(true)
                }
                "playAlarmSound" -> {
                    val soundType = call.argument<String>("soundType") ?: "Default/kring"
                    val customUri = call.argument<String>("customUri")
                    val durationMs = (call.argument<Int>("durationMs") ?: 6000).toLong()
                    AlarmReceiver.playSoundAndVibrate(applicationContext, soundType, customUri, durationMs)
                    result.success(true)
                }
                "stopAlarmSound" -> {
                    AlarmReceiver.stopSound()
                    result.success(true)
                }
                "pickSystemRingtone" -> {
                    pendingPickerResult = result
                    try {
                        val currentUriStr = call.argument<String>("currentUri")
                        val existingUri = if (!currentUriStr.isNullOrBlank()) {
                            Uri.parse(currentUriStr)
                        } else {
                            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                        }
                        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                            putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM or RingtoneManager.TYPE_RINGTONE or RingtoneManager.TYPE_NOTIFICATION)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Pilih Nada Alarm HP")
                            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                            putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, existingUri)
                        }
                        startActivityForResult(intent, REQ_PICK_RINGTONE)
                    } catch (e: Exception) {
                        pendingPickerResult = null
                        result.error("PICK_ERROR", e.message, null)
                    }
                }
                "pickMp3File" -> {
                    pendingPickerResult = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "audio/*"
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                        }
                        startActivityForResult(intent, REQ_PICK_MP3)
                    } catch (e: Exception) {
                        pendingPickerResult = null
                        result.error("PICK_MP3_ERROR", e.message, null)
                    }
                }
                "startVoiceInput" -> {
                    pendingPickerResult?.let {
                        try { it.success(null) } catch (_: Exception) {}
                    }
                    pendingPickerResult = result
                    try {
                        val locale = call.argument<String>("locale") ?: "id-ID"
                        val prompt = call.argument<String>("prompt")
                            ?: "Ucapkan bagian tugasmu (bisa jeda & lanjut bicara lagi)..."
                        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, locale)
                            putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
                            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
                        }
                        if (intent.resolveActivity(packageManager) != null) {
                            startActivityForResult(intent, REQ_SPEECH_TO_TEXT)
                        } else {
                            pendingPickerResult = null
                            result.success(null)
                        }
                    } catch (e: Exception) {
                        pendingPickerResult = null
                        result.success(null)
                    }
                }
                "scheduleAlarm" -> {
                    val id = call.argument<Int>("id") ?: 1001
                    val triggerAtMillis = call.argument<Long>("triggerAtMillis") ?: 0L
                    val title = call.argument<String>("title") ?: "🔔 Pengingat Tugas Kuliah!"
                    val body = call.argument<String>("body") ?: "Jangan lupa kerjakan tugasmu!"
                    val soundType = call.argument<String>("soundType") ?: "Default/kring"
                    val customUri = call.argument<String>("customUri")

                    if (triggerAtMillis > System.currentTimeMillis()) {
                        scheduleNativeAlarm(id, triggerAtMillis, title, body, soundType, customUri)
                    }
                    result.success(true)
                }
                "cancelAlarm" -> {
                    val id = call.argument<Int>("id") ?: 1001
                    cancelNativeAlarm(id)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val callback = pendingPickerResult ?: return

        if (requestCode == REQ_PICK_RINGTONE) {
            pendingPickerResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
                }
                if (uri != null) {
                    val ringtone = RingtoneManager.getRingtone(this, uri)
                    val title = ringtone?.getTitle(this) ?: "Nada Bawaan HP"
                    callback.success(mapOf("uri" to uri.toString(), "name" to "📱 $title"))
                } else {
                    callback.success(null)
                }
            } else {
                callback.success(null)
            }
        } else if (requestCode == REQ_PICK_MP3) {
            pendingPickerResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val uri: Uri? = data.data
                if (uri != null) {
                    try {
                        contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                        )
                    } catch (_: Exception) {}
                    val fileName = getFileNameFromUri(uri) ?: "File Audio MP3"
                    callback.success(mapOf("uri" to uri.toString(), "name" to "🎵 $fileName"))
                } else {
                    callback.success(null)
                }
            } else {
                callback.success(null)
            }
        } else if (requestCode == REQ_SPEECH_TO_TEXT) {
            pendingPickerResult = null
            if (resultCode == Activity.RESULT_OK && data != null) {
                val matches = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                val spokenText = matches?.firstOrNull() ?: ""
                callback.success(spokenText)
            } else {
                callback.success(null)
            }
        }
    }

    private fun getFileNameFromUri(uri: Uri): String? {
        var name: String? = null
        val cursor: Cursor? = contentResolver.query(uri, null, null, null, null)
        cursor?.use {
            if (it.moveToFirst()) {
                val index = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) {
                    name = it.getString(index)
                }
            }
        }
        return name ?: uri.lastPathSegment
    }

    private fun scheduleNativeAlarm(
        id: Int,
        triggerAtMillis: Long,
        title: String,
        body: String,
        soundType: String,
        customUri: String?
    ) {
        try {
            val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(applicationContext, AlarmReceiver::class.java).apply {
                putExtra("id", id)
                putExtra("title", title)
                putExtra("body", body)
                putExtra("soundType", soundType)
                putExtra("customUri", customUri)
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pendingIntent = PendingIntent.getBroadcast(applicationContext, id, intent, flags)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
                } else {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            } else {
                alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            }
        } catch (_: Exception) {}
    }

    private fun cancelNativeAlarm(id: Int) {
        try {
            val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(applicationContext, AlarmReceiver::class.java)
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pendingIntent = PendingIntent.getBroadcast(applicationContext, id, intent, flags)
            alarmManager.cancel(pendingIntent)
        } catch (_: Exception) {}
    }
}
