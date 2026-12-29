import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/online.dart';
import '../../macro/youtube/yt_account.dart';
import 'ytm_session.dart';
import 'ytm_store.dart';

/// Tự đồng bộ thư viện YouTube Music với tài khoản: chỉ khi app đang mở trên màn hình và có mạng.
/// Rời app là ngừng, không chạy nền; mở lại app thì tự đồng bộ.
class YtmSync with WidgetsBindingObserver {
  YtmSync._();
  static final YtmSync i = YtmSync._();

  /// Công tắc trong Cài đặt (mặc định bật; chỉ có tác dụng khi đã đăng nhập).
  static bool auto = true;
  static final ValueNotifier<int> tick = ValueNotifier(0);

  bool _bg = false;
  bool _started = false;
  Timer? _next;
  DateTime? _lastOk;

  static Future<void> setAuto(bool v) async {
    auto = v;
    tick.value++;
    if (v) {
      i._soon(const Duration(seconds: 2));
    } else {
      i._next?.cancel();
    }
    final p = await SharedPreferences.getInstance();
    await p.setBool('ytm_auto', v);
  }

  void init() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_boot());
  }

  Future<void> _boot() async {
    final p = await SharedPreferences.getInstance();
    auto = p.getBool('ytm_auto') ?? true;
    tick.value++;
    // Vừa đăng nhập / đổi tài khoản thì đồng bộ luôn.
    YtAccount.i.addListener(_accountChanged);
    YtmSession.i.addListener(_accountChanged);
    // Mở app: đồng bộ một lượt sau khi giao diện đã hiện xong.
    _soon(const Duration(seconds: 10));
  }

  void _accountChanged() {
    _lastOk = null;
    _soon(const Duration(seconds: 3));
  }

  void _soon(Duration after) {
    _next?.cancel();
    if (_bg || !auto) return;
    _next = Timer(after, () => unawaited(_run()));
  }

  Future<void> _run() async {
    if (_bg || !auto) return;
    if (!await hasNetwork()) {
      _soon(const Duration(seconds: 20));
      return;
    }
    final st = YtmStore.i;
    await st.refreshSession();
    if (_bg || !auto) return;
    if (st.signedIn == null || st.loadingLibrary) {
      _soon(const Duration(seconds: 5));
      return;
    }
    if (st.signedIn != true) return;
    await st.loadLibrary(force: true);
    if (st.libraryError.isEmpty) {
      _lastOk = DateTime.now();
    } else {
      _soon(const Duration(minutes: 1));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _bg = true;
      _next?.cancel();
    } else if (state == AppLifecycleState.resumed && _bg) {
      _bg = false;
      final last = _lastOk;
      if (last == null || DateTime.now().difference(last) > const Duration(minutes: 10)) {
        _soon(const Duration(seconds: 2));
      }
    }
  }
}
