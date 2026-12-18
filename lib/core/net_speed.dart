import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tốc độ tải về của cả app (gồm WebView), tính mỗi giây từ tổng byte đã nhận.
/// [KOTLIN-IOS-2] Số byte lấy từ mã Kotlin NetSpeed.kt qua kênh `cubix/net`;
/// không có (iOS...) thì [bps] luôn null và các chấm tốc độ tự ẩn.
class NetSpeed {
  NetSpeed._();
  static final instance = NetSpeed._();

  static const _channel = MethodChannel('cubix/net');

  /// Byte mỗi giây, đã làm mượt. Null nếu không đo được.
  final ValueNotifier<double?> bps = ValueNotifier<double?>(null);

  Timer? _timer;
  int _users = 0;
  int _last = -1;
  DateTime _lastAt = DateTime.now();

  void start() {
    _users++;
    if (_timer != null) return;
    _last = -1;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void stop() {
    if (_users > 0) _users--;
    if (_users == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> _tick() async {
    try {
      final v = await _channel.invokeMethod<int>('rx') ?? -1;
      final now = DateTime.now();
      if (v < 0) {
        bps.value = null;
        return;
      }
      if (_last >= 0) {
        final dt = now.difference(_lastAt).inMilliseconds / 1000.0;
        if (dt > 0.2) {
          final cur = (v - _last) / dt;
          final prev = bps.value ?? cur;
          bps.value = (prev * 0.4 + cur * 0.6).clamp(0, double.infinity).toDouble();
        }
      }
      _last = v;
      _lastAt = now;
    } catch (_) {
      bps.value = null;
    }
  }

  /// "1.2 MB/s", "350 KB/s", "0 KB/s".
  static String full(double b) {
    if (b >= 1024 * 1024) return '${(b / 1048576).toStringAsFixed(1)} MB/s';
    return '${(b / 1024).round()} KB/s';
  }

  /// Dạng ngắn cho thanh địa chỉ: "1.2M", "350K".
  static String short(double b) {
    if (b >= 1024 * 1024) return '${(b / 1048576).toStringAsFixed(1)}M';
    return '${(b / 1024).round()}K';
  }
}

/// Chữ tốc độ mạng tự cập nhật. [compact] = dạng chấm nhỏ cho thanh địa chỉ
/// (chỉ hiện khi đang có tải, tự ẩn khi mạng nghỉ).
class NetSpeedText extends StatefulWidget {
  const NetSpeedText({super.key, this.compact = false, this.style});

  final bool compact;
  final TextStyle? style;

  @override
  State<NetSpeedText> createState() => _NetSpeedTextState();
}

class _NetSpeedTextState extends State<NetSpeedText> {
  @override
  void initState() {
    super.initState();
    NetSpeed.instance.start();
  }

  @override
  void dispose() {
    NetSpeed.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: NetSpeed.instance.bps,
      builder: (context, b, _) {
        if (b == null) return const SizedBox.shrink();
        if (widget.compact) {
          if (b < 2048) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: Color(0xFF2ECC71)),
                ),
                const SizedBox(width: 3),
                Text(NetSpeed.short(b),
                    style: widget.style ??
                        const TextStyle(
                            fontSize: 10, fontWeight: FontWeight.w800)),
              ],
            ),
          );
        }
        return Text(NetSpeed.full(b),
            style: widget.style ??
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w800));
      },
    );
  }
}
