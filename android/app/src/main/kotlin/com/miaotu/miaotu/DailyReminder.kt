package com.miaotu.miaotu

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.util.Calendar

/**
 * 每日提醒的唯一原生实现（SPEC M5 2.5、4）：
 * 每次状态变化后只排一条单次闹钟，通知 ID 固定一条；不申请精确闹钟特殊权限，
 * 系统限制精确闹钟时退化为不精确闹钟（允许数分钟偏差）。
 */
object DailyReminder {
    const val METHOD_CHANNEL = "miaotu/reminder"
    const val TIME_EVENT_CHANNEL = "miaotu/reminder_events"
    const val ACTION_FIRE = "com.miaotu.miaotu.REMINDER_FIRE"
    const val EXTRA_OPEN_HOME = "miaotu.open_home"
    const val EXTRA_TITLE = "miaotu.title"
    const val EXTRA_BODY = "miaotu.body"

    private const val CACHE = "miaotu_reminder_cache"
    private const val KEY_PENDING_AT = "pending_at"
    private const val KEY_HOUR = "hour"
    private const val KEY_MINUTE = "minute"
    private const val KEY_TITLE = "title"
    private const val KEY_BODY = "body"
    private const val CHANNEL_ID = "daily_reminder"
    private const val NOTIFICATION_ID = 1001
    private const val FIRE_REQUEST = 2001
    private const val OPEN_REQUEST = 2002
    private const val POST_NOTIFICATIONS = "android.permission.POST_NOTIFICATIONS"

    /** 排一条单次通知：先把要发的内容记进缓存，开机与时区变化后据此重排。 */
    fun schedule(context: Context, triggerAt: Long, title: String, body: String) {
        val calendar = Calendar.getInstance().apply { timeInMillis = triggerAt }
        cache(context).edit()
            .putLong(KEY_PENDING_AT, triggerAt)
            .putInt(KEY_HOUR, calendar.get(Calendar.HOUR_OF_DAY))
            .putInt(KEY_MINUTE, calendar.get(Calendar.MINUTE))
            .putString(KEY_TITLE, title)
            .putString(KEY_BODY, body)
            .apply()
        setAlarm(context, triggerAt, title, body)
    }

    /**
     * 只取消「下一条」排期并清掉待发标记，绝不动已经展示在通知栏的通知。
     * 重排、全部完成、关闭提醒的排期路径都走这里。
     */
    fun cancelSchedule(context: Context) {
        cache(context).edit().putLong(KEY_PENDING_AT, 0L).apply()
        alarmManager(context)?.cancel(firePendingIntent(context, null, null))
    }

    /** 清除已送达并停留在通知栏的通知：仅关闭开关或权限被拒时调用。 */
    fun clearNotification(context: Context) {
        notificationManager(context)?.cancel(NOTIFICATION_ID)
    }

    /** 开机、系统改时间或切时区后，按缓存的本地时间点重排下一条。 */
    fun rescheduleFromCache(context: Context) {
        val prefs = cache(context)
        if (prefs.getLong(KEY_PENDING_AT, 0L) <= 0L) {
            return
        }
        val title = prefs.getString(KEY_TITLE, null) ?: return
        val body = prefs.getString(KEY_BODY, null) ?: return
        val next = nextOccurrence(
            prefs.getInt(KEY_HOUR, 20),
            prefs.getInt(KEY_MINUTE, 0),
        )
        if (next <= System.currentTimeMillis()) {
            return
        }
        prefs.edit().putLong(KEY_PENDING_AT, next).apply()
        setAlarm(context, next, title, body)
    }

    /** 通知已经发出：清掉待发标记，避免开机后补发。 */
    fun markFired(context: Context) {
        cache(context).edit().putLong(KEY_PENDING_AT, 0L).apply()
    }

    fun notify(context: Context, title: String, body: String) {
        val manager = notificationManager(context) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "学习提醒",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "每天一次的学习提醒"
                setShowBadge(true)
            }
            manager.createNotificationChannel(channel)
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(openPendingIntent(context))
            .setAutoCancel(true)
            .setWhen(System.currentTimeMillis())
            .build()
        manager.notify(NOTIFICATION_ID, notification)
    }

    /** 点击通知直接进应用首页（SPEC M5 2.3）。 */
    fun openHomeIntent(context: Context): Intent {
        return Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_OPEN_HOME, true)
        }
    }

    /** granted / denied（可再申请）/ blocked（系统层面关闭，无法程序化恢复）。 */
    fun permissionStatus(context: Context): String {
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            context.checkSelfPermission(POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return "denied"
        }
        val manager = notificationManager(context)
        if (manager != null && !manager.areNotificationsEnabled()) {
            return "blocked"
        }
        return "granted"
    }

    fun openSettings(context: Context) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            }
        } else {
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", context.packageName, null),
            )
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { context.startActivity(intent) }
    }

    private fun setAlarm(context: Context, triggerAt: Long, title: String, body: String) {
        val manager = alarmManager(context) ?: return
        val pending = firePendingIntent(context, title, body)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            manager.canScheduleExactAlarms()
        if (exact) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        } else {
            // 系统限制精确闹钟时不额外申请权限，允许数分钟偏差。
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        }
    }

    private fun nextOccurrence(hour: Int, minute: Int): Long {
        val calendar = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (calendar.timeInMillis <= System.currentTimeMillis()) {
            calendar.add(Calendar.DAY_OF_YEAR, 1)
        }
        return calendar.timeInMillis
    }

    private fun firePendingIntent(
        context: Context,
        title: String?,
        body: String?,
    ): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ACTION_FIRE
            if (title != null && body != null) {
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
            }
        }
        return PendingIntent.getBroadcast(context, FIRE_REQUEST, intent, pendingFlags())
    }

    private fun openPendingIntent(context: Context): PendingIntent {
        return PendingIntent.getActivity(
            context,
            OPEN_REQUEST,
            openHomeIntent(context),
            pendingFlags(),
        )
    }

    private fun pendingFlags(): Int {
        return PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    }

    private fun cache(context: Context) = context.getSharedPreferences(
        CACHE,
        Context.MODE_PRIVATE,
    )

    private fun alarmManager(context: Context): AlarmManager? {
        return context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
    }

    private fun notificationManager(context: Context): NotificationManager? {
        return context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
    }
}
