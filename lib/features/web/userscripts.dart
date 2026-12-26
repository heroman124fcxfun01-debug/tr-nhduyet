import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/toast.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';

/// Một userscript (kiểu Tampermonkey đơn giản): chạy khi trang khớp @match.
class UserScriptItem {
  UserScriptItem({required this.name, required this.code, this.enabled = true});

  String name;
  String code;
  bool enabled;

  Map<String, dynamic> toJson() => {'name': name, 'code': code, 'enabled': enabled};
  factory UserScriptItem.fromJson(Map<String, dynamic> j) => UserScriptItem(
      name: '${j['name'] ?? ''}',
      code: '${j['code'] ?? ''}',
      enabled: j['enabled'] != false);

  /// Các mẫu @match/@include trong phần đầu `==UserScript==`. Rỗng thì chạy mọi trang.
  List<String> get patterns {
    final out = <String>[];
    for (final m in RegExp(r'//\s*@(?:match|include)\s+(\S+)').allMatches(code)) {
      out.add(m.group(1)!);
    }
    return out;
  }

  static RegExp _glob(String p) {
    if (p == '*' || p == '<all_urls>') return RegExp('.*');
    var s = RegExp.escape(p);
    s = s.replaceAll(r'\*://', r'https?://');
    s = s.replaceAll(r'://\*\.', r'://([^/]*\.)?');
    s = s.replaceAll(r'\*', '.*');
    return RegExp('^$s\$');
  }

  bool matches(String url) {
    final ps = patterns;
    if (ps.isEmpty) return true;
    for (final p in ps) {
      try {
        if (_glob(p).hasMatch(url)) return true;
      } catch (_) {}
    }
    return false;
  }

  /// Mã chạy trong trang, bọc để một script lỗi không làm hỏng trang.
  String get wrapped => '''
(function () {
  var unsafeWindow = window;
  function GM_addStyle(c) { var s = document.createElement('style'); s.textContent = c; (document.head || document.documentElement).appendChild(s); return s; }
  function GM_log() { try { console.log.apply(console, arguments); } catch (e) {} }
  try {
$code
  } catch (e) { console.log('userscript lỗi: ' + e); }
})();
''';
}

class UserScriptStore extends ChangeNotifier {
  UserScriptStore._();
  static final UserScriptStore instance = UserScriptStore._();

  static const _key = 'userscripts_v1';
  final List<UserScriptItem> items = [];
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return;
    try {
      for (final j in jsonDecode(raw) as List) {
        items.add(UserScriptItem.fromJson(j as Map<String, dynamic>));
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final i in items) i.toJson()]));
    notifyListeners();
  }

  List<UserScriptItem> forUrl(String url) =>
      [for (final i in items) if (i.enabled && i.matches(url)) i];

  List<Map<String, dynamic>> exportJson() => [for (final i in items) i.toJson()];

  void importJson(List<dynamic> list) {
    for (final j in list) {
      final it = UserScriptItem.fromJson(j as Map<String, dynamic>);
      if (!items.any((e) => e.name == it.name && e.code == it.code)) items.add(it);
    }
    save();
  }
}

String _nameFrom(String code) {
  final m = RegExp(r'//\s*@name\s+(.+)').firstMatch(code);
  return m?.group(1)?.trim() ?? 'Script không tên';
}

Future<void> _edit(BuildContext context, UserScriptItem? old) async {
  final store = UserScriptStore.instance;
  final ctl = TextEditingController(
      text: old?.code ??
          '// ==UserScript==\n// @name  Tên script\n// @match *://*.example.com/*\n// ==/UserScript==\n\n');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(old == null ? 'Thêm script' : 'Sửa script'),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          controller: ctl,
          maxLines: 14,
          minLines: 8,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
      ],
    ),
  );
  final code = ctl.text;
  ctl.dispose();
  if (ok != true || code.trim().isEmpty) return;
  if (old == null) {
    store.items.add(UserScriptItem(name: _nameFrom(code), code: code));
  } else {
    old.code = code;
    old.name = _nameFrom(code);
  }
  await store.save();
}

/// Quản lý userscript: bật tắt, sửa, xóa, thêm.
Future<void> showUserScripts(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final store = UserScriptStore.instance;
      return ListenableBuilder(
        listenable: store,
        builder: (ctx, _) {
          final h = MediaQuery.of(ctx).size.height * 0.75;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const NeoSheetHeader(title: 'Script của bạn'),
                if (store.items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: Text(
                      'Chưa có script nào. Script là đoạn JavaScript chạy khi trang tải xong, '
                      'dùng để thêm tính năng cho từng trang. Hỗ trợ @match, @include, '
                      'GM_addStyle và GM_log; chưa hỗ trợ các hàm GM_ khác (lưu dữ liệu, gọi mạng). '
                      'Để giữ an toàn tài khoản, script không chạy ở trang đăng nhập, Google, YouTube, Facebook...',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                      itemCount: store.items.length,
                      itemBuilder: (_, i) {
                        final it = store.items[i];
                        return NeoTile(
                          child: ListTile(
                            title: Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                it.patterns.isEmpty ? 'Mọi trang' : it.patterns.join(', '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            leading: Switch(
                              value: it.enabled,
                              onChanged: (v) {
                                it.enabled = v;
                                store.save();
                              },
                            ),
                            trailing: IconButton(
                              icon: const PhosphorIcon(PhosphorIconsDuotone.trash),
                              onPressed: () {
                                store.items.remove(it);
                                store.save();
                              },
                            ),
                            onTap: () => _edit(ctx, it),
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: NeoBlockButton(
                    text: 'Thêm script',
                    icon: PhosphorIconsDuotone.plus,
                    onTap: () => _edit(ctx, null),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

void showScriptsHint(BuildContext context) =>
    showToast(context, 'Script chạy sau khi trang tải xong.');
