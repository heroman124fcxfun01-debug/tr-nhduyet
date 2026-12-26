package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-5] =====
// Chạy tiện ích nguồn phim kiểu VBook trong WebView ẩn (kênh cubix/ext).
// Khi làm iOS phải viết lại bằng Swift, xem GHI_CHU_IOS.md cùng thư mục.
// Mã này chép nguyên từ Booknew (ExtRuntime.kt), chỉ đổi package và tên kênh.

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.URL
import java.net.URLEncoder
import java.util.concurrent.Callable
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.CountDownLatch
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.zip.GZIPInputStream
import kotlin.concurrent.thread

/**
 * Chạy script tiện ích kiểu VBook. Script gọi `fetch` đồng bộ nên phải dùng cầu
 * JavascriptInterface. Script là mã của bên thứ ba: WebView chạy nó bị chặn mạng,
 * mọi truy cập đi qua cầu này và chỉ tới địa chỉ công khai.
 */
class ExtRuntime private constructor(private val activity: Activity) {
    companion object {
        //region [KOTLIN-IOS-1] Trang giữ tài khoản người dùng (xem isAccountHost)
        private val ACCOUNT_HOSTS = Regex(
            "(^|\\.)(google(\\.[a-z]{2,3}){1,2}|youtube\\.com|youtube-nocookie\\.com|youtu\\.be|gmail\\.com|" +
                "googlemail\\.com|facebook\\.com|zalo\\.me|apple\\.com|icloud\\.com|microsoft\\.com|live\\.com)\\.?$")
        //endregion

        fun register(activity: Activity, messenger: BinaryMessenger) {
            val runtime = ExtRuntime(activity)
            MethodChannel(messenger, "cubix/ext").setMethodCallHandler { call, result ->
                when (call.method) {
                    "run" -> runtime.run(
                        call.argument<String>("extId") ?: "ext",
                        call.argument<String>("source") ?: "",
                        call.argument<String>("runtime") ?: "",
                        call.argument<String>("script") ?: "",
                        result,
                    )
                    "prefetch" -> runtime.prefetch(
                        call.argument<String>("url") ?: "",
                        call.argument<String>("source") ?: "",
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
        }

        private const val MAX_BYTES = 8 * 1024 * 1024
        private const val AGENT =
            "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36"

        fun isPublic(url: String): Boolean = try {
            val u = URL(url)
            (u.protocol == "http" || u.protocol == "https") &&
                InetAddress.getAllByName(u.host).all {
                    !(it.isLoopbackAddress || it.isSiteLocalAddress || it.isLinkLocalAddress ||
                        it.isAnyLocalAddress || it.isMulticastAddress)
                }
        } catch (e: Exception) {
            false
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var runner: WebView? = null
    private var ready = false
    @Volatile private var extId = "ext"
    @Volatile private var sourceHost = ""

    // Trình duyệt ẩn cho Engine.newBrowser()
    private var browser: WebView? = null
    @Volatile private var pageLatch: CountDownLatch? = null
    private val requested = java.util.Collections.synchronizedList(mutableListOf<String>())

    // Trang đã gửi yêu cầu trước (địa chỉ -> phản hồi), mỗi trang dùng một lần.
    private val ahead = ConcurrentHashMap<String, FutureTask<JSONObject>>()
    private val aheadOrder = ConcurrentLinkedQueue<String>()

    private fun hostOf(url: String): String =
        try { URL(url).host.removePrefix("www.") } catch (e: Exception) { "" }

    //region [KOTLIN-IOS-5] Tải trước trang (lệnh prefetch)
    /** Tải trước một trang. Số luồng và khoảng cách do phía Dart điều khiển. */
    fun prefetch(url: String, source: String, result: MethodChannel.Result) {
        val host = hostOf(source)
        val task = FutureTask(Callable { request(JSONObject().put("url", url), host) })
        if (ahead.putIfAbsent(url, task) != null) {
            result.success(null)
            return
        }
        aheadOrder.add(url)
        // Chỉ giữ 30 trang gần nhất cho đỡ tốn RAM.
        while (aheadOrder.size > 30) ahead.remove(aheadOrder.poll() ?: break)
        thread {
            task.run()
            main.post { result.success(null) }
        }
    }
    //endregion [KOTLIN-IOS-5]

    //region [KOTLIN-IOS-5] Dùng lại trang đã tải trước
    /** Lấy trang đã tải trước, chỉ cho yêu cầu GET không kèm gì riêng. */
    private fun prefetched(req: JSONObject): JSONObject? {
        val plain = req.optString("method", "GET").equals("GET", true) &&
            !req.has("body") && (req.optJSONObject("headers")?.length() ?: 0) == 0
        if (!plain) return null
        val url = req.getString("url")
        val task = ahead.remove(url) ?: return null
        aheadOrder.remove(url)
        return try {
            task.get(40, TimeUnit.SECONDS).takeIf { it.optInt("status") == 200 }
        } catch (e: Exception) {
            null
        }
    }
    //endregion [KOTLIN-IOS-5]

    private fun blocked() =
        WebResourceResponse("text/plain", "utf-8", ByteArrayInputStream(ByteArray(0)))

    @SuppressLint("SetJavaScriptEnabled")
    private fun createRunner(runtimeJs: String, then: () -> Unit) {
        val web = WebView(activity)
        web.settings.javaScriptEnabled = true
        web.settings.blockNetworkLoads = true
        web.settings.allowFileAccess = false
        web.settings.allowContentAccess = false
        web.addJavascriptInterface(Bridge(), "Native")
        web.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView, url: String) {
                if (ready) return
                ready = true
                view.evaluateJavascript(runtimeJs) { then() }
            }

            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest) = blocked()

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) = true
        }
        runner = web
        ready = false
        web.loadDataWithBaseURL("https://ext.invalid/", "<html><body></body></html>", "text/html", "utf-8", null)
    }

    fun run(id: String, source: String, runtimeJs: String, script: String, result: MethodChannel.Result) {
        extId = id
        sourceHost = hostOf(source)
        var done = false
        val timeout = Runnable {
            if (!done) {
                done = true
                runner?.destroy()
                runner = null
                result.error("ext", "Tiện ích chạy quá 2 phút, đã dừng.", null)
            }
        }
        main.postDelayed(timeout, 120_000)
        val exec = {
            runner?.evaluateJavascript(script) { raw ->
                if (!done) {
                    done = true
                    main.removeCallbacks(timeout)
                    val value = JSONTokener(raw ?: "null").nextValue()
                    if (value is String) result.success(value)
                    else result.error("ext", "Script tiện ích bị lỗi cú pháp.", null)
                }
            }
            Unit
        }
        if (runner == null) createRunner(runtimeJs, exec) else exec()
    }

    private fun sameSite(host: String, source: String = sourceHost): Boolean {
        val h = host.removePrefix("www.")
        return source.isNotEmpty() && (h == source || h.endsWith(".$source"))
    }

    //region [KOTLIN-IOS-1] Tiện ích là mã bên thứ ba: không được đụng tới trang giữ tài khoản
    // Kho cookie của WebView dùng chung cả app: không chặn thì tiện ích khai nguồn là youtube.com hay
    // google.com sẽ lấy được phiên đăng nhập Google. Bản Dart tương ứng: isAccountSite (lib/core/cookies.dart).
    private fun isAccountHost(host: String): Boolean = ACCOUNT_HOSTS.containsMatchIn(host.lowercase())

    private fun isAccountUrl(url: String?): Boolean =
        isAccountHost(try { URL(url ?: "").host } catch (e: Exception) { "" })

    private fun cookieAllowed(host: String, source: String = sourceHost): Boolean =
        sameSite(host, source) && !isAccountHost(host)
    //endregion

    private fun request(req: JSONObject, source: String): JSONObject {
        var url = req.getString("url")
        var method = req.optString("method", "GET").uppercase()
        var body: ByteArray? = if (req.has("body")) req.getString("body").toByteArray() else null
        val headers = req.optJSONObject("headers") ?: JSONObject()
        for (hop in 0..6) {
            if (!isPublic(url)) throw IllegalArgumentException("Địa chỉ không được phép: $url")
            val u = URL(url)
            val c = u.openConnection() as HttpURLConnection
            c.instanceFollowRedirects = false
            c.connectTimeout = 15_000
            c.readTimeout = 20_000
            c.requestMethod = method
            c.setRequestProperty("User-Agent", AGENT)
            c.setRequestProperty("Accept-Language", "vi-VN,vi;q=0.9,en;q=0.8")
            for (key in headers.keys()) {
                if (!key.equals("accept-encoding", true)) {
                    c.setRequestProperty(key, headers.getString(key))
                }
            }
            // Cookie chỉ gửi cho đúng trang của tiện ích.
            val cookies = if (cookieAllowed(u.host, source)) CookieManager.getInstance().getCookie(url) else null
            if (cookies != null && c.getRequestProperty("Cookie") == null) {
                c.setRequestProperty("Cookie", cookies)
            }
            if (body != null && method != "GET" && method != "HEAD") {
                c.doOutput = true
                c.outputStream.use { it.write(body) }
            }
            val status = c.responseCode
            if (cookieAllowed(u.host, source)) {
                c.headerFields.entries
                    .filter { it.key?.equals("set-cookie", true) == true }
                    .forEach { e -> e.value.forEach { CookieManager.getInstance().setCookie(url, it) } }
            }
            val location = c.getHeaderField("Location")
            if (status in 300..399 && location != null) {
                url = URL(u, location).toString()
                if (status != 307 && status != 308) {
                    method = "GET"
                    body = null
                }
                c.disconnect()
                continue
            }
            var stream = if (status >= 400) c.errorStream else c.inputStream
            if (stream != null && "gzip".equals(c.contentEncoding, true)) stream = GZIPInputStream(stream)
            val out = ByteArrayOutputStream()
            stream?.use {
                val buffer = ByteArray(16 * 1024)
                while (true) {
                    val n = it.read(buffer)
                    if (n < 0) break
                    out.write(buffer, 0, n)
                    if (out.size() > MAX_BYTES) throw IllegalStateException("Trang vượt quá 8 MB")
                }
            }
            val resHeaders = JSONObject()
            c.headerFields.forEach { (k, v) -> if (k != null) resHeaders.put(k.lowercase(), v.joinToString(", ")) }
            return JSONObject()
                .put("status", status)
                .put("url", url)
                .put("headers", resHeaders)
                .put("cookie", cookies ?: "")
                .put("body", Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP))
        }
        throw IllegalStateException("Chuyển hướng quá nhiều lần")
    }

