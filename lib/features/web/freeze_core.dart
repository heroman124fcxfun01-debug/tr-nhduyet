/// Đóng băng trang web khi có bảng đè lên (menu, ô tìm, màn tab).
///
/// Trang web nằm trên Flutter theo kiểu ghép lai nên mỗi khung hình hiệu ứng phải ghép lại cả trang:
/// menu cuộn khựng, ô tìm và màn tab giật. Trong lúc bảng mở, hiện ảnh chụp đứng yên của trang và tạm
/// không vẽ trang thật (tiếng của trang vẫn chạy).
///
/// Không dính Flutter nên thử được bằng Dart thuần.
library;

import 'dart:async';
import 'dart:typed_data';

class FreezeCore {
  FreezeCore({
    required this.capture,
    required this.changed,
    this.linger = const Duration(milliseconds: 150),
  });

  /// Chụp trang của [who] và giải mã sẵn ảnh; null = không chụp được.
  final Future<Uint8List?> Function(Object who) capture;

  /// Gọi khi cần vẽ lại.
  final void Function() changed;

  /// Sau khi hiện lại trang thật, giữ ảnh đè thêm chừng này cho khỏi chớp trắng.
  final Duration linger;

  Object? _owner;
  Uint8List? _image;
  bool _hidden = false;
  int _holds = 0;
  int _gen = 0;
  Timer? _drop;

  Uint8List? get image => _image;

  /// Đang có ảnh đè lên trang của [who].
  bool isFrozen(Object who) => _image != null && identical(_owner, who);

  /// Trang thật của [who] đang được ẩn đi.
  bool hidden(Object who) => _hidden && identical(_owner, who);

  /// Gọi trước khi mở bảng. Chờ tối đa [wait] để có ảnh; quá hạn thì bảng cứ mở, ảnh tới sau vẫn áp.
  Future<void> hold(Object who, {Duration wait = const Duration(milliseconds: 250)}) async {
    _holds++;
    if (hidden(who)) return; // trang thật đang ẩn: chụp lại sẽ ra trắng
    _drop?.cancel();
    final gen = ++_gen;
    final done = capture(who).then<void>((shot) {
      if (shot == null || gen != _gen || _holds == 0) return;
      _owner = who;
      _image = shot;
      _hidden = true;
      changed();
    }, onError: (Object _) {});
    await done.timeout(wait, onTimeout: () {});
  }

  /// Một bảng đã đóng.
  void release() {
    if (_holds > 0) _holds--;
  }

  /// Không còn bảng nào giữ thì hiện lại trang thật.
  void thaw() {
    if (_holds > 0) return;
    _gen++; // ảnh đang chụp dở không dùng nữa
    if (_image == null) return;
    if (_hidden) {
      _hidden = false;
      changed();
    }
    _drop?.cancel();
    _drop = Timer(linger, () {
      _image = null;
      _owner = null;
      changed();
    });
  }

  void dispose() {
    _gen++;
    _drop?.cancel();
  }
}
