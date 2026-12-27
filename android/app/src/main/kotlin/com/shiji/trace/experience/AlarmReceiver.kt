package com.shiji.trace.experience

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * 闹钟到点的接收器。
 *
 * 这里是「到点直接全屏」的关键：闹钟触发的这一瞬间，进程被拉起，
 * 我们先尝试直接 startActivity（拿到悬浮窗权限时系统会放行），
 * 同时补一条 fullScreenIntent 通知 —— 锁屏/熄屏状态下由系统负责全屏。
 */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!intent.hasExtra("id") || !NotificationManagerCompat.from(context).areNotificationsEnabled()) return
        val alarmId = intent.getIntExtra("id", 0)
        val title = intent.getStringExtra("title") ?: "时迹"
        val body = intent.getStringExtra("body") ?: ""

        val token = AlarmOccurrence.begin(context, alarmId)
        val at = System.currentTimeMillis()
        postAlarmNotification(context, alarmId, title, body, token, at)
        launchApp(context, alarmId, title, body, token, at)
    }

    private fun launchApp(context: Context, alarmId: Int, title: String, body: String, token: String, at: Long) {
        val open = Intent(context, MainActivity::class.java).apply {
            action = "com.shiji.trace.experience.ALARM.$token"
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("trace_alarm", true)
            putExtra("trace_alarm_at", at)
            putExtra("trace_alarm_token", token)
            putExtra("trace_alarm_id", alarmId)
            putExtra("trace_alarm_title", title)
            putExtra("trace_alarm_body", body)
        }
        // 有「在其他应用上层显示」权限时，这里直接把闹钟界面拉到前台；
        // 没有权限也仍然试一次 —— 部分 ROM 允许闹钟类广播启动界面，
        // 真被拦下来的话，上面那条 fullScreenIntent 通知仍会弹出。
        try {
            context.startActivity(open)
        } catch (_: Exception) {
            // 系统拒绝后台启动界面时，交给 fullScreenIntent 通知兜底。
        }
    }

    private fun postAlarmNotification(context: Context, alarmId: Int, title: String, body: String, token: String, at: Long) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "日程闹钟",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "重要日程的全屏闹钟"
                enableLights(true)
                lightColor = Color.parseColor("#B5603C")
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 700, 400, 700, 900)
                setSound(
                    android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_ALARM),
                    android.media.AudioAttributes.Builder()
                        .setUsage(android.media.AudioAttributes.USAGE_ALARM)
                        .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
            }
            manager.createNotificationChannel(channel)
        }

        val open = Intent(context, MainActivity::class.java).apply {
            action = "com.shiji.trace.experience.ALARM.$token"
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("trace_alarm", true)
            putExtra("trace_alarm_at", at)
            putExtra("trace_alarm_token", token)
            putExtra("trace_alarm_id", alarmId)
            putExtra("trace_alarm_title", title)
            putExtra("trace_alarm_body", body)
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        val pending = PendingIntent.getActivity(context, alarmId, open, flags)

        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.trace_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            // 修复启动响铃：让通知点击后自动消失，不再常驻通知栏
            .setOngoing(false)
            .setAutoCancel(true)
            .setFullScreenIntent(pending, true)
            .setContentIntent(pending)
            .build()

        try {
            NotificationManagerCompat.from(context).notify(CHANNEL_ID, alarmId, notification)
        } catch (_: SecurityException) {
            // 未授权 POST_NOTIFICATIONS 时静默失败，界面会提示去开启。
        }
    }

    companion object {
        const val CHANNEL_ID = "trace_alarm_ring"
    }
}
