package com.shiji.trace.experience

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * 把「闹钟类提醒」直接交给系统的闹钟服务。
 *
 * 用 setAlarmClock 的好处：
 * 1. Doze / 省电模式下不会被推迟（系统按「闹钟」对待）；
 * 2. 到点那一刻系统会允许我们拉起界面，这是普通通知做不到的；
 * 3. 状态栏会出现闹钟图标，用户能看见「下一个闹钟」。
 */
object AlarmScheduler {
    private fun pendingIntent(context: Context, id: Int, extras: Map<String, String>): PendingIntent {
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            putExtra("id", id)
            extras.forEach { (k, v) -> putExtra(k, v) }
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        return PendingIntent.getBroadcast(context, id, intent, flags)
    }

    fun schedule(context: Context, id: Int, atMillis: Long, title: String, body: String, managed: Boolean = false) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val extras = mapOf("title" to title, "body" to body)
        val operation = pendingIntent(context, id, extras)

        // 「显示闹钟」点击后打开应用自身，这是 AlarmClockInfo 的要求。
        val showIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        var showFlags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            showFlags = showFlags or PendingIntent.FLAG_IMMUTABLE
        }
        val show = PendingIntent.getActivity(context, id, showIntent, showFlags)

        try {
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(atMillis, show), operation)
        } catch (error: SecurityException) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, operation)
        }
        if (managed) remember(context, "alarms", id)
    }

    /** 普通提醒：同样用「闹钟级」唤醒，但到点只投递一条普通通知。 */
    fun scheduleReminder(context: Context, id: Int, atMillis: Long, title: String, body: String, managed: Boolean = false) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val requestCode = id + 200000 // 与闹钟的 requestCode 分开，互不覆盖
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            putExtra("id", id)
            putExtra("title", title)
            putExtra("body", body)
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        val operation = PendingIntent.getBroadcast(context, requestCode, intent, flags)

        val showIntent = Intent(context, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        var showFlags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            showFlags = showFlags or PendingIntent.FLAG_IMMUTABLE
        }
        val show = PendingIntent.getActivity(context, requestCode, showIntent, showFlags)

        ReminderReceiver.ensureChannel(context)
        try {
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(atMillis, show), operation)
        } catch (error: SecurityException) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, operation)
        }
        if (managed) remember(context, "reminders", id)
    }

    fun cancelReminder(context: Context, id: Int) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, ReminderReceiver::class.java)
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        val operation = PendingIntent.getBroadcast(context, id + 200000, intent, flags)
        manager.cancel(operation)
        forget(context, "reminders", id)
    }

    fun cancel(context: Context, id: Int) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        manager.cancel(pendingIntent(context, id, emptyMap()))
        forget(context, "alarms", id)
    }
    private const val LEDGER = "trace_managed_alerts_v1"

    private fun ids(context: Context, kind: String): Set<String> =
        context.getSharedPreferences(LEDGER, Context.MODE_PRIVATE)
            .getStringSet(kind, emptySet())?.toSet() ?: emptySet()

    private fun remember(context: Context, kind: String, id: Int) {
        val next = ids(context, kind).toMutableSet().apply { add(id.toString()) }
        context.getSharedPreferences(LEDGER, Context.MODE_PRIVATE).edit()
            .putStringSet(kind, next).apply()
    }

    private fun forget(context: Context, kind: String, id: Int) {
        val next = ids(context, kind).toMutableSet().apply { remove(id.toString()) }
        context.getSharedPreferences(LEDGER, Context.MODE_PRIVATE).edit()
            .putStringSet(kind, next).apply()
    }

    /** Also clears pre-upgrade schedules whose IDs are still present in user data. */
    fun cancelManaged(context: Context, knownIds: List<Int>) {
        val prefs = context.getSharedPreferences(LEDGER, Context.MODE_PRIVATE)
        val legacy = if (prefs.getBoolean("legacyMigrated", false)) emptyList() else knownIds
        val alarms = ids(context, "alarms").mapNotNull { it.toIntOrNull() }.toSet() + legacy
        val reminders = ids(context, "reminders").mapNotNull { it.toIntOrNull() }.toSet() + legacy
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (id in alarms) manager.cancel(pendingIntent(context, id, emptyMap()))
        for (id in reminders) {
            val intent = Intent(context, ReminderReceiver::class.java)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            manager.cancel(PendingIntent.getBroadcast(context, id + 200000, intent, flags))
        }
        prefs.edit().putStringSet("alarms", emptySet()).putStringSet("reminders", emptySet())
            .putBoolean("legacyMigrated", true).apply()
    }

}
