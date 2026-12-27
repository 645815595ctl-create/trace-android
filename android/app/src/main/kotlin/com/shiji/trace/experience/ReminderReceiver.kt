package com.shiji.trace.experience

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/** 用 Android 系统通知渠道投递，不另起界面或绕过静音设置。 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!intent.hasExtra("id") || !NotificationManagerCompat.from(context).areNotificationsEnabled()) return
        val id = intent.getIntExtra("id", 0)
        val title = intent.getStringExtra("title") ?: "时迹"
        val body = intent.getStringExtra("body") ?: ""
        postReminder(context, id, title, body)
    }

    companion object {
        /** 普通提醒的独立渠道：重要级 HIGH（横幅）、系统提示音、锁屏可见。 */
        const val CHANNEL_ID = "trace_remind_normal_v6"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(CHANNEL_ID) != null) return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "日程提醒",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "到点在屏幕顶部弹出横幅并播放提示音，锁屏显示遵从系统设置"
                enableLights(true)
                lightColor = Color.parseColor("#B5603C")
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 240, 160, 240)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
                setShowBadge(true)
            }
            manager.createNotificationChannel(channel)
        }

        /** 投递一条普通提醒通知（到点时用，界面上「测试通知」也走这里，保证一致）。 */
        fun postReminder(context: Context, id: Int, title: String, body: String) {
            ensureChannel(context)

            val open = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                flags = flags or PendingIntent.FLAG_IMMUTABLE
            }
            val pending = PendingIntent.getActivity(context, id, open, flags)

            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.trace_notification)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                // 只做提醒：不常驻、不抢屏幕、点开即消失。
                .setOngoing(false)
                .setAutoCancel(true)
                .setOnlyAlertOnce(false)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setContentIntent(pending)
                .build()

            try {
                NotificationManagerCompat.from(context).notify(id, notification)
            } catch (_: SecurityException) {
                // 未授权 POST_NOTIFICATIONS 时静默失败，界面会提示去开启。
            }
        }
    }
}
