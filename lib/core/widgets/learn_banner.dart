import 'package:flutter/material.dart';

import '../video_ctl.dart';

/// Bảng trạng thái của chế độ dạy nút phóng to: số cú chạm app nhận được, đang ở bước nào,
/// đã nhớ chưa, và nút thoát luôn nằm đó.
class LearnBanner extends StatelessWidget {
  const LearnBanner({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: VideoCtl.learnState,
      builder: (context, msg, _) {
        if (msg == null) return const SizedBox.shrink();
        final ok = VideoCtl.learnDone;
        return Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: BoxDecoration(
                color: ok ? const Color(0xE6117A3E) : Colors.black87,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      msg,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 13, height: 1.35),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onClose,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(ok ? 'Xong' : '✕ Thoát',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
