/// Chuyển trang trong lướt web: trang trượt sang thay vì hiện ra đột ngột.
///
/// Không trượt thẳng khung web (nằm trên Flutter theo kiểu ghép lai, mỗi khung hình phải ghép lại cả
/// trang nên khựng): chụp trang đang rời, đè ảnh đó lên TRƯỚC khi cho trang chuyển (đè muộn thì trang
/// mới đã lộ ra), trang mới vẽ xong thì chụp nốt rồi cho hai tấm ảnh trượt.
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
    this.startFor = const Duration(milliseconds: 1500),
    this.giveUp = const Duration(seconds: 6),
    this.paint = const Duration(milliseconds: 160),
    this.linger = const Duration(milliseconds: 120),
  });

  /// Chụp trang của [who] và giải mã sẵn ảnh; null = không chụp được.
  final Future<Object?> Function(Object who) shoot;

  /// Gọi khi cần vẽ lại.
  final void Function() changed;

  /// Đã đè ảnh mà quá chừng này trang không chuyển thì gỡ (link bị chặn, mở sang app khác).
  final Duration startFor;

  /// Trang mới lâu quá không vẽ thì gỡ ảnh đè, khỏi tưởng máy đơ.
  final Duration giveUp;

  /// Trang mới vừa hiện: chờ nó vẽ thêm chừng này rồi mới chụp.
  final Duration paint;
  final Duration linger;

  SlidePhase _phase = SlidePhase.idle;
  Object? _owner, _from, _to;
  bool _back = false, _live = false, _shooting = false;
  bool _started = false; // trang đã thật sự bắt đầu chuyển
  bool _seen = false; // trang mới đã vẽ ra màn hình
  bool _history = false; // lùi / tiến: trang kiểu app có thể đổi mà không tải lại
  Timer? _t;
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

  /// Đang đè ảnh cho trang của [who].
  bool covering(Object who) => _phase == SlidePhase.cover && identical(_owner, who);

  /// Sắp chuyển trang: đè ảnh trang hiện tại lên ngay, chờ trang bắt đầu tải ([begin]).
  void hold(Object who, Object shot, {bool back = false, bool history = false}) {
    // Đang đè rồi (bấm dồn, hay cửa sổ mới vừa mở đã tự chuyển trang): giữ ảnh đầu.
    if (covering(who)) return;
    _cover(who, shot, back);
    _history = history;
    _t = Timer(startFor, cancel);
  }

  /// Trang của [who] bắt đầu tải. Không có ảnh đè sẵn (trang tự chuyển) thì không làm gì.
  void begin(Object who) {
    if (!covering(who) || _started) return;
    _started = true;
    _t?.cancel();
    _t = Timer(giveUp, cancel);
  }

  /// Lùi / tiến trong trang kiểu app: chỉ đổi địa chỉ, không tải lại.
  void moved(Object who) {
    if (!covering(who) || !_history || _started) return;
    _started = true;
    arrived(who);
  }

  /// Đóng tab để lùi về trang của [who] (đang nằm sẵn đó): đè ảnh tab vừa đóng rồi trượt lùi.
  void returnTo(Object who, Object shot) {
    _cover(who, shot, true);
    _started = true;
    arrived(who);
  }

  /// Vào web từ trang chủ (hoặc sang tab mới): đè ảnh ngay; trang tải lâu quá [wait] thì trượt nền trơn
  /// vào trước.
  void enter(Object who, Object shot, {Duration wait = const Duration(milliseconds: 800)}) {
    _cover(who, shot, false);
    _started = true;
    _t = Timer(wait, () => _go(null));
  }

  /// Từ web về trang chủ: trang chủ đã hiện bên dưới, đẩy ảnh trang web sang phải.
  void leave(Object who, Object shot) {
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
    _started = false;
    _seen = false;
    _history = false;
    _phase = SlidePhase.cover;
    changed();
  }

  /// Trang mới của [who] đã vẽ ra ([done]: báo tải xong; có khi báo trước lúc vẽ, khi đó chờ thêm).
  void arrived(Object who, {bool done = false}) {
    if (!covering(who) || !_started || _shooting) return;
    final gen = _gen;
    if (!done) _seen = true;
    final wait = !done ? paint : (_seen ? const Duration(milliseconds: 60) : paint * 3);
    _t?.cancel();
    _t = Timer(wait, () async {
      if (gen != _gen) return;
      _shooting = true;
      Object? shot;
      try {
        // then<Object?>: hàm chụp trả Future hẹp hơn thì onTimeout trả null vẫn hợp kiểu.
        shot = await shoot(who)
            .then<Object?>((v) => v)
            .timeout(const Duration(milliseconds: 1800), onTimeout: () => null);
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
    _gen++;
    _t?.cancel();
    if (_phase == SlidePhase.idle) return;
    _phase = SlidePhase.idle;
    _owner = _from = _to = null;
    changed();
  }

  void dispose() {
    _gen++;
    _t?.cancel();
  }
}
