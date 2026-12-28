#!/usr/bin/env python3
"""Vá mã Java của flutter_inappwebview_android (chạy sau `flutter pub get`).

1) Lỗi sập khi thoát app.

InAppWebViewManager.disposeKeepAlive() để lại giá trị null trong bảng keepAliveWebViews;
lúc đóng app, dispose() duyệt bảng đó mà không kiểm tra null -> NullPointerException
"Unable to destroy activity". Tức là đã xem phim (hoặc mở trình phát nổi) rồi bấm Back
thoát app là sập. Bản mới của thư viện đã kiểm tra null; bản đang dùng thì chưa.

3) Kho đăng nhập riêng cho YouTube / YouTube Music (xem lib/core/yt_jar.dart): WebView được đánh
dấu dùng profile "cw_youtube" của Android WebView, có cookie và bộ nhớ riêng.

2) Ấn link không phản hồi / trang tải rất chậm khi bật chặn quảng cáo.
Bộ chặn (ContentBlockerHandler) gửi thêm một yêu cầu HEAD tới máy chủ TRƯỚC MỖI tệp
(chờ tối đa 15 + 15 giây) chỉ để đoán loại tệp, dù không luật nào lọc theo loại tệp.
Nó còn trả trang trắng khi chính trang đang mở nằm trong danh sách chặn. Vá:
  - chỉ gửi HEAD khi có luật lọc theo loại tệp;
  - nếu danh sách luật có "dấu" catweb-allow-main-frame (chỉ tab lướt web gắn) thì
    không chặn câm trang chính: phần Dart tự quyết và báo cho người dùng.
"""
import glob
import os
import re
import sys

cache = os.environ.get("PUB_CACHE") or os.path.expanduser("~/.pub-cache")
files = glob.glob(
    cache + "/hosted/pub.dev/flutter_inappwebview_android-*/android/src/main/java/"
    "com/pichillilorenzo/flutter_inappwebview_android/webview/InAppWebViewManager.java"
)
if not files:
    sys.exit("::error::Không thấy InAppWebViewManager.java để vá")

loop = re.compile(
    r"(for \(FlutterWebView flutterWebView : flutterWebViews\) \{)(\s*)"
    r"(String keepAliveId = flutterWebView\.keepAliveId;)"
)
# Chỉ xét đúng vòng lặp trong dispose(): file còn chỗ kiểm tra null khác (disposeKeepAlive).
done = re.compile(
    r"for \(FlutterWebView flutterWebView : flutterWebViews\) \{\s*if \(flutterWebView [!=]= null\)"
)
for f in files:
    with open(f, encoding="utf-8") as fh:
        src = fh.read()
    if done.search(src):
        print("không cần vá:", f)
        continue
    out, n = loop.subn(r"\1\2if (flutterWebView == null) continue;\2\3", src)
    if n != 1:
        sys.exit("::error::Mã thư viện đã đổi, không vá được: " + f)
    with open(f, "w", encoding="utf-8") as fh:
        fh.write(out)
    print("đã vá:", f)


# ----------------------------------------------------------- bộ chặn nội dung
handlers = glob.glob(
    cache + "/hosted/pub.dev/flutter_inappwebview_android-*/android/src/main/java/"
    "com/pichillilorenzo/flutter_inappwebview_android/content_blocker/ContentBlockerHandler.java"
)
if not handlers:
    sys.exit("::error::Không thấy ContentBlockerHandler.java để vá")

head_old = re.compile(
    r"ContentBlockerTriggerResourceType responseResourceType = getResourceTypeFromUrl\(request\);"
)
# Luật không ghi loại tệp thì thư viện hiểu là "mọi loại" (không phải danh sách rỗng), nên chỉ luật có
# danh sách ngắn hơn đủ bộ mới thật sự lọc theo loại.
COND_OLD = "if (!blocker.getTrigger().getResourceType().isEmpty()) {"
COND = "if (blocker.getTrigger().getResourceType().size() < ContentBlockerTriggerResourceType.values().length) {"
head_new = (
    "// [Catweb] Chỉ hỏi máy chủ (HEAD) khi có luật lọc theo loại tệp.\n"
    "        ContentBlockerTriggerResourceType responseResourceType = ContentBlockerTriggerResourceType.RAW;\n"
    "        for (ContentBlocker blocker : ruleList) {\n"
    "            " + COND + "\n"
    "                responseResourceType = getResourceTypeFromUrl(request);\n"
    "                break;\n"
    "            }\n"
    "        }"
)
block_old = re.compile(r'(case BLOCK:)(\s*)(return new WebResourceResponse\("", "", null\);)')
block_new = (
    r"\1\2// [Catweb] Tab lướt web: không trả trang trắng cho trang chính, Dart sẽ báo.\2"
    r"if (request.isForMainFrame() && catwebAllowsMainFrame(ruleListCopy)) break;\2\3"
)
helper = (
    "    // [Catweb] Luật đánh dấu do tab lướt web thêm vào.\n"
    "    private static boolean catwebAllowsMainFrame(List<ContentBlocker> rules) {\n"
    "        for (ContentBlocker rule : rules) {\n"
    '            if ("catweb-allow-main-frame".equals(rule.getTrigger().getUrlFilter())) return true;\n'
    "        }\n"
    "        return false;\n"
    "    }\n\n"
    "    public ContentBlockerTriggerResourceType getResourceTypeFromUrl("
)
anchor = "    public ContentBlockerTriggerResourceType getResourceTypeFromUrl("
for f in handlers:
    with open(f, encoding="utf-8") as fh:
        src = fh.read()
    if "[Catweb]" in src:
        # Bộ nhớ đệm của CI có thể còn bản vá cũ: sửa lại điều kiện.
        if COND_OLD in src:
            with open(f, "w", encoding="utf-8") as fh:
                fh.write(src.replace(COND_OLD, COND))
            print("đã vá lại:", f)
        elif COND in src:
            print("đã vá từ trước:", f)
        else:
            sys.exit("::error::Bản vá cũ không nhận ra được: " + f)
        continue
    out, n1 = head_old.subn(lambda m: head_new, src)
    out, n2 = block_old.subn(block_new, out)
    if n1 != 1 or n2 != 1 or out.count(anchor) != 1:
        sys.exit("::error::Mã thư viện đã đổi, không vá được: " + f)
    out = out.replace(anchor, helper)
    with open(f, "w", encoding="utf-8") as fh:
        fh.write(out)
    print("đã vá:", f)


