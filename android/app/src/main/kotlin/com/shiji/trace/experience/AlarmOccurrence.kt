package com.shiji.trace.experience

import android.app.NotificationManager
import android.content.Context
import java.util.UUID

/** The receiver and activity both call these methods on the main thread. */
internal object AlarmOccurrence {
    private fun prefs(context: Context) =
        context.getSharedPreferences(AlarmReceiver.CHANNEL_ID, Context.MODE_PRIVATE)

    fun begin(context: Context, id: Int): String {
        val token = UUID.randomUUID().toString()
        prefs(context).edit().putString(id.toString(), token).apply()
        return token
    }

    fun active(context: Context, id: Int, token: String): Boolean =
        prefs(context).getString(id.toString(), null) == token

    fun dismiss(context: Context, id: Int, token: String) {
        if (!active(context, id, token)) return
        prefs(context).edit().remove(id.toString()).apply()
        context.getSystemService(NotificationManager::class.java)
            .cancel(AlarmReceiver.CHANNEL_ID, id)
    }
}
