/// Chuyển trang trong lướt web: trang trượt sang thay vì hiện ra đột ngột.
///
/// Không trượt thẳng khung web (nằm trên Flutter theo kiểu ghép lai, mỗi khung hình phải ghép lại cả
/// trang nên khựng): chụp trang đang rời, đè ảnh đó lên trong lúc trang mới tải, trang mới vẽ xong thì
/// chụp nốt rồi cho hai tấm ảnh trượt.
///
/// Không dính Flutter nên thử được bằng Dart thuần.
library;

import 'dart:async';

enum SlidePhase {
  idle,

  /// Ảnh trang cũ đè lên trang thật đang tải.
  cover,

  /// Hai tấm ảnh đang trượt; trang thật tạm không vẽ.
  slide,

  /// Trượt xong: giữ ảnh trang mới thêm chút cho trang thật hiện lại khỏi chớp.
  settle,
}

class PageSlideCore {
  PageSlideCore({
    required this.shoot,
    required this.changed,
    this.armFor = const Duration(seconds: 3),
    this.giveUp = const Duration(seconds: 4),
    this.paint = const Duration(milliseconds: 160),
    this.linger = const Duration(milliseconds: 120),
  });

  /// Chụp trang của [who] và giải mã sẵn ảnh; null = không chụp được.
  final Future<Object?> Function(Object who) shoot;

  /// Gọi khi cần vẽ lại.
  final void Function() changed;

  /// Đã chụp sẵn mà quá chừng này trang không chuyển thì bỏ.
  final Duration armFor;

  /// Trang mới lâu quá không vẽ thì gỡ ảnh đè, khỏi tưởng máy đơ.
  final Duration giveUp;

  /// Trang mới vừa hiện: chờ nó vẽ thêm chừng này rồi mới chụp.
  final Duration paint;
  final Duration linger;

  SlidePhase _phase = SlidePhase.idle;
  Object? _owner, _from, _to;
  bool _back = false, _live = false, _shooting = false;
  Object? _armWho, _armShot;
  bool _armBack = false, _armHistory = false;
  Timer? _armT, _t;
  int _gen = 0;

  SlidePhase get phase => _phase;
  Object? get owner => _owner;

  /// Ảnh trang đang rời và ảnh trang đang tới (null = nền trơn).
  Object? get from => _from;
  Object? get to => _to;

  /// Đang lùi (trang cũ trôi sang phải), không thì đang tới (trang mới vào từ phải).
  bool get back => _back;

  /// Phía dưới là màn thật của app (trang chủ): chỉ việc đẩy ảnh trang web đi.
  bool get live => _live;

  /// Trang thật của [who] đang được tạm ẩn.
  bool hides(Object who) => _phase == SlidePhase.slide && !_live && identical(_owner, who);

  /// Ghi sẵn ảnh trang hiện tại, chờ trang thật sự chuyển ([begin]).
  /// [history]: lùi / tiến, trang kiểu app có thể đổi mà không tải lại ([moved]).
  void arm(Object who, Object shot, {bool back = false, bool history = false}) {
    _armHistory = history;
    _armT?.cancel();
    _armWho = who;
    _armShot = shot;
    _armBack = back;
    _armT = Timer(armFor, _disarm);
  }

  void _disarm() {
    _armT?.cancel();
    _armWho = _armShot = null;
  }

  /// Trang của [who] bắt đầu tải. Không có ảnh chờ sẵn (trang tự chuyển) thì không làm gì.
  void begin(Object who) {
    final shot = _armShot;
    if (shot == null || !identical(_armWho, who)) return;
    final back = _armBack;
    _disarm();
    // Chuyển hướng liên tiếp: giữ ảnh đầu tiên.
    if (_phase == SlidePhase.cover && identical(_owner, who)) return;
    _cover(who, shot, back);
    _t = Timer(giveUp, cancel);
  }

  /// Lùi / tiến trong trang kiểu app: chỉ đổi địa chỉ, không tải lại.
  void moved(Object who) {
    if (_armShot == null || !_armHistory || !identical(_armWho, who)) return;
    begin(who);
    arrived(who);
  }

  /// Đóng tab để lùi về trang của [who] (đang nằm sẵn đó): đè ảnh tab vừa đóng rồi trượt lùi.
  void returnTo(Object who, Object shot) {
    _disarm();
    _cover(who, shot, true);
    arrived(who);
  }

  /// Từ trang chủ vào web: đè ảnh trang chủ ngay; trang tải lâu quá [wait] thì trượt nền trơn vào trước.
  void enter(Object who, Object shot, {Duration wait = const Duration(milliseconds: 800)}) {
    _disarm();
    _cover(who, shot, false);
    _t = Timer(wait, () => _go(null));
  }

  /// Từ web về trang chủ: trang chủ đã hiện bên dưới, đẩy ảnh trang web sang phải.
  void leave(Object who, Object shot) {
    _disarm();
    _cover(who, shot, true);
    _live = true;
    _go(null);
  }

  void _cover(Object who, Object shot, bool back) {
    _gen++;
    _t?.cancel();
    _owner = who;
    _from = shot;
    _to = null;
    _back = back;
    _live = false;
    _shooting = false;
    _phase = SlidePhase.cover;
    changed();
  }

  /// Trang mới của [who] đã hiện ([done]: tải xong hẳn).
  void arrived(Object who, {bool done = false}) {
    if (_phase != SlidePhase.cover || !identical(_owner, who) || _shooting) return;
    final gen = _gen;
    _t?.cancel();
    _t = Timer(done ? const Duration(milliseconds: 60) : paint, () async {
      if (gen != _gen) return;
      _shooting = true;
      Object? shot;
      try {
        // then<Object?>: hàm chụp trả Future hẹp hơn thì onTimeout trả null vẫn hợp kiểu.
        shot = await shoot(who)
            .then<Object?>((v) => v)
            .timeout(const Duration(milliseconds: 700), onTimeout: () => null);
      } catch (_) {}
      if (gen != _gen || _phase != SlidePhase.cover) return;
      // Không chụp được (vừa đổi tab, mở bảng, trang lỗi): thôi trượt, hiện trang thật.
      if (shot == null) return cancel();
      _go(shot);
    });
  }

  void _go(Object? shot) {
    _t?.cancel();
    _to = shot;
    _phase = SlidePhase.slide;
    changed();
  }

  /// Hiệu ứng trượt chạy xong.
  void finished() {
    if (_phase != SlidePhase.slide) return;
    if (_to == null) return cancel();
    _phase = SlidePhase.settle;
    changed();
    _t = Timer(linger, cancel);
  }

  /// Bỏ lượt đang chạy, hiện trang thật.
  void cancel() {
    _disarm();
    _gen++;
    _t?.cancel();
    if (_phase == SlidePhase.idle) return;
    _phase = SlidePhase.idle;
    _owner = _from = _to = null;
    changed();
  }

  void dispose() {
    _disarm();
    _gen++;
    _t?.cancel();
  }
}
