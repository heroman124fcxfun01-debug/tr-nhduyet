package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-1] =====
// Chỉ làm một việc: đăng ký ExtRuntime (chạy nguồn phim) vào Flutter.
// Khi làm iOS phải viết lại phần chạy nguồn bằng Swift, xem GHI_CHU_IOS.md.

import android.app.PictureInPictureParams
import android.os.Build
import android.util.Rational
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    //region [KOTLIN-IOS-4] Tốc độ làm mới cao (90/120Hz)
    // Android mặc định để ứng dụng chạy 60Hz; xin chế độ màn hình có tần số quét cao nhất cùng độ phân giải.
    // iOS (ProMotion): đặt CADisableMinimumFrameDurationOnPhone = true trong Info.plist, không cần Swift.
    @Suppress("DEPRECATION")
    private fun applyHighRefresh() {
        if (Build.VERSION.SDK_INT < 23) return
        try {
            val d = windowManager.defaultDisplay
            val cur = d.mode
            val best = d.supportedModes
                .filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
                .maxByOrNull { it.refreshRate } ?: return
            val lp = window.attributes
            lp.preferredDisplayModeId = best.modeId
            if (Build.VERSION.SDK_INT >= 30) lp.preferredRefreshRate = best.refreshRate
            window.attributes = lp
        } catch (e: Exception) {
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyHighRefresh()
    }

    override fun onResume() {
        super.onResume()
        applyHighRefresh()
    }
    //endregion [KOTLIN-IOS-4]

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        //region [KOTLIN-IOS-1] Chạy nguồn phim
        ExtRuntime.register(this, flutterEngine.dartExecutor.binaryMessenger)
        //endregion [KOTLIN-IOS-1]
        NetSpeed.register(flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-2]
        BgAudio.register(this, flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-3]
        SyncBg.register(this, flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-5]
        //region [KOTLIN-IOS-6] Hình trong hình (PiP)
        // Thu cả cửa sổ app thành khung nhỏ nổi (Android 8+). iOS: WKWebView bật allowsPictureInPictureMediaPlayback,
        // không cần Swift riêng.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cubix/pip")
            .setMethodCallHandler { call, result ->
                if (call.method == "enter") {
                    if (Build.VERSION.SDK_INT >= 26) {
                        try {
                            enterPictureInPictureMode(
                                PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build()
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
        //endregion [KOTLIN-IOS-6]
    }
}
