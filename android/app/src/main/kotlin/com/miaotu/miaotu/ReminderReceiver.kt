package com.miaotu.miaotu

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** 闹钟到点：用排期时算好的文案发一条通知，触发时不再回调业务逻辑。 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != DailyReminder.ACTION_FIRE) {
            return
        }
        val title = intent.getStringExtra(DailyReminder.EXTRA_TITLE) ?: return
        val body = intent.getStringExtra(DailyReminder.EXTRA_BODY) ?: return
        DailyReminder.markFired(context)
        DailyReminder.notify(context, title, body)
    }
}
