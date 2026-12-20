package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-5] =====
// Đồng bộ YouTube chạy nền: chỉ là một dịch vụ nền (foreground service) hiện thông báo
// "Đang đồng bộ nền" và giữ app sống khi thoát ra màn hình chính. Phần đồng bộ thật nằm ở Dart.
// Vuốt tắt app khỏi danh sách gần đây thì dịch vụ tự dừng, không đồng bộ nữa.
// iOS: không có dịch vụ nền tương đương; chỉ đồng bộ khi mở app (hoặc dùng BGAppRefreshTask).

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

//region [KOTLIN-IOS-5] Đồng bộ nền
object SyncBg {
    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "cubix/syncbg").setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    val text = call.argument<String>("text") ?: ""
                    val live = SyncBgService.instance
                    if (live != null) {
                        live.show(text)
                        result.success(true)
                    } else {
                        val i = Intent(activity, SyncBgService::class.java)
                        i.putExtra("text", text)
                        try {
                            if (Build.VERSION.SDK_INT >= 26) activity.startForegroundService(i)
                            else activity.startService(i)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                }
                "stop" -> {
                    activity.stopService(Intent(activity, SyncBgService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}

class SyncBgService : Service() {
    companion object {
        var instance: SyncBgService? = null
    }

    private var wake: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        show(intent?.getStringExtra("text") ?: "")
        return START_NOT_STICKY
    }

    // Vuốt app khỏi danh sách gần đây: dừng hẳn.
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    fun show(text: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            val ch = NotificationChannel("ytsync", "Đồng bộ nền", NotificationManager.IMPORTANCE_LOW)
            ch.setShowBadge(false)
            nm.createNotificationChannel(ch)
        }
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "ytsync")
        else Notification.Builder(this)
        val open = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(
                this, 0, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
        b.setSmallIcon(android.R.drawable.stat_notify_sync)
            .setContentTitle("Catweb đang đồng bộ nền")
            .setContentText(if (text.isEmpty()) "Thư viện YouTube" else text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setContentIntent(open)
        val n = b.build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(7002, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(7002, n)
        }
        if (wake == null) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wake = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "catweb:ytsync")
                .apply { setReferenceCounted(false); acquire(6 * 60 * 60 * 1000L) }
        }
    }

    override fun onDestroy() {
        instance = null
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        super.onDestroy()
    }
}
//endregion [KOTLIN-IOS-5]
