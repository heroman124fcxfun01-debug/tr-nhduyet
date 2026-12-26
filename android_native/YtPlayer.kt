package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-9] =====
// Trình phát YouTube riêng bằng AndroidX Media3 (ExoPlayer): ghép hình độ phân giải cao với tiếng,
// phát nền + thông báo điều khiển (MediaSessionService), hình vẽ vào Texture để Flutter hiển thị.
// Giao diện nằm hết ở Dart (lib/features/macro/youtube/yt_native.dart).
// iOS: viết lại bằng AVPlayer + MPNowPlayingInfoCenter, giữ nguyên tên kênh và lệnh.

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.manifest.DashManifestParser
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import org.schabi.newpipe.extractor.MediaFormat
import org.schabi.newpipe.extractor.services.youtube.ItagItem
import org.schabi.newpipe.extractor.services.youtube.dashmanifestcreators.YoutubeProgressiveDashManifestCreator
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.AudioTrackType
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.Stream
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamType
import org.schabi.newpipe.extractor.stream.VideoStream
import java.io.ByteArrayInputStream

//region [KOTLIN-IOS-9] Trình phát YouTube
object YtPlayer {
    private lateinit var app: Context
    private var registry: TextureRegistry? = null
    private var producer: TextureRegistry.SurfaceProducer? = null

