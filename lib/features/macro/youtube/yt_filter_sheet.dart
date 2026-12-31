import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../core/theme/lux.dart';
import '../../../core/widgets/lux_widgets.dart';
import '../../../core/widgets/pane_look.dart';
import 'yt_search_filter.dart';

/// Bảng chọn bộ lọc. Trả về bộ lọc mới, hoặc null nếu đóng mà không áp dụng.
/// [music]: mục YouTube Music chỉ có bài và danh sách phát.
Future<YtSearchFilter?> showYtFilterSheet(BuildContext context, YtSearchFilter current, {bool music = false}) {
  var f = current;
  final look = music ? PaneLook.music : PaneLook.youtube;
  return showModalBottomSheet<YtSearchFilter>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => Theme(
      data: look.theme(),
      child: StatefulBuilder(builder: (context, setState) {
        void set(YtSearchFilter next) => setState(() => f = next);
        Widget chip(String label, bool on, VoidCallback onTap) =>
            LuxButton(label: label, height: 30, fontSize: 12, black: on, onTap: onTap);
        Widget group(String title, List<Widget> chips) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 7),
                  child: Text(title,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: look.dim)),
                ),
                Wrap(spacing: 8, runSpacing: 8, children: chips),
              ],
            );
        final types = music
            ? const {0: 'Bài hát', YtSearchFilter.playlist: 'Danh sách phát'}
            : YtSearchFilter.types;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Material(
              color: look.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: Lux.thread.withValues(alpha: 0.6)),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Bộ lọc tìm kiếm',
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: look.text)),
                        group('Loại', [
                          for (final e in types.entries)
                            chip(e.value, f.type == e.key, () => set(f.copyWith(type: e.key))),
                        ]),
                        if (f.allowsUpload)
                          group('Ngày đăng', [
                            for (final e in YtSearchFilter.uploads.entries)
                              chip(e.value, f.upload == e.key, () => set(f.copyWith(upload: e.key))),
                          ]),
                        if (f.allowsDuration)
                          group('Thời lượng', [
                            for (final e in YtSearchFilter.durations.entries)
                              chip(e.value, f.duration == e.key, () => set(f.copyWith(duration: e.key))),
                          ]),
                        if (!music && f.allowsFeatures)
                          group('Tính năng', [
                            chip('HD', f.hd, () => set(f.copyWith(hd: !f.hd))),
                            chip('4K', f.fourK, () => set(f.copyWith(fourK: !f.fourK))),
                            chip('Phụ đề', f.subtitles, () => set(f.copyWith(subtitles: !f.subtitles))),
                            chip('Trực tiếp', f.live, () => set(f.copyWith(live: !f.live))),
                          ]),
                        group('Ưu tiên', [
                          chip('Liên quan', !f.popular, () => set(f.copyWith(popular: false))),
                          chip('Phổ biến', f.popular, () => set(f.copyWith(popular: true))),
                        ]),
                        const SizedBox(height: 18),
                        Row(children: [
                          Expanded(
                            child: LuxButton(
                                label: 'Bỏ lọc',
                                expand: true,
                                onTap: () => Navigator.pop(context, const YtSearchFilter())),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: LuxButton(
                                label: 'Áp dụng',
                                icon: PhosphorIconsDuotone.funnel,
                                black: true,
                                expand: true,
                                onTap: () => Navigator.pop(context, f)),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    ),
  );
}
