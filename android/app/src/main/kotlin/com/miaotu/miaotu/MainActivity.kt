package com.miaotu.miaotu

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * 只额外做一件事：把系统的网络连接事件转给 Flutter（SPEC M4 4）。
 * 不轮询、不主动探测，Dart 侧的网络状态完全以这里的回调为准。
 */
class MainActivity : FlutterActivity() {
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var eventSink: EventChannel.EventSink? = null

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
        super.onDestroy()
    }
}
