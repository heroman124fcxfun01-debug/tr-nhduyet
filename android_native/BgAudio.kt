package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-3] =====
// Nghe nền: dịch vụ chạy nền (foreground service) + thông báo có nút Phát/Tạm dừng/Tắt,
// giữ CPU thức để âm thanh của trang web không bị ngắt khi tắt màn hình hay thoát app.
// iOS: dùng AVAudioSession (category .playback + UIBackgroundModes=audio) và
// MPNowPlayingInfoCenter / MPRemoteCommandCenter thay cho thông báo này.

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

//region [KOTLIN-IOS-3] Nghe nền
object BgAudio {
    var channel: MethodChannel? = null

    fun register(activity: Activity, messenger: BinaryMessenger) {
        val ch = MethodChannel(messenger, "cubix/bgaudio")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    val i = Intent(activity, BgAudioService::class.java)
                    i.action = "show"
                    i.putExtra("title", call.argument<String>("title") ?: "")
                    i.putExtra("playing", call.argument<Boolean>("playing") ?: true)
                    try {
                        if (Build.VERSION.SDK_INT >= 26) activity.startForegroundService(i)
                        else activity.startService(i)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "stop" -> {
                    activity.stopService(Intent(activity, BgAudioService::class.java))
                    result.success(true)
                }
                "requestNotif" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        activity.checkSelfPermission("android.permission.POST_NOTIFICATIONS")
                        != PackageManager.PERMISSION_GRANTED
                    ) {
                        activity.requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 5001)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun send(action: String) {
        channel?.invokeMethod("action", action)
    }
}

class BgAudioService : Service() {
    private var wake: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            "toggle" -> BgAudio.send("toggle")
            "stop" -> {
                BgAudio.send("stop")
                stopSelf()
            }
            else -> show(
                intent?.getStringExtra("title") ?: "",
                intent?.getBooleanExtra("playing", true) ?: true
            )
        }
        return START_NOT_STICKY
    }

    private fun action(name: String, code: Int): PendingIntent {
        val i = Intent(this, BgAudioService::class.java).setAction(name)
        val f = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
        return PendingIntent.getService(this, code, i, f)
    }

    private fun show(title: String, playing: Boolean) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel("bgaudio", "Nghe nền", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "bgaudio")
        else Notification.Builder(this)
        val open = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(
                this, 0, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
        val playIcon = if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play
        b.setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(if (title.isEmpty()) "Catweb" else title)
            .setContentText(if (playing) "Đang phát nền" else "Đã tạm dừng")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(open)
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, playIcon),
                    if (playing) "Tạm dừng" else "Phát", action("toggle", 1)
                ).build()
            )
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(this, android.R.drawable.ic_menu_close_clear_cancel),
                    "Tắt", action("stop", 2)
                ).build()
            )
            .setStyle(Notification.MediaStyle().setShowActionsInCompactView(0, 1))
        val n = b.build()
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(7001, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(7001, n)
        }
        if (wake == null) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wake = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "catweb:bgaudio")
                .apply { setReferenceCounted(false); acquire(6 * 60 * 60 * 1000L) }
        }
    }

    override fun onDestroy() {
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        super.onDestroy()
    }
}
//endregion [KOTLIN-IOS-3]
