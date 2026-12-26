/// Trình phát Media3 viết bằng Kotlin (YtPlayer.kt [KOTLIN-IOS-9]) dùng chung cho mục YouTube và
/// mục Nhạc. Chỉ có một trình phát: mục nào sắp phát thì gọi [NativePlayer.claim], mục kia quên bài
/// đang giữ. Với các nguồn phát khác (tệp trong máy, video trang web) Android tự dừng lẫn nhau.
library;

import 'package:flutter/services.dart';

abstract final class NativePlayer {
  static const control = MethodChannel('cubix/ytplayer'); // [KOTLIN-IOS-9]

  /// Kênh sự kiện bên máy chỉ giữ một người nghe, nên hai mục nghe chung luồng này.
  static final Stream<dynamic> events =
      const EventChannel('cubix/ytplayer/events').receiveBroadcastStream(); // [KOTLIN-IOS-9]

  static final Map<Object, void Function()> _owners = {};

  static void register(Object owner, void Function() giveUp) => _owners[owner] = giveUp;

  static void claim(Object owner) {
    for (final e in _owners.entries) {
      if (!identical(e.key, owner)) e.value();
    }
  }
}
