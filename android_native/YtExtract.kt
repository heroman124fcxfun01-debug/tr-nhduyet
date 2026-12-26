package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-8] =====
// Lấy luồng YouTube bằng thư viện NewPipeExtractor (Java). Bước này mới chỉ KIỂM TRA xem máy người dùng
// có lấy được luồng hay không, trước khi làm trình phát riêng.
// iOS: thư viện này không chạy được, phải thay bằng cách khác (xem GHI_CHU_IOS.md).

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.localization.ContentCountry
import org.schabi.newpipe.extractor.localization.Localization
import org.schabi.newpipe.extractor.stream.Stream
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamInfoItem
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

private const val UA =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"

/** Cầu nối mạng mà NewPipeExtractor bắt buộc phải có. */
private class OkHttpDownloader : Downloader() {
    val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .build()

    /** Lần gần nhất YouTube trả về trang lỗi thay vì dữ liệu: ghi lại mã HTTP để biết vì sao. */
    var lastBad = ""

    override fun execute(request: Request): Response {
        val method = request.httpMethod()
        val data = request.dataToSend()
        val body = data?.toRequestBody() ?: if (method == "POST") ByteArray(0).toRequestBody() else null
        val b = okhttp3.Request.Builder().url(request.url()).method(method, body)
            .header("User-Agent", UA)
        for ((name, values) in request.headers()) {
            b.removeHeader(name)
            for (v in values) b.addHeader(name, v)
        }
        client.newCall(b.build()).execute().use { r ->
            if (r.code == 429) throw ReCaptchaException("YouTube đòi xác minh (429)", request.url())
            val text = r.body?.string()
            val api = r.request.url.encodedPath.startsWith("/youtubei/")
            if (api && (!r.isSuccessful || text?.trimStart()?.startsWith("<") == true)) {
                val title = Regex("<title>(.*?)</title>").find(text ?: "")?.groupValues?.get(1) ?: ""
                lastBad = "HTTP ${r.code} $title".trim()
            }
            return Response(
                r.code, r.message, r.headers.toMultimap(),
                text, r.request.url.toString()
            )
        }
    }
}

object YtExtract {
    private val pool = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val net by lazy { OkHttpDownloader() }
    private var ready = false

    private fun init() {
        if (ready) return
        NewPipe.init(net, Localization("vi", "VN"), ContentCountry("VN"))
        ready = true
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cubix/newpipe").setMethodCallHandler { call, result ->
            if (call.method != "probe") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val query = call.argument<String>("query") ?: "nhạc việt"
            pool.execute {
                val report = probe(query)
                main.post { result.success(report) }
            }
        }
    }

    private fun why(e: Throwable) = "${e.javaClass.simpleName}: ${e.message ?: ""}".take(300)

    /** Tải thử 1 KB ở quãng giữa tệp: YouTube hay cho đoạn đầu rồi mới chặn (403). */
    private fun fetch(s: Stream?, length: Long): String {
        if (s == null) return "không có"
        if (!s.isUrl) return "không phải link trực tiếp"
        return try {
            val from = if (length > 0) length * 2 / 3 else 3_000_000L
            val req = okhttp3.Request.Builder().url(s.content)
                .header("User-Agent", UA)
                .header("Range", "bytes=$from-${from + 999}")
                .build()
            net.client.newCall(req).execute().use { r ->
                if (r.isSuccessful) "tải được (HTTP ${r.code})" else "BỊ CHẶN (HTTP ${r.code})"
            }
        } catch (e: Exception) {
            why(e)
        }
    }

    private fun probe(query: String): String {
        val out = StringBuilder()
        net.lastBad = ""
        try {
            init()
            val yt = ServiceList.YouTube
            var t = System.currentTimeMillis()
            val search = yt.getSearchExtractor(query, listOf("videos"), "")
            search.fetchPage()
            val hits = search.initialPage.items.filterIsInstance<StreamInfoItem>()
            out.appendLine("Tìm kiếm: ${hits.size} kết quả (${System.currentTimeMillis() - t} ms)")
            val first = hits.firstOrNull { it.duration > 60 } ?: return out.append("Không có video để thử.").toString()
            out.appendLine("Video thử: ${first.name}")
            t = System.currentTimeMillis()
            val info = StreamInfo.getInfo(yt, first.url)
            out.appendLine("Lấy luồng: ${System.currentTimeMillis() - t} ms")
            val video = info.videoOnlyStreams
            val audio = info.audioStreams
            val muxed = info.videoStreams
            out.appendLine("Hình riêng: " + video.map { it.getResolution() }.distinct().joinToString().ifEmpty { "không có" })
            out.appendLine("Tiếng riêng: ${audio.size} luồng")
            out.appendLine("Gộp sẵn: " + muxed.map { it.getResolution() }.distinct().joinToString().ifEmpty { "không có" })
            val best = video.firstOrNull { it.getResolution().startsWith("1080") }
                ?: video.firstOrNull { it.getResolution().startsWith("720") }
                ?: video.firstOrNull()
            val sound = audio.maxByOrNull { it.averageBitrate }
            out.appendLine("Tải thử hình ${best?.getResolution() ?: ""}: " + fetch(best, best?.itagItem?.contentLength ?: -1L))
            out.appendLine("Tải thử tiếng: " + fetch(sound, sound?.itagItem?.contentLength ?: -1L))
            for (e in info.errors.take(3)) out.appendLine("Lỗi phụ: ${why(e)}")
        } catch (e: Throwable) {
            out.appendLine("LỖI: ${why(e)}")
            if (net.lastBad.isNotEmpty()) out.appendLine("YouTube trả về: ${net.lastBad}")
        }
        return out.toString().trim()
    }
}
