package com.shiji.trace.experience

import android.content.ContentUris
import android.content.Context
import android.provider.CalendarContract
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset

object SystemCalendarReader {
    /** Visible event instances, including expanded recurring events. Never writes calendars. */
    fun read(context: Context): List<Map<String, Any>> {
        val now = System.currentTimeMillis()
        val builder = CalendarContract.Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, now - 30L * 86_400_000)
        ContentUris.appendId(builder, now + 366L * 86_400_000)
        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID, CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN, CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY, CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
        )
        val rows = mutableListOf<Map<String, Any>>()
        context.contentResolver.query(builder.build(), projection,
            "${CalendarContract.Instances.VISIBLE}=1", null, CalendarContract.Instances.BEGIN)?.use { cursor ->
            while (cursor.moveToNext()) {
                val begin = cursor.getLong(2)
                val end = cursor.getLong(3)
                val allDay = cursor.getInt(4) != 0
                val zone = if (allDay) ZoneOffset.UTC else ZoneId.systemDefault()
                fun date(value: Long): String {
                    val local = Instant.ofEpochMilli(value).atZone(zone)
                    return if (allDay) local.toLocalDate().toString() + "T00:00:00"
                        else local.toLocalDateTime().toString()
                }
                rows.add(mapOf(
                    "id" to "${cursor.getLong(0)}:$begin", "title" to (cursor.getString(1) ?: "未命名日程"),
                    "start" to date(begin), "end" to date(end), "allDay" to allDay,
                    "source" to (cursor.getString(5) ?: "系统日历"),
                ))
            }
        }
        return rows
    }
}
