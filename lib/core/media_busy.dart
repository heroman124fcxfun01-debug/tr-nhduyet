import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Đang có video / nhạc web phát: màn hình bị vẽ lại liên tục, nên tạm bỏ làm nhòe kính
/// (phép tính nặng nhất mỗi khung) để chuyển mục, mở bảng không bị giật.
class MediaBusy {
  static final ValueNotifier<bool> on = ValueNotifier(false);
  static final Set<String> _sources = {};

  static void set(String source, bool playing) {
    playing ? _sources.add(source) : _sources.remove(source);
    final v = _sources.isNotEmpty;
    if (on.value == v) return;
    // Có thể được gọi giữa lúc đang dựng giao diện: đổi ở khung sau cho an toàn.
    WidgetsBinding.instance.addPostFrameCallback((_) => on.value = _sources.isNotEmpty);
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}
