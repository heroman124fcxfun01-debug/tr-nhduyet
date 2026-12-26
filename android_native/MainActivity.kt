package com.cubix.cubix

// ===== MÃ KOTLIN (CHỈ ANDROID) [KOTLIN-IOS-1] =====
// Chỉ làm một việc: đăng ký ExtRuntime (chạy nguồn phim) vào Flutter.
// Khi làm iOS phải viết lại phần chạy nguồn bằng Swift, xem GHI_CHU_IOS.md.

import android.app.PictureInPictureParams
import android.content.res.Configuration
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

    //region [KOTLIN-IOS-6] PiP: tiện ích và vòng đời
    private var pipChannel: MethodChannel? = null
    private var pipAuto = false
    private var started = false

    private fun pipParams(video: Boolean): PictureInPictureParams.Builder {
        val (w, h) = if (video) YtPlayer.aspect() else 16 to 9
        // Android chỉ nhận tỉ lệ trong khoảng 1:2.39 đến 2.39:1.
        val ratio = w.toDouble() / h
        val r = when {
            ratio > 2.38 -> Rational(238, 100)
            ratio < 0.42 -> Rational(42, 100)
            else -> Rational(w, h)
        }
        return PictureInPictureParams.Builder().setAspectRatio(r)
    }

    private fun enterPip(video: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < 26) return false
        return try {
            enterPictureInPictureMode(pipParams(video).build())
        } catch (e: Exception) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (pipAuto && Build.VERSION.SDK_INT in 26..30 && YtPlayer.isPlaying()) enterPip(true)
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(inPip, newConfig)
        pipChannel?.invokeMethod("changed", inPip)
        // Đóng khung nhỏ (nút X) thì dừng phát.
        if (!inPip && !started) YtPlayer.pause()
    }

    override fun onStart() {
        super.onStart()
        started = true
        YtPlayer.setVisible(true) // [KOTLIN-IOS-9]
    }

    override fun onStop() {
        started = false
        YtPlayer.setVisible(false) // [KOTLIN-IOS-9]
        super.onStop()
    }

    override fun onDestroy() {
        if (isFinishing) YtPlayer.release() // [KOTLIN-IOS-9]
        super.onDestroy()
    }
    //endregion [KOTLIN-IOS-6]

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        //region [KOTLIN-IOS-1] Chạy nguồn phim
        ExtRuntime.register(this, flutterEngine.dartExecutor.binaryMessenger)
        //endregion [KOTLIN-IOS-1]
        NetSpeed.register(flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-2]
        YtExtract.register(flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-8]
        YtPlayer.register(this, flutterEngine) // [KOTLIN-IOS-9]
        BgAudio.register(this, flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-3]
        SyncBg.register(this, flutterEngine.dartExecutor.binaryMessenger) // [KOTLIN-IOS-5]
        //region [KOTLIN-IOS-6] Hình trong hình (PiP)
        // Thu cả cửa sổ app thành khung nhỏ nổi (Android 8+). iOS: WKWebView bật allowsPictureInPictureMediaPlayback;
        // trình phát YouTube riêng dùng AVPictureInPictureController.
        val pip = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cubix/pip")
        pipChannel = pip
        pip.setMethodCallHandler { call, result ->
            when (call.method) {
                "enter" -> result.success(enterPip(call.argument<Boolean>("video") == true))
                // Đang xem toàn màn hình trình phát riêng: rời app thì tự thu thành khung nhỏ.
                "auto" -> {
                    pipAuto = call.argument<Boolean>("on") == true
                    if (Build.VERSION.SDK_INT >= 31) {
                        try {
                            setPictureInPictureParams(pipParams(true).setAutoEnterEnabled(pipAuto).build())
                        } catch (e: Exception) {
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        //endregion [KOTLIN-IOS-6]
        //region [KOTLIN-IOS-7] Chặn chụp màn hình / ẩn khung xem gần đây cho tab riêng tư
        // Bật FLAG_SECURE: ảnh chụp màn hình bị chặn và app hiện màn đen trong danh sách ứng dụng gần đây.
        // iOS: không có tương đương trực tiếp; phủ một lớp mờ lên cửa sổ khi app mất focus
        // (applicationWillResignActive) là đủ, viết ở AppDelegate.swift.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cubix/secure")
            .setMethodCallHandler { call, result ->
                if (call.method == "set") {
                    val on = call.arguments as? Boolean ?: false
                    runOnUiThread {
                        if (on) {
                            window.setFlags(
                                android.view.WindowManager.LayoutParams.FLAG_SECURE,
                                android.view.WindowManager.LayoutParams.FLAG_SECURE
                            )
                        } else {
                            window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
        //endregion [KOTLIN-IOS-7]
    }
}
