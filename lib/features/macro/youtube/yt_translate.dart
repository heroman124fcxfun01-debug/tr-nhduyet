/// Câu phụ đề và việc dịch dần sang tiếng Việt. Không dính Flutter nên thử được bằng Dart thuần;
/// bộ dịch thật (Google ML Kit, chạy trên máy) do yt_subs.dart đưa vào.
library;

import 'dart:async';

class SubCue {
  SubCue(this.ms, this.endMs, this.text);
  final int ms;
  int endMs;
  String text;
}

/// Gộp các mẩu ngắn liền nhau thành câu (tối đa [max] ký tự, [span] mili giây), trả về bản sao.
List<SubCue> joinSentences(List<SubCue> cues, {int max = 180, int span = 8000}) {
  final end = RegExp(r'[.!?…。！？]["’”»)]*$');
  final out = <SubCue>[];
  for (final c in cues) {
    final l = out.isEmpty ? null : out.last;
    if (l != null &&
        c.ms - l.endMs <= 250 &&
        !end.hasMatch(l.text) &&
        l.text.length + 1 + c.text.length <= max &&
        c.endMs - l.ms <= span) {
      l.text = '${l.text} ${c.text}';
      l.endMs = c.endMs;
    } else {
      out.add(SubCue(c.ms, c.endMs, c.text));
    }
  }
  return out;
}

/// Dịch một video: [cues] giữ nguyên mốc giờ của bản gốc, chữ để trống cho tới khi câu đó dịch xong.
/// Phụ đề và lồng tiếng dùng chung một việc, nên mỗi câu chỉ dịch một lần.
class ViJob {
  ViJob(List<SubCue> source, {required this.translate, this.release})
      : _source = [for (final c in source) c.text],
        cues = [for (final c in source) SubCue(c.ms, c.endMs, '')],
        _done = List<bool>.filled(source.length, false);

  final Future<String> Function(String text) translate;
  final Future<void> Function()? release;
  final List<SubCue> cues;
  final List<String> _source;
  final List<bool> _done;
  Future<void>? _loop;
  bool _broken = false;

  /// Câu chưa dịch gần nhất tính từ vị trí [ms] trở đi; hết phía sau thì quay lại đầu. -1 = xong hết.
  int _next(int ms) {
    var at = 0;
    while (at + 1 < cues.length && cues[at + 1].ms <= ms) {
      at++;
    }
    for (var k = at; k < cues.length; k++) {
      if (!_done[k]) return k;
    }
    for (var k = 0; k < at; k++) {
      if (!_done[k]) return k;
    }
    return -1;
  }

  Future<void> _one(int k) async {
    final text = await translate(_source[k]).timeout(const Duration(seconds: 30));
    cues[k].text = text.trim();
    _done[k] = true;
  }

  /// Dịch ngay câu ở chỗ đang xem; bộ dịch hỏng thì ném lỗi ra để báo cho người dùng.
  Future<void> first(int ms) async {
    _broken = false;
    final k = _next(ms);
    if (k >= 0) await _one(k);
  }

  /// Dịch dần phần còn lại cho tới khi [wanted] trả về false. Gọi lại nhiều lần cũng chỉ có một vòng chạy.
  Future<void> run(int Function() position, bool Function() wanted) {
    if (_broken) return Future<void>.value();
    return _loop ??= _run(position, wanted).whenComplete(() => _loop = null);
  }

  Future<void> _run(int Function() position, bool Function() wanted) async {
    var errors = 0;
    while (wanted()) {
      final k = _next(position());
      if (k < 0) break;
      try {
        await _one(k);
        errors = 0;
      } catch (_) {
        if (!wanted()) break;
        _done[k] = true; // bỏ qua câu lỗi
        if (++errors >= 3) {
          _broken = true;
          break;
        }
      }
    }
  }

  /// Trả bộ nhớ của bộ dịch.
  Future<void> close() async {
    try {
      await release?.call();
    } catch (_) {}
  }
}
