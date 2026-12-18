package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-2] =====
// Đọc tổng số byte app đã tải về (gồm cả WebView) để Dart tính tốc độ mạng.
// iOS: dùng getifaddrs đọc ifi_ibytes của en0/pdp_ip0, hoặc URLSession metrics.

import android.net.TrafficStats
import android.os.Process
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

//region [KOTLIN-IOS-2] Tốc độ mạng
object NetSpeed {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "cubix/net").setMethodCallHandler { call, result ->
            if (call.method == "rx") {
                val v = TrafficStats.getUidRxBytes(Process.myUid())
                result.success(if (v == TrafficStats.UNSUPPORTED.toLong()) -1L else v)
            } else {
                result.notImplemented()
            }
        }
    }
}
//endregion [KOTLIN-IOS-2]
