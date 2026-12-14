package com.qcxflora.flora_phone

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.view.Surface
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.Proxy
import java.net.URL
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

internal class PairedTv private constructor(val host: String, val port: Int, val token: String) {
    companion object {
        private val ipPattern = Regex("(0|[1-9][0-9]{0,2})(\\.(0|[1-9][0-9]{0,2})){3}")
        private val tokenPattern = Regex("[0-9a-f]{48}")

        fun from(arguments: Any?): PairedTv? {
            val fields = arguments as? Map<*, *> ?: return null
            val host = fields["host"] as? String ?: return null
            val port = fields["port"] as? Int ?: return null
            val token = fields["token"] as? String ?: return null
            if (port !in 1..65535 || !tokenPattern.matches(token) || !ipPattern.matches(host)) return null
            val octets = host.split('.').map(String::toInt)
            if (octets.any { it > 255 }) return null
            val (a, b) = octets
            if (!(a == 10 || a == 192 && b == 168 || a == 172 && b in 16..31)) return null
            return PairedTv(host, port, token)
        }
    }
}

class PairingKeepAliveService : Service() {
    private val mainThread = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadScheduledExecutor()
    private var work: ScheduledFuture<*>? = null
    private var probe: ScheduledFuture<*>? = null
    private var generation = 0
    private var player: MediaPlayer? = null
    private var prepareTimeout: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP_ACTION) {
            pending = null
            finish()
            return START_NOT_STICKY
        }
        val target = pending
        pending = null
        if (target == null) {
            if (owner !== this) stopSelf()
            return START_NOT_STICKY
        }

        owner = this
        try {
            val notification = buildNotification()
            if (Build.VERSION.SDK_INT >= 29) {
                val types = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                startForeground(NOTIFICATION_ID, notification, types)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: RuntimeException) {
            finish(issueCode = "start_failed")
            return START_NOT_STICKY
        }

        clearWork()
        val current = generation
        status = "checking"
        playback = "loading"
        muted = true
        issue = null
        work = worker.schedule({
            val result = resolveStream(target)
            mainThread.post {
                if (owner === this && generation == current) {
                    if (result.uri == null) {
                        finish(
                            connection = if (result.issue == "unpaired") "unpaired" else "off",
                            issueCode = result.issue,
                        )
                    } else {
                        status = "connected"
                        play(target, result.uri, current)
                    }
                }
            }
        }, 0, TimeUnit.SECONDS)
        return START_NOT_STICKY
    }

    private fun play(target: PairedTv, uri: Uri, current: Int) {
        try {
            val media = MediaPlayer()
            player = media
            media.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                .build())
            media.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            media.setVolume(0f, 0f)
            // Only repeat inside the user's active keep-alive session.
            media.isLooping = true
            displaySurface?.takeIf { it.isValid }?.let(media::setSurface)
            media.setOnPreparedListener {
                if (player === media && generation == current) {
                    clearPrepareTimeout()
                    try {
                        media.start()
                        playback = "playing"
                        startProbes(target, current)
                    } catch (_: RuntimeException) {
                        finish(issueCode = "playback_failed")
                    }
                }
            }
            media.setOnCompletionListener {
                if (player === media && generation == current) finish(playbackState = "ended")
            }
            media.setOnErrorListener { _, _, _ ->
                if (player === media && generation == current) finish(issueCode = "playback_failed")
                true
            }
            media.setDataSource(this, uri, mapOf(
                "Referer" to "https://www.bilibili.com/video/BV1Pf17zdEZn/",
                "User-Agent" to "Mozilla/5.0 (Linux; Android) FloraPairing/1.0",
                "android-allow-cross-domain-redirect" to "0",
            ))
            media.prepareAsync()
            val timeout = Runnable {
                if (player === media && generation == current) finish(issueCode = "playback_failed")
            }
            prepareTimeout = timeout
            mainThread.postDelayed(timeout, 20_000)
        } catch (_: IOException) {
            finish(issueCode = "playback_failed")
        } catch (_: RuntimeException) {
            finish(issueCode = "playback_failed")
        }
    }

    private fun startProbes(target: PairedTv, current: Int) {
        probe = worker.scheduleWithFixedDelay({
            val nextStatus = checkTv(target)
            mainThread.post {
                if (owner === this && generation == current) {
                    when (nextStatus) {
                        "unpaired" -> finish(connection = "unpaired")
                        "unreachable" -> {
                            if (status == "unreachable") finish(issueCode = "tv_unreachable")
                            else status = nextStatus
                        }
                        else -> status = nextStatus
                    }
                }
            }
        }, 30, 30, TimeUnit.SECONDS)
    }

    private data class StreamResult(val uri: Uri? = null, val issue: String? = null)

    private fun resolveStream(target: PairedTv): StreamResult {
        return try {
            val connection = openTv(target, "/pairing/keepalive/stream", "POST", 20_000)
            try {
                when (connection.responseCode) {
                    HttpURLConnection.HTTP_OK -> {
                        val uri = approvedStream(readJson(connection.inputStream).getString("url"))
                        if (uri == null) StreamResult(issue = "no_stream") else StreamResult(uri = uri)
                    }
                    HttpURLConnection.HTTP_UNAUTHORIZED -> StreamResult(issue = "unpaired")
                    HttpURLConnection.HTTP_NOT_FOUND -> StreamResult(issue = "update_tv")
                    else -> {
                        val error = connection.errorStream?.let { readJson(it).optString("code") }
                        val known = error?.takeIf { it in setOf("no_login", "no_stream", "resolve_failed", "busy") }
                        StreamResult(issue = known ?: "resolve_failed")
                    }
                }
            } finally {
                connection.disconnect()
            }
        } catch (_: IOException) {
            StreamResult(issue = "tv_unreachable")
        } catch (_: Exception) {
            StreamResult(issue = "resolve_failed")
        }
    }

    private fun readJson(stream: java.io.InputStream): JSONObject {
        return stream.use {
            val data = ByteArray(8193)
            var total = 0
            while (total < data.size) {
                val count = it.read(data, total, data.size - total)
                if (count == -1) break
                total += count
            }
            if (total == data.size) throw IOException("Unexpected response length")
            JSONObject(String(data, 0, total, Charsets.UTF_8))
        }
    }

    private fun approvedStream(raw: String): Uri? {
        if (raw.length > 8192 || raw.any { it.isWhitespace() || it == '\\' }) return null
        val uri = Uri.parse(raw)
        val host = uri.host?.lowercase(Locale.ROOT) ?: return null
        if (uri.scheme != "https" || uri.userInfo != null || uri.fragment != null ||
            (uri.port != -1 && uri.port != 443)) return null
        val allowed = listOf("bilivideo.com", "bilivideo.cn")
        if (host.startsWith('.') || host.endsWith('.') || host.contains("..") ||
            allowed.none { host == it || host.endsWith(".$it") }) return null
        if (uri.path?.endsWith(".mp4", ignoreCase = true) != true) return null
        for (key in uri.queryParameterNames) {
            when (key.lowercase(Locale.ROOT)) {
                "mid" -> if (uri.getQueryParameters(key).any { !midPattern.matches(it) }) return null
                "buvid" -> if (uri.getQueryParameters(key).any { it.isNotEmpty() }) return null
                in accountFields -> return null
            }
        }
        return uri
    }

    private fun checkTv(target: PairedTv): String {
        return try {
            val connection = openTv(target, "/pairing/status", "GET", 5_000)
            try {
                when (connection.responseCode) {
                    HttpURLConnection.HTTP_OK -> "connected"
                    HttpURLConnection.HTTP_UNAUTHORIZED -> "unpaired"
                    else -> "unreachable"
                }
            } finally {
                connection.disconnect()
            }
        } catch (_: IOException) {
            "unreachable"
        } catch (_: SecurityException) {
            "unreachable"
        }
    }

    private fun openTv(target: PairedTv, path: String, method: String, timeout: Int): HttpURLConnection {
        return (URL("http://${target.host}:${target.port}$path").openConnection(Proxy.NO_PROXY) as HttpURLConnection).apply {
            instanceFollowRedirects = false
            useCaches = false
            connectTimeout = 5_000
            readTimeout = timeout
            requestMethod = method
            setRequestProperty("Authorization", "Bearer ${target.token}")
        }
    }

    @Suppress("DEPRECATION")
    private fun buildNotification(): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            checkNotNull(manager).createNotificationChannel(
                NotificationChannel(CHANNEL, "连接保活", NotificationManager.IMPORTANCE_LOW)
            )
            Notification.Builder(this, CHANNEL)
        } else {
            Notification.Builder(this)
        }
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val openApp = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), flags)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, PairingKeepAliveService::class.java).setAction(STOP_ACTION), flags
        )
        return builder
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("Flora 配对 · 息屏保活")
            .setContentText("《白热》· 配对连接")
            .setContentIntent(openApp)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(
                Icon.createWithResource(this, android.R.drawable.ic_menu_close_clear_cancel), "停止保活", stop
            ).build())
            .build()
    }

    private fun clearPrepareTimeout() {
        prepareTimeout?.let(mainThread::removeCallbacks)
        prepareTimeout = null
    }

    private fun clearWork() {
        generation++
        work?.cancel(true)
        work = null
        probe?.cancel(true)
        probe = null
        clearPrepareTimeout()
        val media = player
        player = null
        media?.release()
    }

    @Suppress("DEPRECATION")
    private fun finish(connection: String = "off", playbackState: String = "idle", issueCode: String? = null) {
        clearWork()
        if (owner === this || owner == null && pending == null) {
            owner = null
            status = connection
            playback = if (issueCode != null && connection != "unpaired") "error" else playbackState
            issue = issueCode
        }
        if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE)
        else stopForeground(true)
        stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        pending = null
        finish()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        clearWork()
        mainThread.removeCallbacksAndMessages(null)
        worker.shutdownNow()
        if (owner === this) {
            owner = null
            if (pending == null) {
                status = "off"
                playback = "idle"
                issue = null
            }
        }
        super.onDestroy()
    }

    companion object {
        internal const val CHANNEL = "flora-pairing"
        private const val STOP_ACTION = "com.qcxflora.flora_phone.STOP_PAIRING"
        private const val NOTIFICATION_ID = 18
        private val midPattern = Regex("[0-9]{1,20}")
        private val accountFields = setOf(
            "access_key", "accesskey", "access_token", "refresh_token", "token", "auth", "authorization",
            "cookie", "cookies", "sessdata", "dedeuserid", "dedeuserid__ckmd5", "bili_jct", "csrf", "csrf_token",
            "vmid", "buvid3", "buvid4", "b_nut", "uid", "userid", "user_id", "sid", "session", "session_id",
            "appkey", "sign", "ticket", "passport", "credential", "credentials", "login", "password", "pwd",
            "username", "secret", "refresh",
        )
        // The activity, platform view, and all player callbacks use the main looper.
        private var owner: PairingKeepAliveService? = null
        private var pending: PairedTv? = null
        private var displaySurface: Surface? = null
        private var status = "off"
        private var playback = "idle"
        private var muted = true
        private var issue: String? = null

        internal fun snapshot(): Map<String, Any?> =
            mapOf("connection" to status, "playback" to playback, "muted" to muted, "issue" to issue)

        internal fun attachVideoSurface(surface: Surface) {
            owner?.player?.setSurface(surface)
            displaySurface = surface
        }

        internal fun detachVideoSurface(surface: Surface) {
            if (displaySurface !== surface) return
            displaySurface = null
            try {
                owner?.player?.setSurface(null)
            } catch (_: RuntimeException) {
                // The view may disappear during a player error callback.
            }
        }

        internal fun setMuted(value: Boolean): Boolean {
            val media = owner?.player ?: return false
            if (playback != "playing") return false
            val volume = if (value) 0f else 1f
            return try {
                media.setVolume(volume, volume)
                muted = value
                true
            } catch (_: RuntimeException) {
                false
            }
        }

        internal fun launch(context: Context, target: PairedTv) {
            if (owner != null || pending != null) return
            pending = target
            status = "checking"
            playback = "loading"
            muted = true
            issue = null
            val intent = Intent(context, PairingKeepAliveService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                else context.startService(intent)
            } catch (failure: RuntimeException) {
                pending = null
                status = "off"
                playback = "idle"
                throw failure
            }
        }

        internal fun stop(context: Context) {
            pending = null
            val current = owner
            if (current != null) {
                current.finish()
            } else {
                status = "off"
                playback = "idle"
                issue = null
                context.stopService(Intent(context, PairingKeepAliveService::class.java))
            }
        }
    }
}
