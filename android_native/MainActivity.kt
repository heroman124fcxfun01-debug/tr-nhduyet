package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-1] =====
// Chỉ làm một việc: đăng ký ExtRuntime (chạy nguồn phim) vào Flutter.
// Khi làm iOS phải viết lại phần chạy nguồn bằng Swift, xem GHI_CHU_IOS.md.

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        //region [KOTLIN-IOS-1] Chạy nguồn phim
        ExtRuntime.register(this, flutterEngine.dartExecutor.binaryMessenger)
        //endregion [KOTLIN-IOS-1]
        NetSpeed.register(flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-2]
        BgAudio.register(this, flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-3]
    }
}
