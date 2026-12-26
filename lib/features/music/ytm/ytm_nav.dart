/// Các trang con đang mở chồng lên nhau trong mục Nhạc (album, playlist, nghệ sĩ, "Xem thêm").
library;

import 'package:flutter/foundation.dart';

import 'ytm_models.dart';

sealed class YtmRoute {
  YtmRoute(this.title);
  final String title;
}

class YtmCollectionRoute extends YtmRoute {
  YtmCollectionRoute(this.browseId, super.title, [this.thumbnail = '']);
  final String browseId;
  final String thumbnail;
}

class YtmArtistRoute extends YtmRoute {
  YtmArtistRoute(this.browseId, super.title);
  final String browseId;
}

class YtmMoreRoute extends YtmRoute {
  YtmMoreRoute(super.title, this.more);
  final YtmMore more;
}

class YtmNav extends ChangeNotifier {
  YtmNav._();
  static final YtmNav i = YtmNav._();

  final List<YtmRoute> routes = [];

  void push(YtmRoute r) {
    routes.add(r);
    notifyListeners();
  }

  bool pop() {
    if (routes.isEmpty) return false;
    routes.removeLast();
    notifyListeners();
    return true;
  }

  void clear() {
    if (routes.isEmpty) return;
    routes.clear();
    notifyListeners();
  }
}
