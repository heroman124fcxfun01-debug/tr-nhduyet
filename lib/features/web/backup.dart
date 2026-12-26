import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/toast.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import '../macro/library/macro_store.dart';
import 'userscripts.dart';
import 'web_state.dart';

/// Sao lưu và khôi phục: yêu thích, lịch sử, Tủ phim và script ra một tệp JSON.
/// (Không có máy chủ đồng bộ: chép tệp này sang máy khác rồi khôi phục.)
Future<void> showBackup(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      Future<void> export() async {
        final data = {
          'app': 'catweb',
          'version': 1,
          'web': WebState.instance.exportJson(),
          'shelf': MacroStore.instance.exportItems(),
          'scripts': UserScriptStore.instance.exportJson(),
        };
        final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
        try {
          final path = await FilePicker.platform.saveFile(
            dialogTitle: 'Lưu tệp sao lưu',
            fileName: 'catweb-sao-luu.json',
            bytes: bytes,
          );
          if (ctx.mounted) {
            showToast(ctx, path == null ? 'Đã hủy.' : 'Đã lưu tệp sao lưu.');
          }
        } catch (e) {
          if (ctx.mounted) showToast(ctx, 'Không lưu được: $e');
        }
      }

      Future<void> restore() async {
        try {
          final r = await FilePicker.platform
              .pickFiles(type: FileType.any, withData: true);
          if (r == null || r.files.isEmpty) return;
          final bytes = r.files.first.bytes;
          if (bytes == null) throw 'Không đọc được tệp';
          final j = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
          if (j['app'] != 'catweb') throw 'Không phải tệp sao lưu của Catweb';
          WebState.instance.importJson(j['web'] as Map<String, dynamic>? ?? {});
          final n = await MacroStore.instance.importItems(j['shelf'] as List? ?? const []);
          UserScriptStore.instance.importJson(j['scripts'] as List? ?? const []);
          if (ctx.mounted) showToast(ctx, 'Đã khôi phục. Thêm $n bìa vào Tủ phim.');
        } catch (e) {
          if (ctx.mounted) showToast(ctx, 'Không khôi phục được: $e');
        }
      }

      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const NeoSheetHeader(title: 'Sao lưu và khôi phục'),
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 14),
              child: Text(
                'Lưu yêu thích, lịch sử, Tủ phim và script vào một tệp. '
                'Chép tệp sang máy khác rồi khôi phục là có lại. '
                'Chưa có đồng bộ tự động giữa các máy.',
                style: TextStyle(height: 1.4),
              ),
            ),
            NeoBlockButton(
                text: 'Sao lưu ra tệp', icon: PhosphorIconsDuotone.fileArrowUp, onTap: export),
            const SizedBox(height: 10),
            NeoBlockButton(
                text: 'Khôi phục từ tệp',
                icon: PhosphorIconsDuotone.arrowCircleDown,
                onTap: restore),
          ],
        ),
      );
    },
  );
}
