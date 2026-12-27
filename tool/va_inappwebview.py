#!/usr/bin/env python3
"""Vá lỗi sập khi thoát app của flutter_inappwebview_android (chạy sau `flutter pub get`).

InAppWebViewManager.disposeKeepAlive() để lại giá trị null trong bảng keepAliveWebViews;
lúc đóng app, dispose() duyệt bảng đó mà không kiểm tra null -> NullPointerException
"Unable to destroy activity". Tức là đã xem phim (hoặc mở trình phát nổi) rồi bấm Back
thoát app là sập. Bản mới của thư viện đã kiểm tra null; bản đang dùng thì chưa.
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
