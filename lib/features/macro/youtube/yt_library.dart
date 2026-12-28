/// Thư viện YouTube riêng: nhiều bộ sưu tập video, lưu trong máy (có thể đồng bộ với danh sách phát của
/// tài khoản, xem yt_sync.dart).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Một video YouTube đã lưu vào thư viện riêng.
class YtItem {
  YtItem(this.id, this.title);
  final String id;
  String title;

  String get thumb => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';
  String get url => 'https://m.youtube.com/watch?v=$id';

  /// Ảnh bìa riêng (chỉ trong app): rỗng = ảnh của YouTube; mẫu 't:' / 'o:' hoặc 'f:<đường dẫn>'.
  String cover = '';

  Map<String, dynamic> toJson() => {'id': id, 'title': title, if (cover.isNotEmpty) 'cv': cover};
  factory YtItem.fromJson(Map<String, dynamic> j) =>
      YtItem('${j['id'] ?? ''}', '${j['title'] ?? ''}')..cover = '${j['cv'] ?? ''}';
}

/// Bộ sưu tập (danh sách) của thư viện YouTube riêng.
class YtColl {
  YtColl(this.name, [List<YtItem>? items, this.plId = '', this.snap])
      : items = items ?? [];
  String name;
  final List<YtItem> items;

  /// Ảnh bìa riêng: rỗng = video đầu tiên; 'v:<id>' = ảnh của một video; 'f:<đường dẫn>' = ảnh từ máy.
  String cover = '';

  /// Danh sách phát YouTube đang liên kết (rỗng nếu chưa) và các video ở lần đồng bộ trước.
  String plId;
  List<String>? snap;

  /// Tên ở lần đồng bộ trước, để biết bên nào vừa đổi tên.
  String? snapName;

  Map<String, dynamic> toJson() => {
        'name': name,
        'items': [for (final i in items) i.toJson()],
        'pl': plId,
        if (cover.isNotEmpty) 'cv': cover,
        if (snap != null) 'snap': snap,
        if (snapName != null) 'sn': snapName,
      };
  factory YtColl.fromJson(Map<String, dynamic> j) => YtColl(
        '${j['name'] ?? ''}',
        [
          for (final e in (j['items'] as List? ?? []))
            YtItem.fromJson(Map<String, dynamic>.from(e as Map))
        ],
        '${j['pl'] ?? ''}',
        j['snap'] is List ? [for (final e in (j['snap'] as List)) '$e'] : null,
      )
    ..snapName = j['sn'] == null ? null : '${j['sn']}'
    ..cover = '${j['cv'] ?? ''}';
}

/// Thư viện YouTube riêng: nhiều bộ sưu tập, lưu trong máy.
class YtLibrary extends ChangeNotifier {
  YtLibrary._();
  static final YtLibrary instance = YtLibrary._();
  static const _key = 'yt_lib_v1';

  final List<YtColl> colls = [];
  Future<void>? _loadF;

  Future<void> load() => _loadF ??= _read();

  Future<void> _read() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) {
        for (final e in (jsonDecode(raw) as List)) {
          colls.add(YtColl.fromJson(Map<String, dynamic>.from(e as Map)));
        }
      }
    } catch (_) {}
    if (colls.isEmpty) colls.add(YtColl('Xem sau'));
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final c in colls) c.toJson()]));
  }

  void changed() {
    notifyListeners();
    _save();
  }

  YtColl add(String name) {
    final c = YtColl(name);
    colls.add(c);
    changed();
    return c;
  }

  bool has(YtColl c, String id) => c.items.any((i) => i.id == id);

  void toggle(YtColl c, String id, String title) {
    final i = c.items.indexWhere((x) => x.id == id);
    if (i >= 0) {
      c.items.removeAt(i);
    } else {
      c.items.insert(0, YtItem(id, title));
    }
    changed();
  }
}
