package com.qcxflora.flora_phone

import android.Manifest
import android.app.NotificationManager
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var visible = false
    private var waitingForNotification = false
    private var pendingStart: Pair<PairedTv, MethodChannel.Result>? = null
    private var connection: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "flora.phone/video", VideoViewFactory(),
        )
        connection = MethodChannel(messenger, "flora.phone/connection").also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val target = PairedTv.from(call.arguments)
                        if (target == null) {
                            result.error("invalid_target", "Pair the phone with a LAN TV first.", null)
                        } else {
                            requestConnection(target, result)
                        }
                    }
                    "stop" -> {
                        pendingStart?.second?.error("cancelled", "Connection start cancelled.", null)
                        pendingStart = null
                        PairingKeepAliveService.stop(this)
                        result.success(null)
                    }
                    "status" -> result.success(PairingKeepAliveService.snapshot())
                    "setMuted" -> {
                        val muted = call.arguments as? Boolean
                        if (muted == null) {
                            result.error("invalid_arguments", "Expected a Boolean mute state.", null)
                        } else {
                            result.success(PairingKeepAliveService.setMuted(muted))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun requestConnection(target: PairedTv, result: MethodChannel.Result) {
        if (!visible || pendingStart != null || waitingForNotification) {
            result.error("start_failed", "Open Flora Pairing before starting the connection.", null)
            return
        }
        pendingStart = target to result
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            waitingForNotification = true
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
        } else {
            startWhenVisible()
        }
    }

    private fun startWhenVisible() {
        if (!visible || waitingForNotification) return
        val (target, result) = pendingStart ?: return
        pendingStart = null
        val notifications = getSystemService(NotificationManager::class.java)
        if (notifications == null ||
            (Build.VERSION.SDK_INT >= 24 && !notifications.areNotificationsEnabled()) ||
            (Build.VERSION.SDK_INT >= 26 &&
                notifications.getNotificationChannel(PairingKeepAliveService.CHANNEL)?.importance ==
                NotificationManager.IMPORTANCE_NONE)
        ) {
            result.error("notification_permission_denied", "Enable Flora Pairing notifications.", null)
            return
        }
        try {
            PairingKeepAliveService.launch(this, target)
            result.success(null)
        } catch (_: RuntimeException) {
            result.error("start_failed", "Android could not start the connection service.", null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATION_REQUEST) return
        waitingForNotification = false
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            startWhenVisible()
        } else {
            pendingStart?.second?.error(
                "notification_permission_denied", "Enable Flora Pairing notifications.", null
            )
            pendingStart = null
        }
    }

    override fun onPostResume() {
        super.onPostResume()
        visible = true
        startWhenVisible()
    }

    override fun onPause() {
        visible = false
        super.onPause()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        connection?.setMethodCallHandler(null)
        connection = null
        pendingStart?.second?.error("cancelled", "Activity closed.", null)
        pendingStart = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private companion object {
        const val NOTIFICATION_REQUEST = 201
    }
}
