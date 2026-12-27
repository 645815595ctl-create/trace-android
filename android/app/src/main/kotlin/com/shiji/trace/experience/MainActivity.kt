package com.shiji.trace.experience

import android.Manifest
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import android.app.AlarmManager
import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var paperPool: android.media.SoundPool? = null
    private var paperSound = 0

    private fun tearPaper() {
        window.decorView.performHapticFeedback(android.view.HapticFeedbackConstants.CLOCK_TICK)
        val audio = getSystemService(android.media.AudioManager::class.java)
        val notifications = getSystemService(NotificationManager::class.java)
        if (audio.ringerMode == android.media.AudioManager.RINGER_MODE_NORMAL &&
            notifications.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL &&
            Settings.System.getInt(contentResolver, Settings.System.SOUND_EFFECTS_ENABLED, 1) == 1) {
            paperPool?.play(paperSound, 0.6f, 0.6f, 0, 0, 1f)
        }
    }

    private var calendarResult: MethodChannel.Result? = null
    private val calendarPermissionRequest = 4209
    private val channelName = "com.shiji.trace.experience/diagnostics"
    private var ringtone: Ringtone? = null
    private var vibrator: Vibrator? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        paperPool = android.media.SoundPool.Builder().setMaxStreams(1)
            .setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .build().also { paperSound = it.load(this, R.raw.paper_rip, 1) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.shiji.trace.experience/calendar")
            .setMethodCallHandler { call, result ->
                if (call.method != "readVisibleEvents") {
                    result.notImplemented()
                } else if (calendarResult != null) {
                    result.error("busy", "日历导入正在进行", null)
                } else {
                    calendarResult = result
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CALENDAR)
                        == PackageManager.PERMISSION_GRANTED) readCalendarEvents()
                    else ActivityCompat.requestPermissions(this,
                        arrayOf(Manifest.permission.READ_CALENDAR), calendarPermissionRequest)
                }
            }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "tearPaper" -> { tearPaper(); result.success(null) }
                    "snapshot" -> result.success(diagnostics())
                    "openNotificationSettings" -> {
                        open(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        result.success(true)
                    }
                    "openExactAlarmSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            open(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM)
                        }
                        result.success(true)
                    }
                    "openFullScreenIntentSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            open(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                        }
                        result.success(true)
                    }
                    "openBatterySettings" -> {
                        open(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        result.success(true)
                    }
                    "openAppSettings" -> {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.fromParts("package", packageName, null)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "openChannelSettings" -> {
                        val channelId = call.argument<String>("channelId") ?: "trace_remind_normal"
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                data = Uri.fromParts("package", packageName, null)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                        }
                        try {
                            startActivity(intent)
                        } catch (_: Exception) {
                            open(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        }
                        result.success(true)
                    }
                    "ringStart" -> {
                        val sound = call.argument<Boolean>("sound") ?: true
                        startRinging(sound)
                        result.success(true)
                    }
                    "ringStop" -> {
                        stopRinging()
                        result.success(true)
                    }
                    "scheduleNotification" -> {
                        val id = call.argument<Int>("id") ?: 0
                        val at = call.argument<Long>("at") ?: 0L
                        val title = call.argument<String>("title") ?: "时迹"
                        val body = call.argument<String>("body") ?: ""
                        if (at > 0L) {
                            AlarmScheduler.scheduleReminder(applicationContext, id, at, title, body, call.argument<Boolean>("managed") ?: false)
                        }
                        result.success(true)
                    }
                    "cancelManagedAlerts" -> {
                        val ids = call.argument<List<Int>>("knownIds") ?: emptyList()
                        AlarmScheduler.cancelManaged(applicationContext, ids)
                        result.success(true)
                    }
                    "cancelNotification" -> {
                        val id = call.argument<Int>("id") ?: 0
                        AlarmScheduler.cancelReminder(applicationContext, id)
                        result.success(true)
                    }
                    "channelInfo" -> {
                        val channelId = call.argument<String>("channelId") ?: ReminderReceiver.CHANNEL_ID
                        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                        val info = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                            manager.getNotificationChannel(channelId)
                        } else {
                            null
                        }
                        val map = HashMap<String, Any?>()
                        map["exists"] = info != null
                        map["importance"] = info?.importance ?: -1
                        map["sound"] = info?.sound != null
                        map["vibration"] = info?.shouldVibrate() ?: false
                        map["blocked"] = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                            info?.importance == android.app.NotificationManager.IMPORTANCE_NONE
                        } else {
                            false
                        }
                        result.success(map)
                    }
                    "postNotificationNow" -> {
                        val id = call.argument<Int>("id") ?: 880001
                        val title = call.argument<String>("title") ?: "时迹"
                        val body = call.argument<String>("body") ?: ""
                        ReminderReceiver.postReminder(applicationContext, id, title, body)
                        result.success(true)
                    }
                    "scheduleAlarm" -> {
                        val id = call.argument<Int>("id") ?: 0
                        val at = call.argument<Long>("at") ?: 0L
                        val title = call.argument<String>("title") ?: "时迹"
                        val body = call.argument<String>("body") ?: ""
                        if (at > 0L) {
                            AlarmScheduler.schedule(applicationContext, id, at, title, body, call.argument<Boolean>("managed") ?: false)
                        }
                        result.success(true)
                    }
                    "cancelAlarm" -> {
                        val id = call.argument<Int>("id") ?: 0
                        AlarmScheduler.cancel(applicationContext, id)
                        result.success(true)
                    }
                    "dismissAlarmOccurrence" -> {
                        val id = call.argument<Int>("id")
                        val token = call.argument<String>("token")
                        if (id != null && token != null) {
                            AlarmOccurrence.dismiss(this, id, token)
                            if (pendingAlarm?.get("token") == token) pendingAlarm = null
                        }
                        result.success(null)
                    }
                    "takePendingAlarm" -> {
                        dartReady = true
                        val payload = pendingAlarm
                        pendingAlarm = null
                        result.success(payload)
                    }
                    "canDrawOverlays" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            Settings.canDrawOverlays(this)
                        } else {
                            true
                        }
                        result.success(allowed)
                    }
                    "openOverlaySettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.fromParts("package", packageName, null),
                            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                            try {
                                startActivity(intent)
                            } catch (_: Exception) {
                                open(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            }
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun readCalendarEvents() {
        val result = calendarResult ?: return
        calendarResult = null
        Thread {
            try {
                val events = SystemCalendarReader.read(applicationContext)
                runOnUiThread { result.success(events) }
            } catch (error: Exception) {
                runOnUiThread { result.error("calendar_read_failed", "无法读取系统日历", null) }
            }
        }.start()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == calendarPermissionRequest) {
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) readCalendarEvents()
            else {
                calendarResult?.error("calendar_permission_denied", "未授予日历读取权限，已有记录不受影响", null)
                calendarResult = null
            }
        }
    }

    private var dartReady = false
    private var pendingAlarm: Map<String, Any?>? = null
    private var alarmConsumedOnCreate = false

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        // onCreate 时如果 intent 带闹钟标记，说明是被 AlarmReceiver 拉起的，
        // 但此时 Flutter 引擎还没就绪，所以只消费 intent（防止重复读取）不立即响铃，
        // 等 Dart 侧调用 takePendingAlarm 时再交给它。
        if (consumeAlarmIntent(intent)) {
            alarmConsumedOnCreate = true
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // onNewIntent 才是真正的「闹钟到点时用户点通知/系统全屏拉起」，
        // 此时 Activity 已经活着，Flutter 引擎就绪，可以立即通知 Dart 侧弹全屏。
        if (consumeAlarmIntent(intent) && dartReady) {
            channel?.invokeMethod("alarmFromNative", pendingAlarm)
            pendingAlarm = null
        }
    }

    /// 闹钟到点时 AlarmReceiver 会带着 title/body 把我们拉起来。
    private fun consumeAlarmIntent(intent: Intent?): Boolean {
        if (intent?.getBooleanExtra("trace_alarm", false) != true) return false
        // 只有「刚刚响的」闹钟才算数：任务被系统/桌面重新拉起时，baseIntent 里
        // 可能还留着几天前的闹钟标记，那种情况绝不能一打开 App 就响铃。
        val at = intent.getLongExtra("trace_alarm_at", 0L)
        val fresh = at > 0L && System.currentTimeMillis() - at in 0L until 120_000L
        val token = intent.getStringExtra("trace_alarm_token")
        val id = intent.getIntExtra("trace_alarm_id", 0)
        if (!fresh || token == null || !AlarmOccurrence.active(this, id, token)) {
            intent.removeExtra("trace_alarm")
            intent.removeExtra("trace_alarm_title")
            intent.removeExtra("trace_alarm_body")
            intent.removeExtra("trace_alarm_at")
            return false
        }
        pendingAlarm = mapOf(
            "id" to id,
            "token" to token,
            "title" to intent.getStringExtra("trace_alarm_title"),
            "body" to intent.getStringExtra("trace_alarm_body"),
        )
        // 用完就抹掉痕迹：否则这个 Activity 下次被重新创建时会再读一遍，看起来像「一打开就闹钟」。
        intent.removeExtra("trace_alarm")
        intent.removeExtra("trace_alarm_title")
        intent.removeExtra("trace_alarm_body")
        intent.removeExtra("trace_alarm_at")
        // 把任务里的 baseIntent 换成干净的一条，避免下次从最近任务恢复时又读到。
        setIntent(Intent(this, MainActivity::class.java))
        return true
    }

    /// 全屏闹钟响铃：走闹钟音量通道循环播放，配合持续振动。
    private fun startRinging(sound: Boolean) {
        stopRinging()
        if (sound) {
            try {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                ringtone = RingtoneManager.getRingtone(applicationContext, uri)?.apply {
                    audioAttributes = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        isLooping = true
                    }
                    play()
                }
            } catch (_: Exception) {
            }
        }
        try {
            vibrator = (getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator)?.apply {
                val pattern = longArrayOf(0, 700, 500, 700, 900)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrate(VibrationEffect.createWaveform(pattern, 0))
                } else {
                    @Suppress("DEPRECATION")
                    vibrate(pattern, 0)
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun stopRinging() {
        try {
            ringtone?.stop()
        } catch (_: Exception) {
        }
        ringtone = null
        try {
            vibrator?.cancel()
        } catch (_: Exception) {
        }
        vibrator = null
    }

    override fun onDestroy() {
        stopRinging()
        paperPool?.release()
        super.onDestroy()
    }

    /// 通知能不能按时到，取决于三件事：通知开关、精确闹钟、电池优化白名单。
    private fun diagnostics(): Map<String, Any?> {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val exactAlarms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager?.canScheduleExactAlarms() ?: false
        } else {
            true
        }
        val ignoringBattery = powerManager?.isIgnoringBatteryOptimizations(packageName) ?: false
        val notifications = alarmManager != null // 由 Dart 侧另行读取通知权限
        return mapOf(
            "sdkInt" to Build.VERSION.SDK_INT,
            "exactAlarms" to exactAlarms,
            "ignoringBatteryOptimizations" to ignoringBattery,
            "vendor" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "hasAlarmManager" to notifications,
            "canDrawOverlays" to (
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    Settings.canDrawOverlays(this)
                } else {
                    true
                }
                ),
            // Android 14 起，全屏意图（闹钟全屏）需要用户单独授权，否则会退化成横幅。
            "canUseFullScreenIntent" to (
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    val nm = getSystemService(NotificationManager::class.java)
                    nm?.canUseFullScreenIntent() ?: false
                } else {
                    true
                }
                ),
        )
    }

    private fun open(action: String) {
        val intent = Intent(action).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (action == Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM ||
            action == Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT ||
            action == Settings.ACTION_APP_NOTIFICATION_SETTINGS
        ) {
            intent.data = Uri.fromParts("package", packageName, null)
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", packageName, null)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
            )
        }
    }
}