# ----------------------------------------------------------- kho đăng nhập riêng của YouTube
JAR_MARK = "[Catweb-jar]"


def patch(name, edits):
    """Chèn [edits] = (mẫu regex, đoạn thay) vào tệp Java [name]; đã vá thì bỏ qua."""
    found = glob.glob(
        cache + "/hosted/pub.dev/flutter_inappwebview_android-*/android/src/main/java/"
        "com/pichillilorenzo/flutter_inappwebview_android/" + name
    )
    if not found:
        sys.exit("::error::Không thấy tệp để vá: " + name)
    for f in found:
        with open(f, encoding="utf-8") as fh:
            src = fh.read()
        if JAR_MARK in src:
            print("đã vá từ trước:", f)
            continue
        for pattern, add in edits:
            src, n = re.subn(pattern, lambda m: add(m.group(0)), src)
            if n != 1:
                sys.exit("::error::Mã thư viện đã đổi, không vá được: " + f + " (" + pattern + ")")
        with open(f, "w", encoding="utf-8") as fh:
            fh.write(src)
        print("đã vá:", f)


patch("webview/in_app_webview/InAppWebViewSettings.java", [
    (r"public Boolean incognito = false;",
     lambda old: old + "\n  public Boolean cwYoutube = false; // " + JAR_MARK),
    (r'case "incognito":',
     lambda old: 'case "sharedCookiesEnabled": // ' + JAR_MARK + " Dart mượn ô này (chỉ iOS dùng) làm dấu.\n"
                 "          cwYoutube = (Boolean) value;\n"
                 "          break;\n"
                 "        " + old),
])

patch("webview/in_app_webview/FlutterWebView.java", [
    (r"webView = new InAppWebView\(context, plugin, id, windowId, customSettings, contextMenu,\s*"
     r"customSettings\.useHybridComposition \? null : plugin\.flutterView, userScripts\);",
     lambda old: old + "\n"
                 "    // " + JAR_MARK + " Phải đặt profile trước khi WebView được dùng.\n"
                 "    if (customSettings.cwYoutube\n"
                 "            && androidx.webkit.WebViewFeature.isFeatureSupported(androidx.webkit.WebViewFeature.MULTI_PROFILE)) {\n"
                 '      androidx.webkit.ProfileStore.getInstance().getOrCreateProfile("cw_youtube");\n'
                 '      androidx.webkit.WebViewCompat.setProfile(webView, "cw_youtube");\n'
                 "    }"),
])

COOKIE_CALLS = """  // [Catweb-jar] Đọc và xoá kho đăng nhập riêng của YouTube / YouTube Music.
  private void catwebJar(@NonNull MethodCall call, @NonNull final MethodChannel.Result result) {
    boolean ok = WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE);
    if ("cwSupported".equals(call.method)) {
      result.success(ok);
      return;
    }
    if (!ok) {
      result.success(null);
      return;
    }
    androidx.webkit.Profile profile = androidx.webkit.ProfileStore.getInstance().getOrCreateProfile("cw_youtube");
    final CookieManager jar = profile.getCookieManager();
    if ("cwCookies".equals(call.method)) {
      result.success(jar.getCookie((String) call.argument("url")));
    } else if ("cwClear".equals(call.method)) {
      profile.getWebStorage().deleteAllData();
      jar.removeAllCookies(new ValueCallback<Boolean>() {
        @Override
        public void onReceiveValue(Boolean done) {
          jar.flush();
          result.success(true);
        }
      });
    } else {
      result.notImplemented();
    }
  }

"""

patch("MyCookieManager.java", [
    (r"init\(\);\s*switch \(call\.method\) \{",
     lambda old: "if (call.method.startsWith(\"cw\")) { // " + JAR_MARK + "\n"
                 "      catwebJar(call, result);\n"
                 "      return;\n"
                 "    }\n"
                 "    " + old),
    (r"  /\*\*\n   \* Instantiating CookieManager",
     lambda old: COOKIE_CALLS + old),
])