    inner class Bridge {
        @JavascriptInterface
        fun http(json: String): String = try {
            val req = JSONObject(json)
            (prefetched(req) ?: request(req, sourceHost)).toString()
        } catch (e: Exception) {
            JSONObject().put("status", 0).put("error", e.message ?: "Lỗi mạng").toString()
        }

        @JavascriptInterface
        fun sleep(ms: Int) = Thread.sleep(ms.coerceIn(0, 10_000).toLong())

        @JavascriptInterface
        fun encode(text: String, charset: String): String = URLEncoder.encode(text, charset)

        @JavascriptInterface
        fun storageGet(key: String): String? =
            activity.getSharedPreferences("ext_$extId", Context.MODE_PRIVATE).getString(key, null)

        @JavascriptInterface
        fun storageSet(key: String, value: String?) {
            val edit = activity.getSharedPreferences("ext_$extId", Context.MODE_PRIVATE).edit()
            if (value == null) edit.remove(key) else edit.putString(key, value)
            edit.apply()
        }

        @JavascriptInterface
        fun storageClear() =
            activity.getSharedPreferences("ext_$extId", Context.MODE_PRIVATE).edit().clear().apply()

        @JavascriptInterface
        fun cookie(url: String): String {
            val host = try { URL(url).host } catch (e: Exception) { return "" }
            return if (cookieAllowed(host)) CookieManager.getInstance().getCookie(url) ?: "" else ""
        }

        /** Trả về HTML trang sau khi trình duyệt ẩn tải/chạy xong. */
        @JavascriptInterface
        fun browser(op: String, arg: String, timeout: Int): String {
            val limit = timeout.coerceIn(1000, 30_000).toLong()
            return try {
                when (op) {
                    "launch" -> {
                        if (!isPublic(arg) || isAccountUrl(arg)) return ""
                        val latch = CountDownLatch(1)
                        pageLatch = latch
                        requested.clear()
                        main.post { openBrowser().loadUrl(arg) }
                        latch.await(limit, TimeUnit.MILLISECONDS)
                        Thread.sleep(1200)
                        pageHtml()
                    }
                    "html" -> pageHtml()
                    "js" -> {
                        main.post { browser?.let { if (!isAccountUrl(it.url)) it.evaluateJavascript(arg, null) } }
                        Thread.sleep(limit.coerceAtMost(5000))
                        pageHtml()
                    }
                    "urls" -> synchronized(requested) { JSONArray(requested.toList()).toString() }
                    "close" -> {
                        main.post {
                            browser?.destroy()
                            browser = null
                        }
                        ""
                    }
                    else -> ""
                }
            } catch (e: Exception) {
                ""
            }
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun openBrowser(): WebView = browser ?: WebView(activity).also { web ->
        web.settings.javaScriptEnabled = true
        web.settings.domStorageEnabled = true
        web.settings.blockNetworkImage = true
        web.settings.allowFileAccess = false
        web.settings.allowContentAccess = false
        web.layout(0, 0, 1080, 2200)
        web.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView, url: String) {
                pageLatch?.countDown()
            }

            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? {
                val url = request.url.toString()
                requested.add(url)
                // Không cho trình duyệt ẩn mở trang tài khoản làm trang chính.
                val account = request.isForMainFrame && isAccountHost(request.url.host ?: "")
                return if (url.startsWith("http") && (account || !isPublic(url))) blocked() else null
            }
        }
        browser = web
    }

    private fun pageHtml(): String {
        val latch = CountDownLatch(1)
        var html = ""
        main.post {
            val web = browser
            if (web == null || isAccountUrl(web.url)) latch.countDown()
            else web.evaluateJavascript("document.documentElement.outerHTML") { raw ->
                html = JSONTokener(raw ?: "null").nextValue() as? String ?: ""
                latch.countDown()
            }
        }
        latch.await(10, TimeUnit.SECONDS)
        return html
    }
}
