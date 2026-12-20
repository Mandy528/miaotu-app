package com.miaotu.miaotu

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 开机与系统改时间 / 切时区：闹钟会被系统清掉或本地时间点改变，
 * 这里按缓存的设置重排下一条（SPEC M5 2.5、AC-12）。
 */
class ReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> DailyReminder.rescheduleFromCache(context)
        }
    }
}
