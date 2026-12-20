package com.miaotu.miaotu

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * 平台通道：把系统网络连接事件（SPEC M4 4）与提醒相关的系统能力
 * （SPEC M5 2.4 / 2.5）转给 Flutter，不引入第三方插件。
 */
class MainActivity : FlutterActivity() {
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var eventSink: EventChannel.EventSink? = null

    private var reminderChannel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var timeSink: EventChannel.EventSink? = null
    private var timeReceiverRegistered = false
    private val timeReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            // 原生侧先按缓存重排（应用不在前台也能排上），再通知 Dart 重排。
            DailyReminder.rescheduleFromCache(applicationContext)
            Handler(Looper.getMainLooper()).post { timeSink?.success("timeChanged") }
        }
    }

    private val connectivity: ConnectivityManager
        get() = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "miaotu/network").setMethodCallHandler { call, result ->
            when (call.method) {
                "current" -> result.success(isOnline())
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "miaotu/network_events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    val callback = object : ConnectivityManager.NetworkCallback() {
                        override fun onAvailable(network: Network) = emitState()
                        override fun onLost(network: Network) = emitState()
                        override fun onCapabilitiesChanged(
                            network: Network,
                            capabilities: NetworkCapabilities,
                        ) = emitState()
                    }
                    networkCallback = callback
                    connectivity.registerDefaultNetworkCallback(callback)
                }

                override fun onCancel(arguments: Any?) {
                    unregister()
                    eventSink = null
                }
            },
        )

        reminderChannel = MethodChannel(messenger, DailyReminder.METHOD_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> {
                        val triggerAt = call.argument<Number>("triggerAt")?.toLong() ?: 0L
                        val title = call.argument<String>("title") ?: "喵途"
                        val body = call.argument<String>("body") ?: ""
                        DailyReminder.schedule(this@MainActivity, triggerAt, title, body)
                        result.success(null)
                    }

                    "cancelSchedule" -> {
                        DailyReminder.cancelSchedule(this@MainActivity)
                        result.success(null)
                    }

                    "clearNotification" -> {
                        DailyReminder.clearNotification(this@MainActivity)
                        result.success(null)
                    }

                    "permissionStatus" -> result.success(
                        DailyReminder.permissionStatus(this@MainActivity),
                    )

                    "requestPermission" -> requestNotificationPermission(result)

                    "openSettings" -> {
                        DailyReminder.openSettings(this@MainActivity)
                        result.success(null)
                    }

                    // 启动时主动取一次「点了通知进来」标记，避免丢事件。
                    "consumeOpenRequest" -> result.success(consumeOpenRequest())

                    else -> result.notImplemented()
                }
            }
        }

        EventChannel(messenger, DailyReminder.TIME_EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    timeSink = events
                    registerTimeReceiver()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterTimeReceiver()
                    timeSink = null
                }
            },
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (consumeOpenRequest()) {
            reminderChannel?.invokeMethod("opened", null)
        }
    }

    /** 读一次点击通知进来的标记并清掉，返回是否来自通知。 */
    private fun consumeOpenRequest(): Boolean {
        val opened = intent?.getBooleanExtra(DailyReminder.EXTRA_OPEN_HOME, false) ?: false
        if (opened) {
            intent?.putExtra(DailyReminder.EXTRA_OPEN_HOME, false)
        }
        return opened
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(DailyReminder.permissionStatus(this))
            return
        }
        if (
            DailyReminder.permissionStatus(this) != "denied" ||
            pendingPermissionResult != null
        ) {
            result.success(DailyReminder.permissionStatus(this))
            return
        }
        pendingPermissionResult = result
        requestPermissions(
            arrayOf("android.permission.POST_NOTIFICATIONS"),
            NOTIFICATION_PERMISSION_REQUEST,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATION_PERMISSION_REQUEST) {
            return
        }
        pendingPermissionResult?.success(DailyReminder.permissionStatus(this))
        pendingPermissionResult = null
    }

    private fun registerTimeReceiver() {
        if (timeReceiverRegistered) {
            return
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(timeReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(timeReceiver, filter)
        }
        timeReceiverRegistered = true
    }

    private fun unregisterTimeReceiver() {
        if (!timeReceiverRegistered) {
            return
        }
        runCatching { unregisterReceiver(timeReceiver) }
        timeReceiverRegistered = false
    }

    private fun emitState() {
        val online = isOnline()
        Handler(Looper.getMainLooper()).post { eventSink?.success(online) }
    }

    private fun isOnline(): Boolean {
        val capabilities = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
            ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    private fun unregister() {
        networkCallback?.let { callback ->
            runCatching { connectivity.unregisterNetworkCallback(callback) }
        }
        networkCallback = null
    }

    override fun onDestroy() {
        unregister()
        unregisterTimeReceiver()
        super.onDestroy()
    }

    private companion object {
        const val NOTIFICATION_PERMISSION_REQUEST = 4001
    }
}
