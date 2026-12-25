package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-3] =====
// Nghe nền: dịch vụ chạy nền (foreground service) + thông báo kiểu trình phát nhạc (MediaSession): tên, nút lùi/phát/tới/tắt, thanh tiến độ, hiện cả ở màn hình khóa,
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
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

//region [KOTLIN-IOS-3] Nghe nền
object BgAudio {
    var channel: MethodChannel? = null

    // true = hai nút bên cạnh là "bài trước / bài sau" (trang nhạc), false = lùi / tới 10 giây.
    var skip = false

    fun register(activity: Activity, messenger: BinaryMessenger) {
        val ch = MethodChannel(messenger, "cubix/bgaudio")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    val title = call.argument<String>("title") ?: ""
                    val playing = call.argument<Boolean>("playing") ?: true
                    val pos = (call.argument<Number>("pos") ?: 0).toLong()
                    val dur = (call.argument<Number>("dur") ?: 0).toLong()
                    skip = call.argument<Boolean>("skip") ?: false
                    val live = BgAudioService.instance
                    if (live != null) {
                        // Dịch vụ đang chạy: cập nhật thẳng, không cần gọi lại startForegroundService.
                        live.show(title, playing, pos, dur)
                        result.success(true)
                    } else {
                        val i = Intent(activity, BgAudioService::class.java)
                        i.action = "show"
                        i.putExtra("title", title)
                        i.putExtra("playing", playing)
                        i.putExtra("pos", pos)
                        i.putExtra("dur", dur)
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
                    // Bỏ ngay: nếu lệnh "show" tới liền sau, nó mở dịch vụ mới thay vì vẽ lên
                    // dịch vụ sắp tắt (thông báo vừa hiện đã mất).
                    BgAudioService.instance = null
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
    companion object {
        var instance: BgAudioService? = null
    }

    private var wake: PowerManager.WakeLock? = null
    private var session: MediaSession? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        val s = MediaSession(this, "catweb")
        s.setCallback(object : MediaSession.Callback() {
            override fun onPlay() = BgAudio.send("toggle")
            override fun onPause() = BgAudio.send("toggle")
            override fun onSkipToNext() = BgAudio.send("fwd")
            override fun onSkipToPrevious() = BgAudio.send("back")
            override fun onSeekTo(pos: Long) = BgAudio.send("seek:$pos")
            override fun onStop() {
                BgAudio.send("stop")
                stopSelf()
            }
        })
        s.isActive = true
        session = s
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            "toggle" -> BgAudio.send("toggle")
            "back" -> BgAudio.send("back")
            "fwd" -> BgAudio.send("fwd")
            "stop" -> {
                BgAudio.send("stop")
                stopSelf()
            }
            else -> show(
                intent?.getStringExtra("title") ?: "",
                intent?.getBooleanExtra("playing", true) ?: true,
                intent?.getLongExtra("pos", 0L) ?: 0L,
                intent?.getLongExtra("dur", 0L) ?: 0L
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

    private fun act(icon: Int, label: String, name: String, code: Int) =
        Notification.Action.Builder(Icon.createWithResource(this, icon), label, action(name, code)).build()

    fun show(title: String, playing: Boolean, pos: Long, dur: Long) {
        val name = if (title.isEmpty()) "Catweb" else title
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            val ch = NotificationChannel("bgaudio2", "Nghe nền", NotificationManager.IMPORTANCE_LOW)
            ch.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            ch.setShowBadge(false)
            nm.createNotificationChannel(ch)
        }
        // Thanh tiến độ (sóng trên Samsung) lấy từ MediaSession: cần độ dài + vị trí + tốc độ.
        session?.let { s ->
            val md = MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, name)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, "Catweb")
            if (dur > 0) md.putLong(MediaMetadata.METADATA_KEY_DURATION, dur)
            s.setMetadata(md.build())
            val acts = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
                PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_STOP or
                PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS or
                (if (dur > 0) PlaybackState.ACTION_SEEK_TO else 0L)
            s.setPlaybackState(
                PlaybackState.Builder()
                    .setActions(acts)
                    .setState(
                        if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                        if (dur > 0) pos else PlaybackState.PLAYBACK_POSITION_UNKNOWN,
                        if (playing) 1f else 0f,
                        SystemClock.elapsedRealtime()
                    ).build()
            )
        }
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "bgaudio2")
        else Notification.Builder(this)
        val open = packageManager.getLaunchIntentForPackage(packageName)?.let {
            PendingIntent.getActivity(
                this, 0, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
        b.setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(name)
            .setContentText(if (playing) "Đang phát nền" else "Đã tạm dừng")
            .setOngoing(playing)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(open)
            .addAction(
                if (BgAudio.skip) act(android.R.drawable.ic_media_previous, "Bài trước", "back", 3)
                else act(android.R.drawable.ic_media_rew, "Lùi 10 giây", "back", 3)
            )
            .addAction(
                act(
                    if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                    if (playing) "Tạm dừng" else "Phát", "toggle", 1
                )
            )
            .addAction(
                if (BgAudio.skip) act(android.R.drawable.ic_media_next, "Bài sau", "fwd", 4)
                else act(android.R.drawable.ic_media_ff, "Tới 10 giây", "fwd", 4)
            )
            .addAction(act(android.R.drawable.ic_menu_close_clear_cancel, "Tắt", "stop", 2))
        val st = Notification.MediaStyle().setShowActionsInCompactView(0, 1, 2)
        session?.let { st.setMediaSession(it.sessionToken) }
        b.setStyle(st)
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
        if (instance === this) instance = null
        session?.let { it.isActive = false; it.release() }
        session = null
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        super.onDestroy()
    }
}
//endregion [KOTLIN-IOS-3]
