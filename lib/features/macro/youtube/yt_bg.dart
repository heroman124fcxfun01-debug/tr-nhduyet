import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/online.dart';
import 'yt_account.dart';
import 'yt_library.dart';
import 'yt_sync.dart';

/// Tự đồng bộ YouTube: chỉ chạy khi app đang mở trên màn hình và có mạng. Rời app là ngừng
/// (không có dịch vụ chạy nền); mở lại app thì tự đồng bộ.
class YtBg with WidgetsBindingObserver {
  YtBg._();
  static final YtBg i = YtBg._();

  /// Công tắc đồng bộ tự động (mặc định bật; chỉ có tác dụng khi đã đăng nhập Google).
  static bool auto = true;

  /// Đã từng đồng bộ thành công = đã đăng nhập.
  static bool loggedIn = false;
  static final ValueNotifier<int> tick = ValueNotifier(0);

  bool _bg = false;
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
    if (v) {
      i._soon(const Duration(seconds: 2));
    } else {
      i._cancelTimers();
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

  void _cancelTimers() {
    _debounce?.cancel();
    _retry?.cancel();
  }

  void _soon(Duration after) {
    _debounce?.cancel();
    if (_bg) return;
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
      } else if (!await hasNetwork()) {
        // Chưa có mạng: khi app còn đang mở thì lát nữa thử lại.
        if (auto && !i._bg) i._scheduleRetry(const Duration(seconds: 20));
        return 'Chưa có mạng. Có mạng app sẽ tự đồng bộ.';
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
    } else if (msg == YtSync.stopped) {
      // Dừng giữa chừng vì rời app: lần mở sau làm tiếp.
      i._dirty = true;
    } else if (!msg.contains('lỗi') && !msg.contains('chưa sẵn sàng') && !msg.contains('Đang đồng bộ')) {
      await _setLogged(true);
      i._dirty = false;
      i._lastOk = DateTime.now();
    }
    // Lỗi (thường do mất mạng): thử lại sau 1 phút, chỉ khi app đang mở.
    if (msg.contains('lỗi') && auto && !i._bg) i._scheduleRetry(const Duration(minutes: 1));
    return msg;
  }

  void _scheduleRetry(Duration after) {
    _retry?.cancel();
    _retry = Timer(after, () async {
      if (!auto || _bg) return;
      await runOnce();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _bg = true;
      YtSync.stop = true;
      _cancelTimers();
    } else if (state == AppLifecycleState.resumed) {
      final was = _bg;
      _bg = false;
      YtSync.stop = false;
      // Quay lại app: đồng bộ ngay một lần (có mạng lại thì cập nhật luôn).
      if (was && auto && loggedIn && _due) _soon(const Duration(seconds: 2));
    }
  }
}
