package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-8] =====
// Tìm video và lấy luồng YouTube bằng thư viện NewPipeExtractor (Java), ngay trên máy:
// không trang web, không đăng nhập, không máy chủ trung gian. Không tạo mã chống bot: YouTube đòi xác minh
// thì báo lỗi rõ cho người dùng.
// Cũng dùng cho: danh sách luồng để tải về, phụ đề và bình luận hiện trong app.
// iOS: thư viện này không chạy được, phải thay bằng cách khác (xem GHI_CHU_IOS.md).

import android.os.Handler
import android.os.Looper
import android.text.Html
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.Image
import org.schabi.newpipe.extractor.InfoItem
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.Page
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.comments.CommentsInfo
import org.schabi.newpipe.extractor.comments.CommentsInfoItem
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.AgeRestrictedContentException
import org.schabi.newpipe.extractor.exceptions.ContentNotAvailableException
import org.schabi.newpipe.extractor.exceptions.GeographicRestrictionException
import org.schabi.newpipe.extractor.exceptions.PaidContentException
import org.schabi.newpipe.extractor.exceptions.PrivateContentException
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.exceptions.SignInConfirmNotBotException
import org.schabi.newpipe.extractor.exceptions.YoutubeMusicPremiumContentException
import org.schabi.newpipe.extractor.localization.ContentCountry
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.search.SearchExtractor
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper
import org.schabi.newpipe.extractor.stream.AudioTrackType
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.Description
import org.schabi.newpipe.extractor.stream.Stream
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import org.schabi.newpipe.extractor.stream.StreamType
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

internal const val YT_UA =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"

/** Cầu nối mạng mà NewPipeExtractor bắt buộc phải có. */
private class OkHttpDownloader : Downloader() {
    val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .build()

    override fun execute(request: Request): Response {
        val method = request.httpMethod()
        val data = request.dataToSend()
        val body = data?.toRequestBody() ?: if (method == "POST") ByteArray(0).toRequestBody() else null
        val b = okhttp3.Request.Builder().url(request.url()).method(method, body)
            .header("User-Agent", YT_UA)
        for ((name, values) in request.headers()) {
            b.removeHeader(name)
            for (v in values) b.addHeader(name, v)
        }
        client.newCall(b.build()).execute().use { r ->
            if (r.code == 429) throw ReCaptchaException("YouTube đòi xác minh (429)", request.url())
            return Response(
                r.code, r.message, r.headers.toMultimap(),
                r.body?.string(), r.request.url.toString()
            )
        }
    }
}

object YtExtract {
    private val pool = Executors.newFixedThreadPool(3)
    private val main = Handler(Looper.getMainLooper())
    private var ready = false

    /** Lần tìm gần nhất, để tải trang kết quả tiếp theo. */
    private class Paging(val search: SearchExtractor, var next: Page?)

    @Volatile
    private var paging: Paging? = null

