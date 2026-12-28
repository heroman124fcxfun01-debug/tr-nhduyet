/// Cách xem (danh sách / thẻ) và ảnh bìa riêng của mục Thư viện YouTube Music. Ảnh bìa chỉ đổi trong
/// app, không đổi gì trên tài khoản YouTube Music.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/widgets/batch_cover.dart';
import '../../../core/widgets/cover_art.dart';
import 'ytm_models.dart';
import 'ytm_widgets.dart';

class YtmLook extends ChangeNotifier {
  YtmLook._() {
    _load();
  }
  static final YtmLook i = YtmLook._();

  /// Số cột thẻ; 0 = xem kiểu danh sách. Danh sách bộ và bên trong một bộ chỉnh riêng.
  int libCols = 0;
  int inCols = 0;

  final Map<String, String> _covers = {};

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      libCols = p.getInt('ytm_lib_cols') ?? 0;
      inCols = p.getInt('ytm_in_cols') ?? 0;
      final raw = p.getString('ytm_covers_v1');
      if (raw != null) {
        for (final e in (jsonDecode(raw) as Map).entries) {
          _covers['${e.key}'] = '${e.value}';
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('ytm_lib_cols', libCols);
    await p.setInt('ytm_in_cols', inCols);
    await p.setString('ytm_covers_v1', jsonEncode(_covers));
  }

  void setCols({required bool inside, required int cols}) {
    if (inside) {
      inCols = cols;
    } else {
      libCols = cols;
    }
    notifyListeners();
    _save();
  }

  String coverOf(String id) => _covers[id] ?? '';

  Future<void> setCover(String id, String cover) async {
    dropCoverImage(coverOf(id));
    if (cover.isEmpty) {
      _covers.remove(id);
    } else {
      _covers[id] = cover;
    }
    notifyListeners();
    await _save();
  }

  /// Một mục trong bảng đổi bìa hàng loạt.
  CoverTarget target(YtmItem item) => CoverTarget(
        name: item.title,
        preview: () => LayoutBuilder(builder: (_, box) => ytmCover(item, size: box.biggest.shortestSide)),
        original: () => _plain(item.thumbnail),
        apply: (cover) => setCover(item.id, cover),
      );
}

Widget _plain(String url) => url.isEmpty
    ? const ColoredBox(color: Color(0x33888888))
    : Image.network(url,
        fit: BoxFit.cover,
        cacheWidth: 540,
        errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0x33888888)));

/// Ảnh của [item]: bìa riêng nếu đã đổi, không thì ảnh YouTube Music.
Widget ytmCover(YtmItem item, {required double size, double radius = 8}) {
  final circle = item is ArtistItem;
  final cover = YtmLook.i.coverOf(item.id);
  final Widget? own;
  if (CoverTemplate.isTemplate(cover)) {
    own = CoverTemplate(cover, original: _plain(item.thumbnail));
  } else if (cover.startsWith('f:')) {
    own = Image.file(File(cover.substring(2)),
        fit: BoxFit.cover, cacheWidth: 540, errorBuilder: (_, __, ___) => _plain(item.thumbnail));
  } else {
    own = null;
  }
  if (own == null) return YtmArt(item.thumbnail, size: size, radius: radius, circle: circle);
  return ClipRRect(
    borderRadius: BorderRadius.circular(circle ? size : radius),
    child: SizedBox(width: size, height: size, child: own),
  );
}
