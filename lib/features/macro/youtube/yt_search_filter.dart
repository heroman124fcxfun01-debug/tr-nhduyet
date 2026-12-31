/// Bộ lọc tìm kiếm giống bảng "Filters" của YouTube, đổi thành tham số `params` (chính là `sp=`
/// trên đường dẫn tìm kiếm). Mã đối chiếu với youtube.com ngày 31/12/2026.
///
/// Thuần Dart để thử được ngoài điện thoại.
library;

import 'dart:convert';

class YtSearchFilter {
  const YtSearchFilter({
    this.upload = 0,
    this.duration = 0,
    this.type = 0,
    this.popular = false,
    this.hd = false,
    this.fourK = false,
    this.subtitles = false,
    this.live = false,
  });

  final int upload;
  final int duration;
  final int type;
  final bool popular;
  final bool hd;
  final bool fourK;
  final bool subtitles;
  final bool live;

  static const videos = 1;
  static const channel = 2;
  static const playlist = 3;
  static const shorts = 9;

  static const uploads = {0: 'Bất kỳ', 2: 'Hôm nay (24 giờ)', 3: 'Tuần này', 4: 'Tháng này', 5: 'Năm nay'};
  static const durations = {0: 'Bất kỳ', 4: 'Dưới 3 phút', 5: '3 – 20 phút', 2: 'Trên 20 phút'};
  static const types = {0: 'Tất cả', videos: 'Video', shorts: 'Shorts', playlist: 'Danh sách phát', channel: 'Kênh'};

  /// Kênh và danh sách phát không có độ dài; kênh cũng không có ngày đăng.
  bool get allowsDuration => type != channel && type != playlist;
  bool get allowsUpload => type != channel;
  bool get allowsFeatures => type != channel && type != playlist;

  bool get active =>
      upload != 0 || duration != 0 || type != 0 || popular || hd || fourK || subtitles || live;

  YtSearchFilter copyWith(
      {int? upload, int? duration, int? type, bool? popular, bool? hd, bool? fourK, bool? subtitles, bool? live}) {
    final next = YtSearchFilter(
      upload: upload ?? this.upload,
      duration: duration ?? this.duration,
      type: type ?? this.type,
      popular: popular ?? this.popular,
      hd: hd ?? this.hd,
      fourK: fourK ?? this.fourK,
      subtitles: subtitles ?? this.subtitles,
      live: live ?? this.live,
    );
    // Bỏ những lựa chọn không đi cùng loại đang chọn.
    return YtSearchFilter(
      upload: next.allowsUpload ? next.upload : 0,
      duration: next.allowsDuration ? next.duration : 0,
      type: next.type,
      popular: next.popular,
      hd: next.allowsFeatures && next.hd,
      fourK: next.allowsFeatures && next.fourK,
      subtitles: next.allowsFeatures && next.subtitles,
      live: next.allowsFeatures && next.live,
    );
  }

  /// Protobuf: trường 1 = ưu tiên, trường 2 = nhóm lọc (ngày, loại, độ dài, tính năng).
  String get params {
    final inner = <int>[
      if (upload != 0) ...[0x08, upload],
      if (type != 0) ...[0x10, type],
      if (duration != 0) ...[0x18, duration],
      if (hd) ...[0x20, 1],
      if (subtitles) ...[0x28, 1],
      if (live) ...[0x40, 1],
      if (fourK) ...[0x70, 1],
    ];
    return base64.encode([
      if (popular) ...[0x08, 3],
      if (inner.isNotEmpty) ...[0x12, inner.length, ...inner],
    ]);
  }

  /// Dòng tóm tắt trên danh sách kết quả.
  String get summary => [
        if (type != 0) types[type]!,
        if (upload != 0) uploads[upload]!,
        if (duration != 0) durations[duration]!,
        if (popular) 'Phổ biến',
        if (hd) 'HD',
        if (fourK) '4K',
        if (subtitles) 'Phụ đề',
        if (live) 'Trực tiếp',
      ].join(' · ');
}
