import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'yt_account.dart';
import 'yt_library.dart';
import 'yt_sync.dart';

/// Đồng bộ YouTube chạy nền: khi thoát app (xuống nền) thì đồng bộ ngay một lần và chỉ giữ chạy ngầm
/// 30 giây, sau đó tắt hẳn; vuốt tắt app thì dừng ngay; mở lại có mạng thì tự đồng bộ.
// [KOTLIN-IOS-5] dịch vụ nền nằm ở android_native/SyncBg.kt
class YtBg with WidgetsBindingObserver {
  YtBg._();
  static final YtBg i = YtBg._();
  static const _ch = MethodChannel('cubix/syncbg');

  /// Công tắc đồng bộ tự động (mặc định bật; chỉ có tác dụng khi đã đăng nhập Google).
  static bool auto = true;

  /// Đã từng đồng bộ thành công = đã đăng nhập.
  static bool loggedIn = false;
  static final ValueNotifier<int> tick = ValueNotifier(0);

  bool _bg = false;
  bool _on = false;
  Timer? _loop;
  Timer? _retry;
  Timer? _debounce;
  bool _started = false;

  /// Thư viện vừa đổi mà chưa đồng bộ; lần đồng bộ thành công gần nhất.
  bool _dirty = false;
  DateTime? _lastOk;

  /// Tự đồng bộ chỉ khi có gì mới hoặc đã hơn 10 phút (khỏi mở trang ẩn mỗi lần chuyển app).
  bool get _due =>
      _dirty || _lastOk == null || DateTime.now().difference(_lastOk!) > const Duration(minutes: 10);

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    auto = p.getBool('yt_auto') ?? true;
    loggedIn = p.getBool('yt_logged') ?? false;
    tick.value++;
  }

  static Future<void> setAuto(bool v) async {
    auto = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool('yt_auto', v);
    tick.value++;
    if (!v) {
      i._stopService();
    } else if (i._bg) {
      i._startService();
    }
  }

  static Future<void> _setLogged(bool v) async {
    if (loggedIn == v) return;
    loggedIn = v;
    final p = await SharedPreferences.getInstance();
    await p.setBool('yt_logged', v);
  }

  void init() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_boot());
  }

  Future<void> _boot() async {
    await load();
    await YtLibrary.instance.load();
    YtLibrary.instance.addListener(_libChanged);
    // Vừa đăng nhập / đổi tài khoản thì đồng bộ luôn.
    YtAccount.i.addListener(() => _soon(const Duration(seconds: 3)));
    // Mở app: đồng bộ một lượt sau khi giao diện đã hiện xong.
    if (loggedIn) _soon(const Duration(seconds: 12));
  }

  void _libChanged() {
    // Thay đổi do chính lượt đồng bộ tạo ra thì bỏ qua.
    if (YtSync.busy) return;
    _dirty = true;
    if (loggedIn) _soon(const Duration(seconds: 4));
  }

  void _soon(Duration after) {
    _debounce?.cancel();
    _debounce = Timer(after, () {
      if (auto && !_bg) unawaited(runOnce());
    });
  }

  /// Chạy một lượt đồng bộ. Trả về dòng tóm tắt.
  static Future<String> runOnce() async {
    if (YtSync.busy) return 'Đang đồng bộ...';
    String msg;
    try {
      if (!await YtAccount.i.hasSession()) {
        msg = 'Chưa đăng nhập Google. Đăng nhập ở mục YouTube rồi đồng bộ.';
      } else {
        await YtLibrary.instance.load();
        msg = await YtAccount.i.withPage((c) async {
          try {
            await c.resume();
            await c.resumeTimers();
          } catch (_) {}
          var m = await YtSync.run(c, YtLibrary.instance);
          // Trang vừa nạp có khi chưa kịp có cấu hình: chờ chút rồi thử lại.
          for (var n = 0; n < 4 && m.contains('chưa sẵn sàng'); n++) {
            await Future<void>.delayed(const Duration(seconds: 1));
            m = await YtSync.run(c, YtLibrary.instance);
          }
          return m;
        });
      }
    } catch (e) {
      msg = 'Đồng bộ lỗi: $e';
    }
    if (msg.contains('Chưa đăng nhập')) {
      await _setLogged(false);
    } else if (!msg.contains('lỗi') && !msg.contains('chưa sẵn sàng') && !msg.contains('Đang đồng bộ')) {
      await _setLogged(true);
      i._dirty = false;
      i._lastOk = DateTime.now();
    }
    // Lỗi (thường do mất mạng): thử lại sau 1 phút, có mạng là tự đồng bộ.
    if (msg.contains('lỗi') && auto && !i._bg) i._scheduleRetry();
    return msg;
  }

  void _scheduleRetry() {
    _retry?.cancel();
    _retry = Timer(const Duration(minutes: 1), () async {
      if (!auto || _bg) return;
      await runOnce();
    });
  }

  Future<void> _startService() async {
    if (_on || !auto || !loggedIn || !_due) return;
    _on = true;
    try {
      await const MethodChannel('cubix/bgaudio').invokeMethod('requestNotif');
    } catch (_) {}
    try {
      await _ch.invokeMethod('show', {'text': 'Thư viện YouTube, đang đồng bộ (tối đa 30 giây)'});
    } catch (_) {}
    // Chỉ chạy nền đúng 30 giây sau khi thoát app: đồng bộ ngay một lần, hết 30 giây thì tắt hẳn
    // (dịch vụ nền, hẹn giờ, thử lại), không còn gì chạy ẩn.
    _loop?.cancel();
    _loop = Timer(const Duration(seconds: 30), () {
      _retry?.cancel();
      _retry = null;
      _stopService();
    });
    final m = await runOnce();
    if (_on) {
      try {
        await _ch.invokeMethod('show', {'text': m.length > 80 ? m.substring(0, 80) : m});
      } catch (_) {}
    }
  }

  void _stopService() {
    _loop?.cancel();
    _loop = null;
    if (_on) {
      _on = false;
      unawaited(_ch.invokeMethod('stop').catchError((_) => null));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _bg = true;
      _startService();
    } else if (state == AppLifecycleState.resumed) {
      final was = _bg;
      _bg = false;
      _stopService();
      // Quay lại app: đồng bộ ngay một lần (có mạng lại thì cập nhật luôn).
      if (was && auto && loggedIn && _due) _soon(const Duration(seconds: 2));
    }
  }
}
