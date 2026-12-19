import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';
import 'web_state.dart';

/// Trang bắt đầu của tab mới: lối tắt tới các trang yêu thích.
class StartPage extends StatelessWidget {
  const StartPage({
    super.key,
    required this.onOpen,
    required this.onFocusAddress,
  });

  final ValueChanged<String> onOpen;
  final VoidCallback onFocusAddress;

  @override
  Widget build(BuildContext context) {
    final web = WebState.instance;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: web,
      builder: (context, _) {
        final shown = web.bookmarks.take(12).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 36, 20, 140),
          children: [
            Center(
              child: Container(
                width: 84,
                height: 84,
                decoration: neoRaised(context, radius: 99),
                child: Icon(
                  web.adblock ? Icons.shield_rounded : Icons.shield_outlined,
                  size: 40,
                  color: web.adblock ? AppColors.emeraldGreen : cs.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Center(
              child: Text('Catweb',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                web.adblock
                    ? 'Đang chặn quảng cáo và theo dõi'
                    : 'Bộ chặn quảng cáo đang tắt',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 22),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onFocusAddress,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: neoCapsuleDecoration(context),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: cs.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Text('Tìm kiếm hoặc nhập địa chỉ',
                        style: TextStyle(color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 26),
            if (shown.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 10, left: 4),
                child: Text('Yêu thích',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            Wrap(
              spacing: 12,
              runSpacing: 14,
              children: [
                for (final b in shown)
                  SizedBox(
                    width: 72,
                    child: GestureDetector(
                      onTap: () => onOpen(b.url),
                      child: Column(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            alignment: Alignment.center,
                            decoration: neoRaised(context, radius: 18),
                            child: Text(
                              b.title.isEmpty
                                  ? '?'
                                  : String.fromCharCode(b.title.runes.first)
                                      .toUpperCase(),
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w900),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(b.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