    // Luồng vừa lấy: đổi chất lượng khỏi phải lấy lại. Link YouTube hết hạn sau vài giờ nên chỉ giữ 30 phút.
    private val cache = object : LinkedHashMap<String, Pair<Long, StreamInfo>>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Pair<Long, StreamInfo>>?) = size > 8
    }

    @Synchronized
    private fun init() {
        if (ready) return
        NewPipe.init(OkHttpDownloader(), Localization("vi", "VN"), ContentCountry("VN"))
        ready = true
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cubix/newpipe").setMethodCallHandler { call, result ->
            val query = call.argument<String>("query") ?: ""
            when (call.method) {
                "search" -> run(result) { search(query) }
                "more" -> run(result) { more() }
                "suggest" -> run(result) { suggest(query) }
                "trending" -> run(result) { trending() }
                // [query] của các lệnh dưới đây là địa chỉ video.
                "streams" -> run(result) { streams(query) }
                "subtitles" -> run(result) { subtitles(query) }
                "comments" -> run(result) { comments(query) }
                "moreComments" -> run(result) { moreComments(query) }
                "replies" -> run(result) { replies(query, call.argument<String>("id") ?: "") }
                // Lấy sẵn luồng video Shorts kế (nhớ 30 phút); lỗi thì bỏ qua, lúc phát sẽ lấy lại.
                "prefetch" -> {
                    background({ info(query, false) }) { _, _ -> }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun <T> background(work: () -> T, done: (T?, Throwable?) -> Unit) {
        pool.execute {
            try {
                val v = work()
                main.post { done(v, null) }
            } catch (e: Throwable) {
                main.post { done(null, e) }
            }
        }
    }

    private fun run(result: MethodChannel.Result, work: () -> Any) {
        background(work) { v, e ->
            if (e != null) result.error("yt", why(e), null) else result.success(v)
        }
    }

    /** Lỗi kỹ thuật -> câu người dùng hiểu được. */
    fun why(e: Throwable): String = when (e) {
        is SignInConfirmNotBotException ->
            "YouTube đang đòi xác nhận không phải máy (thường do mạng đang dùng). " +
                "Đổi mạng (Wi-Fi hoặc 4G) rồi thử lại."
        is ReCaptchaException -> "YouTube đang đòi xác minh do gọi quá nhiều. Đợi một lúc hoặc đổi mạng."
        is AgeRestrictedContentException -> "Video giới hạn độ tuổi, trình phát này không mở được. Cần xem trên web (đã đăng nhập)."
        is PaidContentException, is YoutubeMusicPremiumContentException -> "Video trả phí hoặc dành cho hội viên."
        is PrivateContentException -> "Video để chế độ riêng tư."
        is GeographicRestrictionException -> "Video bị chặn ở khu vực này."
        is ContentNotAvailableException -> "Video không xem được: ${e.message ?: ""}".take(200)
        is IOException -> "Mạng yếu hoặc mất mạng. Kiểm tra mạng rồi thử lại."
        else -> "Lỗi: ${e.javaClass.simpleName} ${e.message ?: ""}".take(220)
    }

    /** Chặn, gọi ở luồng nền. [fresh] = bỏ bản đã nhớ (link hỏng). */
    fun info(url: String, fresh: Boolean): StreamInfo {
        init()
        if (!fresh) {
            synchronized(cache) {
                val c = cache[url]
                if (c != null && System.currentTimeMillis() - c.first < 30 * 60 * 1000) return c.second
            }
        }
        val info = StreamInfo.getInfo(ServiceList.YouTube, url)
        synchronized(cache) { cache[url] = System.currentTimeMillis() to info }
        return info
    }

    // ---------------- Tải về và phụ đề ----------------

    private fun usable(s: Stream) = s.isUrl && s.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP

    /** Luồng phải được tải với đúng tên trình đã lấy nó (giống lúc phát). */
    private fun agent(link: String): String =
        if (YoutubeParsingHelper.isVisionOsStreamingUrl(link)) {
            YoutubeParsingHelper.getVisionOsUserAgent(null)
        } else {
            YT_UA
        }

    private fun streams(url: String): Map<String, Any> {
        val i = info(url, false)
        if (i.streamType == StreamType.LIVE_STREAM || i.streamType == StreamType.AUDIO_LIVE_STREAM) {
            throw IllegalStateException("Video đang phát trực tiếp nên không tải được.")
        }
        val out = ArrayList<Map<String, Any>>()
        fun add(s: Stream, kind: String, height: Int, codec: String, bitrate: Int, size: Long) {
            out.add(
                mapOf(
                    "kind" to kind, "url" to s.content, "ua" to agent(s.content),
                    "ext" to (s.format?.suffix ?: "mp4"), "height" to height, "codec" to codec,
                    "bitrate" to bitrate, "size" to size
                )
            )
        }
        for (v in i.videoStreams.filter { usable(it) }) {
            add(v, "muxed", v.resolution.substringBefore('p').toIntOrNull() ?: 0, v.codec ?: "", v.bitrate,
                v.itagItem?.contentLength ?: -1L)
        }
        for (v in i.videoOnlyStreams.filter { usable(it) }) {
            add(v, "video", v.resolution.substringBefore('p').toIntOrNull() ?: 0, v.codec ?: "", v.bitrate,
                v.itagItem?.contentLength ?: -1L)
        }
        // Video có nhiều tiếng lồng tự động: chỉ lấy tiếng gốc.
        val audios = i.audioStreams.filter { usable(it) }
        val original = audios.filter { it.audioTrackType == null || it.audioTrackType == AudioTrackType.ORIGINAL }
            .ifEmpty { audios }
        for (a in original) {
            add(a, "audio", 0, a.codec ?: "", a.averageBitrate, a.itagItem?.contentLength ?: -1L)
        }
        return mapOf("streams" to out)
    }

    private fun subtitles(url: String): List<Map<String, Any>> =
        info(url, false).subtitles.filter { it.isUrl }.map {
            mapOf(
                "url" to it.content, "lang" to (it.languageTag ?: ""),
                "name" to (it.displayLanguageName ?: it.languageTag ?: ""),
                "auto" to it.isAutoGenerated, "ua" to agent(it.content)
            )
        }

    // ---------------- Bình luận ----------------

    // Giữ bình luận của vài video gần nhất để tải trang tiếp và câu trả lời.
    private class Comments(val info: CommentsInfo, var next: Page?) {
        val replies = HashMap<String, Page>()
    }

    private val threads = object : LinkedHashMap<String, Comments>(8, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Comments>?) = size > 4
    }

    private fun text(d: Description?): String {
        if (d == null) return ""
        return if (d.type == Description.Type.HTML) {
            Html.fromHtml(d.content, Html.FROM_HTML_MODE_LEGACY).toString().trim()
        } else {
            d.content.trim()
        }
    }

    private fun comment(c: CommentsInfoItem, store: Comments): Map<String, Any> {
        val id = c.commentId ?: ""
        val page = c.replies
        if (page != null && Page.isValid(page) && id.isNotEmpty()) store.replies[id] = page
        return mapOf(
            "id" to id,
            "name" to (c.uploaderName ?: ""),
            "avatar" to image(c.uploaderAvatars, 68),
            "text" to text(c.commentText),
            "date" to (c.textualUploadDate ?: ""),
            "likes" to (c.textualLikeCount ?: ""),
            "pinned" to c.isPinned,
            "replies" to if (store.replies.containsKey(id)) maxOf(c.replyCount, 0) else -1
        )
    }

    private fun comments(url: String): Map<String, Any> {
        init()
        val info = CommentsInfo.getInfo(ServiceList.YouTube, url)
        val store = Comments(info, info.nextPage)
        synchronized(threads) { threads[url] = store }
        synchronized(store) {
            return mapOf(
                "items" to info.relatedItems.map { comment(it, store) },
                "more" to Page.isValid(info.nextPage),
                "count" to info.commentsCount,
                "disabled" to info.isCommentsDisabled
            )
        }
    }

    private fun moreComments(url: String): Map<String, Any> {
        val store = synchronized(threads) { threads[url] }
        val next = store?.next
        if (store == null || next == null || !Page.isValid(next)) {
            return mapOf("items" to emptyList<Any>(), "more" to false)
        }
        val page = CommentsInfo.getMoreItems(ServiceList.YouTube, store.info, next)
        synchronized(store) {
            store.next = page.nextPage
            return mapOf("items" to page.items.map { comment(it, store) }, "more" to Page.isValid(page.nextPage))
        }
    }

    private fun replies(url: String, id: String): Map<String, Any> {
        val store = synchronized(threads) { threads[url] }
        val start = store?.let { synchronized(it) { it.replies[id] } }
        if (store == null || start == null) return mapOf("items" to emptyList<Any>(), "more" to false)
        val page = CommentsInfo.getMoreItems(ServiceList.YouTube, store.info, start)
        synchronized(store) {
            val items = page.items.map { comment(it, store) }
            // Còn trang nữa thì lần bấm sau tải tiếp đúng chỗ.
            val next = page.nextPage
            if (next != null && Page.isValid(next)) store.replies[id] = next else store.replies.remove(id)
            return mapOf("items" to items, "more" to store.replies.containsKey(id))
        }
    }

    fun image(list: List<Image>, atLeast: Int): String {
        val sorted = list.sortedBy { it.width }
        return (sorted.firstOrNull { it.width >= atLeast } ?: sorted.lastOrNull())?.url ?: ""
    }

    private fun item(i: StreamInfoItem): Map<String, Any> = mapOf(
        "url" to i.url,
        "title" to i.name,
        "uploader" to (i.uploaderName ?: ""),
        "duration" to i.duration,
        "views" to i.viewCount,
        "date" to (i.textualUploadDate ?: ""),
        "thumb" to image(i.thumbnails, 336),
        "avatar" to image(i.uploaderAvatars, 68),
        "live" to (i.streamType == StreamType.LIVE_STREAM || i.streamType == StreamType.AUDIO_LIVE_STREAM)
    )

    fun items(list: List<InfoItem>): List<Map<String, Any>> =
        list.filterIsInstance<StreamInfoItem>().map { item(it) }

    private fun search(query: String): Map<String, Any> {
        init()
        val s = ServiceList.YouTube.getSearchExtractor(query, listOf("videos"), "")
        s.fetchPage()
        val page = s.initialPage
        paging = Paging(s, page.nextPage)
        return mapOf("items" to items(page.items), "more" to Page.isValid(page.nextPage))
    }

    private fun more(): Map<String, Any> {
        val p = paging
        val next = p?.next
        if (p == null || next == null || !Page.isValid(next)) {
            return mapOf("items" to emptyList<Any>(), "more" to false)
        }
        val page = p.search.getPage(next)
        p.next = page.nextPage
        return mapOf("items" to items(page.items), "more" to Page.isValid(page.nextPage))
    }

    private fun suggest(query: String): List<String> {
        init()
        return ServiceList.YouTube.suggestionExtractor.suggestionList(query)
    }

    private fun trending(): Map<String, Any> {
        init()
        val kiosk = ServiceList.YouTube.kioskList.getExtractorById("trending_music", null)
        kiosk.fetchPage()
        return mapOf("items" to items(kiosk.initialPage.items), "more" to false)
    }
}