    private var player: ExoPlayer? = null
    var session: MediaSession? = null
        private set
    var service: YtPlayerService? = null

    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())

    private var url = ""
    private var maxHeight = 720
    private var audioOnly = false
    private var shownHeight = 0
    private var videoW = 0
    private var videoH = 0
    private var frame = false
    private var error = ""
    private var seq = 0
    private var retriedAt = 0L

    fun register(activity: Activity, engine: FlutterEngine) {
        app = activity.applicationContext
        registry = engine.renderer
        producer = null // bộ máy Flutter mới thì khung hình cũ không dùng được nữa
        val messenger = engine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "cubix/ytplayer").setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> open(
                    call.argument<String>("url") ?: "",
                    call.argument<Int>("height") ?: 720,
                    call.argument<Boolean>("audioOnly") ?: false,
                    (call.argument<Number>("position") ?: 0).toLong(),
                    call.argument<Boolean>("play") ?: true,
                    result
                )
                "play" -> {
                    player?.let {
                        if (it.playbackState == Player.STATE_ENDED) it.seekTo(0)
                        if (it.playbackState == Player.STATE_IDLE) it.prepare()
                        it.play()
                    }
                    result.success(true)
                }
                "pause" -> {
                    player?.pause()
                    result.success(true)
                }
                "seek" -> {
                    player?.seekTo((call.argument<Number>("ms") ?: 0).toLong())
                    push()
                    result.success(true)
                }
                "speed" -> {
                    val v = (call.argument<Number>("v") ?: 1.0).toFloat()
                    player?.playbackParameters = PlaybackParameters(v)
                    result.success(true)
                }
                "stop" -> {
                    release()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "cubix/ytplayer/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                sink = events
                push()
            }

            override fun onCancel(arguments: Any?) {
                sink = null
            }
        })
    }

    // ---------------- Trạng thái gửi sang Dart ----------------

    private val tick = object : Runnable {
        override fun run() {
            val p = player ?: return
            push()
            if (p.playWhenReady && p.playbackState != Player.STATE_ENDED) main.postDelayed(this, 500)
        }
    }

    private fun push() {
        val s = sink ?: return
        val p = player
        s.success(
            mapOf(
                "url" to url,
                "playing" to (p?.playWhenReady == true && p.playbackState != Player.STATE_ENDED &&
                    p.playbackState != Player.STATE_IDLE),
                "buffering" to (p?.playbackState == Player.STATE_BUFFERING),
                "ended" to (p?.playbackState == Player.STATE_ENDED),
                "position" to (p?.currentPosition ?: 0L),
                "duration" to (p?.duration?.takeIf { it != C.TIME_UNSET } ?: 0L),
                "buffered" to (p?.bufferedPosition ?: 0L),
                "width" to videoW,
                "height" to videoH,
                "quality" to shownHeight,
                "frame" to frame,
                "error" to error
            )
        )
    }

    private val listener = object : Player.Listener {
        override fun onEvents(p: Player, events: Player.Events) {
            push()
            main.removeCallbacks(tick)
            if (p.playWhenReady) main.postDelayed(tick, 500)
        }

        override fun onVideoSizeChanged(size: VideoSize) {
            if (size.width > 0 && size.height > 0) {
                videoW = (size.width * size.pixelWidthHeightRatio).toInt()
                videoH = size.height
                push()
            }
        }

        override fun onRenderedFirstFrame() {
            frame = true
            push()
        }

        override fun onPlayerError(e: PlaybackException) {
            // Link hết hạn / bị ngắt: lấy lại luồng một lần rồi phát tiếp đúng chỗ.
            val now = System.currentTimeMillis()
            val p = player ?: return
            if (now - retriedAt > 60_000) {
                retriedAt = now
                load(seq, p.currentPosition, p.playWhenReady, true) { _, msg ->
                    if (msg != null) {
                        error = msg
                        push()
                    }
                }
            } else {
                error = "Không phát được (${e.errorCodeName}). Bấm thử lại hoặc đổi chất lượng."
                push()
            }
        }
    }

    // ---------------- Tạo / huỷ ----------------

    private fun texture(): TextureRegistry.SurfaceProducer {
        producer?.let { return it }
        val p = registry!!.createSurfaceProducer()
        p.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            override fun onSurfaceAvailable() {
                player?.setVideoSurface(p.surface)
            }

            override fun onSurfaceCleanup() {
                player?.setVideoSurface(null)
            }
        })
        producer = p
        return p
    }

    private fun ensurePlayer(): ExoPlayer {
        player?.let { return it }
        val load = DefaultLoadControl.Builder()
            .setBufferDurationsMs(20_000, 50_000, 800, 2_000)
            .build()
        val p = ExoPlayer.Builder(app)
            .setLoadControl(load)
            .setSeekBackIncrementMs(10_000)
            .setSeekForwardIncrementMs(10_000)
            .build()
        p.setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(),
            true
        )
        p.setHandleAudioBecomingNoisy(true)
        p.setWakeMode(C.WAKE_MODE_NETWORK)
        p.addListener(listener)
        player = p

        val launch = app.packageManager.getLaunchIntentForPackage(app.packageName) ?: Intent()
        val open = PendingIntent.getActivity(
            app, 9, launch, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        session = MediaSession.Builder(app, p)
            .setId("cubix_youtube")
            .setSessionActivity(open)
            .setMediaButtonPreferences(
                listOf(
                    CommandButton.Builder(CommandButton.ICON_SKIP_BACK_10)
                        .setDisplayName("Lùi 10 giây")
                        .setPlayerCommand(Player.COMMAND_SEEK_BACK)
                        .setSlots(CommandButton.SLOT_BACK)
                        .build(),
                    CommandButton.Builder(CommandButton.ICON_SKIP_FORWARD_10)
                        .setDisplayName("Tới 10 giây")
                        .setPlayerCommand(Player.COMMAND_SEEK_FORWARD)
                        .setSlots(CommandButton.SLOT_FORWARD)
                        .build()
                )
            )
            .build()
        return p
    }

    fun release() {
        seq++
        main.removeCallbacks(tick)
        val s = session
        service?.let { sv ->
            if (s != null && sv.isSessionAdded(s)) sv.removeSession(s)
            sv.stopSelf()
        }
        s?.release()
        session = null
        player?.release()
        player = null
        url = ""
        error = ""
        frame = false
        videoW = 0
        videoH = 0
        shownHeight = 0
        push()
    }

    // ---------------- Dùng cho MainActivity ----------------

    fun isPlaying() = player?.let { it.playWhenReady && it.playbackState == Player.STATE_READY } == true

    fun pause() {
        player?.pause()
    }

    fun aspect(): Pair<Int, Int> = if (videoW > 0 && videoH > 0) videoW to videoH else 16 to 9

    /** App xuống nền thì ngừng tải/giải mã phần hình, chỉ giữ tiếng (đỡ pin, đỡ mạng). */
    fun setVisible(visible: Boolean) {
        val p = player ?: return
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, !visible)
            .build()
    }

    // ---------------- Mở video ----------------

    private fun open(
        newUrl: String, height: Int, onlyAudio: Boolean, position: Long, play: Boolean,
        result: MethodChannel.Result
    ) {
        if (newUrl != url) {
            // Video khác: dừng cái đang phát để khỏi nghe tiếng cũ trong lúc chờ lấy luồng.
            player?.stop()
            player?.clearMediaItems()
            frame = false
            videoW = 0
            videoH = 0
        }
        url = newUrl
        maxHeight = height
        audioOnly = onlyAudio
        error = ""
        retriedAt = 0L
        val id: Long = try {
            texture().id()
        } catch (e: Exception) {
            result.error("yt", "Không tạo được khung hình: ${e.message}", null)
            return
        }
        val mine = ++seq
        push()
        load(mine, position, play, false) { meta, msg ->
            when {
                msg != null -> {
                    error = msg
                    push()
                    result.error("yt", msg, null)
                }
                meta == null -> result.success(null) // đã chuyển sang video khác
                else -> result.success(meta + ("texture" to id))
            }
        }
    }

    private class Loaded(val info: StreamInfo, val source: MediaSource, val height: Int, val heights: List<Int>)

    private fun load(
        mine: Int, position: Long, play: Boolean, fresh: Boolean,
        done: (Map<String, Any>?, String?) -> Unit
    ) {
        // ==== CHỈ TRÊN NHÁNH emu-test: máy ảo (IP trung tâm dữ liệu) bị YouTube chặn, phát tệp thử từ máy chủ CI ====
        main.post {
            if (mine != seq) {
                done(null, null)
            } else {
                val p = ensurePlayer()
                val item = MediaItem.Builder().setMediaId(url).setMediaMetadata(
                    MediaMetadata.Builder().setTitle("Video thử máy ảo").setArtist("Kênh thử").build()
                ).build()
                shownHeight = if (audioOnly) 0 else 720
                fun part(name: String) = ProgressiveMediaSource.Factory(http())
                    .createMediaSource(item.buildUpon().setUri("http://10.0.2.2:8000/$name").build())
                p.setVideoSurface(texture().surface)
                p.setMediaSource(
                    if (audioOnly) part("a.m4a") else MergingMediaSource(true, part("v.mp4"), part("a.m4a")), position
                )
                p.prepare()
                p.playWhenReady = play
                startService()
                done(
                    mapOf(
                        "url" to url, "title" to "Video thử máy ảo: hình đếm giờ 120 giây", "uploader" to "Kênh thử",
                        "avatar" to "", "thumb" to "", "views" to 1234567L, "duration" to 120L,
                        "date" to "2026-12-20T10:00:00Z", "live" to false, "quality" to shownHeight,
                        "qualities" to listOf(1080, 720, 480),
                        "related" to listOf(1, 2, 3).map {
                            mapOf("url" to "https://youtu.be/thu$it", "title" to "Video gợi ý số $it", "uploader" to "Kênh $it",
                                "duration" to 90L * it, "views" to 1000L * it, "date" to "$it ngày trước", "thumb" to "", "avatar" to "", "live" to false)
                        }
                    ), null
                )
            }
        }
        return
        @Suppress("UNREACHABLE_CODE")
        val wantUrl = url
        val wantHeight = maxHeight
        val wantAudio = audioOnly
        YtExtract.background({
            val info = YtExtract.info(wantUrl, fresh)
            build(info, wantHeight, wantAudio)
        }) { loaded, e ->
            if (mine != seq) {
                done(null, null)
            } else if (e != null || loaded == null) {
                done(null, YtExtract.why(e ?: IllegalStateException("không có luồng")))
            } else {
                try {
                    val p = ensurePlayer()
                    shownHeight = loaded.height
                    p.setVideoSurface(texture().surface)
                    p.setMediaSource(loaded.source, position.coerceAtLeast(0L))
                    p.prepare()
                    p.playWhenReady = play
                    startService()
                    done(meta(loaded), null)
                } catch (x: Exception) {
                    done(null, YtExtract.why(x))
                }
            }
        }
    }

    private fun startService() {
        val s = session ?: return
        val live = service
        if (live != null) {
            if (!live.isSessionAdded(s)) live.addSession(s)
            return
        }
        try {
            app.startService(Intent(app, YtPlayerService::class.java))
        } catch (e: Exception) {
            // App đang ở nền nên chưa được mở dịch vụ: vẫn phát, chỉ thiếu thông báo.
        }
    }

    private fun meta(l: Loaded): Map<String, Any> {
        val i = l.info
        return mapOf(
            "url" to url,
            "title" to i.name,
            "uploader" to (i.uploaderName ?: ""),
            "avatar" to YtExtract.image(i.uploaderAvatars, 68),
            "thumb" to YtExtract.image(i.thumbnails, 640),
            "views" to i.viewCount,
            "duration" to i.duration,
            "date" to (i.textualUploadDate ?: ""),
            "live" to isLive(i),
            "quality" to l.height,
            "qualities" to l.heights,
            "related" to YtExtract.items(i.relatedItems)
        )
    }

    // ---------------- Chọn luồng ----------------

    private fun isLive(i: StreamInfo) =
        i.streamType == StreamType.LIVE_STREAM || i.streamType == StreamType.AUDIO_LIVE_STREAM

    private fun usable(s: Stream) = s.isUrl && s.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP

    private fun heightOf(v: VideoStream) = v.resolution.substringBefore('p').toIntOrNull() ?: 0

    /** H.264 giải mã phần cứng ở mọi máy nên ưu tiên, rồi VP9, AV1. */
    private fun codecRank(v: VideoStream): Int {
        val c = v.codec ?: ""
        return when {
            c.startsWith("avc") -> 0
            c.startsWith("vp9") || c.startsWith("vp09") -> 1
            c.startsWith("av01") -> 2
            else -> 3
        }
    }

    private fun bestAudio(info: StreamInfo): AudioStream? {
        val all = info.audioStreams.filter { usable(it) }
        // Video có nhiều tiếng lồng tự động: lấy đúng tiếng gốc.
        val original = all.filter { it.audioTrackType == null || it.audioTrackType == AudioTrackType.ORIGINAL }
            .ifEmpty { all }
        val aac = original.filter { it.format == MediaFormat.M4A }.ifEmpty { original }
        return aac.maxByOrNull { it.averageBitrate }
    }

    private fun http() = DefaultHttpDataSource.Factory()
        .setUserAgent(YT_UA)
        .setAllowCrossProtocolRedirects(true)
        .setConnectTimeoutMs(15_000)
        .setReadTimeoutMs(20_000)

    private fun source(s: Stream, itag: ItagItem?, seconds: Long, item: MediaItem): MediaSource {
        val link = s.content
        val withUri = item.buildUpon().setUri(link).build()
        if (itag != null) {
            try {
                // Chia tệp thành từng đoạn như trình phát web để YouTube không bóp tốc độ.
                val xml = YoutubeProgressiveDashManifestCreator.fromProgressiveStreamingUrl(link, itag, seconds)
                val manifest = DashManifestParser()
                    .parse(Uri.parse(link), ByteArrayInputStream(xml.toByteArray()))
                return DashMediaSource.Factory(http()).createMediaSource(manifest, withUri)
            } catch (e: Exception) {
                // Thiếu thông tin để chia đoạn: phát thẳng tệp.
            }
        }
        return ProgressiveMediaSource.Factory(http()).createMediaSource(withUri)
    }

    private fun build(info: StreamInfo, maxH: Int, onlyAudio: Boolean): Loaded {
        val item = MediaItem.Builder()
            .setMediaId(info.url)
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(info.name)
                    .setArtist(info.uploaderName ?: "")
                    .setArtworkUri(Uri.parse(YtExtract.image(info.thumbnails, 640)))
                    .build()
            )
            .build()
        val videos = info.videoOnlyStreams.filter { usable(it) && heightOf(it) > 0 }
        val heights = videos.map { heightOf(it) }.distinct().sortedDescending()
        val hls = info.hlsUrl ?: ""

        fun hlsSource() = HlsMediaSource.Factory(http()).createMediaSource(item.buildUpon().setUri(hls).build())

        if (isLive(info) && hls.isNotEmpty()) return Loaded(info, hlsSource(), 0, emptyList())

        val audio = bestAudio(info)
        val seconds = info.duration
        if (onlyAudio && audio != null) {
            return Loaded(info, source(audio, audio.itagItem, seconds, item), 0, heights)
        }
        val h = heights.firstOrNull { it <= maxH } ?: heights.lastOrNull()
        if (h != null && audio != null) {
            val v = videos.filter { heightOf(it) == h }
                .sortedWith(compareBy({ codecRank(it) }, { -it.fps }))
                .first()
            val merged = MergingMediaSource(
                true,
                source(v, v.itagItem, seconds, item),
                source(audio, audio.itagItem, seconds, item)
            )
            return Loaded(info, merged, h, heights)
        }
        val muxed = info.videoStreams.filter { usable(it) }.maxByOrNull { heightOf(it) }
        if (muxed != null) return Loaded(info, source(muxed, null, seconds, item), heightOf(muxed), heights)
        if (hls.isNotEmpty()) return Loaded(info, hlsSource(), 0, emptyList())
        throw IllegalStateException("Video này không có luồng phát được")
    }
}

/** Giữ tiếng chạy khi tắt màn hình / rời app; Media3 tự vẽ thông báo từ MediaSession. */
class YtPlayerService : MediaSessionService() {
    override fun onCreate() {
        super.onCreate()
        YtPlayer.service = this
        YtPlayer.session?.let { addSession(it) }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        return START_NOT_STICKY
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = YtPlayer.session

    // Vuốt tắt app khỏi danh sách gần đây thì dừng hẳn.
    override fun onTaskRemoved(rootIntent: Intent?) {
        YtPlayer.release()
        stopSelf()
    }

    override fun onDestroy() {
        if (YtPlayer.service === this) YtPlayer.service = null
        super.onDestroy()
    }
}
//endregion [KOTLIN-IOS-9]
