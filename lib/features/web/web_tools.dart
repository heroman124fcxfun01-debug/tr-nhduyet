import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/yt_jar.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/lux.dart';
import '../../core/toast.dart';
import '../../core/widgets/neo_components.dart';
import '../../core/widgets/neo_controls.dart';

// ============================================================ tải xuống

enum DlState { running, done, failed }

/// Mở luồng YouTube đúng kiểu trình phát NewPipe đang dùng: gửi POST, xưng đúng tên trình đã lấy luồng
/// ([ua]), đoạn cần lấy nằm trong địa chỉ (tham số "range"); tự đi theo chuyển hướng.
Future<HttpClientResponse> openYtStream(HttpClient client, Uri uri, String ua) async {
  for (var hop = 0;; hop++) {
    final req = await client.postUrl(uri);
    req.followRedirects = false;
    req.headers.set('user-agent', ua);
    req.headers.set('te', 'trailers');
    req.contentLength = 2;
    req.add(const [0x78, 0]);
    final res = await req.close();
    final to = res.headers.value('location');
    if (hop >= 4 || to == null || !const {301, 302, 303, 307, 308}.contains(res.statusCode)) return res;
    await res.drain<void>();
    uri = uri.resolve(to);
  }
}

/// Cả tệp YouTube trong một lần tải (khi không biết dung lượng hoặc tải chia đoạn không được).
Stream<List<int>> ytWholeStream(Uri uri, String ua) async* {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final res = await openYtStream(client, uri, ua);
    if (res.statusCode != 200 && res.statusCode != 206) {
      await res.drain<void>();
      throw 'YouTube từ chối (HTTP ${res.statusCode})';
    }
    yield* res;
  } finally {
    client.close(force: true);
  }
}

/// Một phần cần tải rời trước khi ghép hoặc đổi định dạng.
class DlPart {
  DlPart(this.uri, this.total, this.ext, {this.fallback, this.ua = ''});

  /// Khác rỗng = luồng YouTube, tải kiểu [openYtStream].
  final String ua;
  final Uri uri;
  final int total;
  final String ext;
  final Stream<List<int>> Function()? fallback;
}

class DownloadItem {
  DownloadItem(this.url, this.name);
  final String url;
  String name;
  String path = '';
  int received = 0;
  int total = -1;
  DlState state = DlState.running;
  String error = '';
  bool cancelled = false;

  /// Việc đang làm sau khi tải xong các phần (ghép, đổi định dạng); rỗng là không có.
  String phase = '';

  /// Thư mục con trong Download (ví dụ 'YouTube'); rỗng là thư mục chung.
  String sub = '';

  double? get fraction => total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// Trình tải xuống riêng của app: tải bằng đúng cookie và User-Agent của trang.
class DownloadCenter extends ChangeNotifier {
  DateTime _toldAt = DateTime(2000);
  Timer? _tellLater;

  /// Đang tải thì dữ liệu về hàng trăm mẩu mỗi giây; chỉ báo giao diện tối đa 5 lần mỗi giây
  /// (lần cuối luôn được gửi) để cuộn và chuyển trang không bị giật.
  @override
  void notifyListeners() {
    if (_tellLater != null) return;
    final wait = 200 - DateTime.now().difference(_toldAt).inMilliseconds;
    if (wait <= 0) {
      _toldAt = DateTime.now();
      super.notifyListeners();
    } else {
      _tellLater = Timer(Duration(milliseconds: wait), () {
        _tellLater = null;
        _toldAt = DateTime.now();
        super.notifyListeners();
      });
    }
  }

  DownloadCenter._();
  static final DownloadCenter instance = DownloadCenter._();

  final List<DownloadItem> items = [];

  static String _clean(String n) {
    final s = n.replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001f]'), '_').trim();
    return s.isEmpty ? 'tep_tai_ve' : s;
  }

  static String _nameFromUrl(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.pathSegments.isEmpty) return 'tep_tai_ve';
    final last = u.pathSegments.last;
    return last.isEmpty ? 'tep_tai_ve' : Uri.decodeComponent(last);
  }

  Future<Directory> _dir() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/Download');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  /// Thư mục con trong Download, tạo nếu chưa có.
  Future<Directory> dirSub(String sub) async {
    final root = await _dir();
    final d = Directory('${root.path}/$sub');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  File _unique(Directory d, String name) {
    var f = File('${d.path}/$name');
    if (!f.existsSync()) return f;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    var n = 1;
    while (f.existsSync()) {
      f = File('${d.path}/$stem ($n)$ext');
      n++;
    }
    return f;
  }

  /// Bắt đầu tải [url]. Trả về mục tải để theo dõi, hoặc null nếu không tải được kiểu link này.
  Future<DownloadItem?> start(String url,
      {String? suggested, String userAgent = '', String referer = ''}) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final item = DownloadItem(url,
        _clean(suggested != null && suggested.isNotEmpty ? suggested : _nameFromUrl(url)));
    items.insert(0, item);
    notifyListeners();
    unawaited(_run(item, uri, userAgent, referer));
    return item;
  }

  Future<void> _run(
      DownloadItem item, Uri uri, String userAgent, String referer) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    IOSink? sink;
    try {
      final dir = await _dir();
      if (uri.scheme == 'data') {
        final data = uri.data;
        if (data == null) throw 'Link dữ liệu không hợp lệ';
        final f = _unique(dir, item.name);
        await f.writeAsBytes(data.contentAsBytes());
        item.path = f.path;
        item.received = item.total = await f.length();
        item.state = DlState.done;
        notifyListeners();
        return;
      }
      if (uri.scheme != 'http' && uri.scheme != 'https') {
        throw 'Chưa hỗ trợ tải kiểu link ${uri.scheme}:';
      }
      final hdr = <String, String>{};
      if (userAgent.isNotEmpty) hdr['User-Agent'] = userAgent;
      if (referer.isNotEmpty) hdr['Referer'] = referer;
      try {
        final cookies = YtJar.shared
            ? await YtJar.cookies(uri.toString())
            : await CookieManager.instance().getCookies(url: WebUri(uri.toString()));
        if (cookies.isNotEmpty) {
          hdr['Cookie'] = cookies.map((c) => '${c.name}=${c.value}').join('; ');
        }
      } catch (_) {}
      final req = await client.getUrl(uri);
      hdr.forEach(req.headers.set);
      final res = await req.close();
      if (res.statusCode >= 400) throw 'Máy chủ trả lỗi ${res.statusCode}';
      // Tên tệp từ tiêu đề Content-Disposition nếu có.
      final cd = res.headers.value('content-disposition') ?? '';
      final m = RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''', caseSensitive: false)
          .firstMatch(cd);
      if (m != null && (item.name == 'tep_tai_ve' || !item.name.contains('.'))) {
        try {
          item.name = _clean(Uri.decodeComponent(m.group(1)!));
        } catch (_) {}
      }
      item.total = res.contentLength;
      final f = _unique(dir, item.name);
      item.path = f.path;
      item.name = f.uri.pathSegments.last;
      // Máy chủ cho tải từng đoạn và tệp đủ lớn: bỏ luồng này, tải song song nhiều luồng.
      final ranges = (res.headers.value('accept-ranges') ?? '').toLowerCase() == 'bytes' &&
          (res.headers.value('content-encoding') ?? '').isEmpty &&
          item.total >= 3 * 1024 * 1024 &&
          threads > 1;
      if (ranges) {
        client.close(force: true);
        try {
          await _fetchParallel(item, uri, hdr, item.total, f);
          item.state = DlState.done;
          return;
        } catch (e) {
          if (item.cancelled) rethrow;
          // Song song lỗi (máy chủ từ chối Range...): tải lại một luồng từ đầu.
          item.received = 0;
          final c2 = HttpClient()..connectionTimeout = const Duration(seconds: 20);
          try {
            final r2 = await c2.getUrl(uri);
            hdr.forEach(r2.headers.set);
            final s2 = await r2.close();
            if (s2.statusCode >= 400) throw 'Máy chủ trả lỗi ${s2.statusCode}';
            final w = f.openWrite();
            try {
              await for (final chunk in s2) {
                if (item.cancelled) throw 'Đã hủy';
                w.add(chunk);
                item.received += chunk.length;
              }
              await w.flush();
            } finally {
              await w.close();
            }
            item.state = DlState.done;
            return;
          } finally {
            c2.close(force: true);
          }
        }
      }
      sink = f.openWrite();
      var tick = 0;
      await for (final chunk in res) {
        if (item.cancelled) throw 'Đã hủy';
        sink.add(chunk);
        item.received += chunk.length;
        if (++tick % 8 == 0) notifyListeners();
      }
      await sink.flush();
      await sink.close();
      sink = null;
      item.state = DlState.done;
    } catch (e) {
      item.state = DlState.failed;
      item.error = '$e';
      try {
        await sink?.close();
        if (item.path.isNotEmpty) File(item.path).deleteSync();
      } catch (_) {}
    } finally {
      client.close(force: true);
      notifyListeners();
    }
  }

  /// Số luồng tải song song cho mỗi tệp (1 đến 16), nhớ trong máy.
  static int threads = 8;

  static Future<void> loadThreads() async {
    try {
      final p = await SharedPreferences.getInstance();
      threads = (p.getInt('dl_threads') ?? 8).clamp(1, 16);
    } catch (_) {}
  }

  Future<void> setThreads(int n) async {
    threads = n.clamp(1, 16);
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('dl_threads', threads);
    } catch (_) {}
  }

  /// Tải một tệp bằng nhiều kết nối cùng lúc: chia thành đoạn 2 MB, mỗi luồng lấy đoạn kế tiếp
  /// ngay khi xong đoạn trước (không nghỉ giữa các đoạn), ghi thẳng vào đúng vị trí trong tệp.
  Future<void> _fetchParallel(DownloadItem item, Uri uri, Map<String, String> headers,
      int total, File f, {String ua = ''}) async {
    final raf = await f.open(mode: FileMode.write);
    var lock = Future<void>.value();
    Future<void> write(int pos, List<int> data) {
      lock = lock.then((_) async {
        await raf.setPosition(pos);
        await raf.writeFrom(data);
      });
      return lock;
    }

    const seg = 2 * 1024 * 1024;
    final count = (total / seg).ceil();
    var next = 0;
    Object? fail;
    Future<void> worker() async {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
      try {
        while (fail == null) {
          if (item.cancelled) throw 'Đã hủy';
          final k = next++;
          if (k >= count) break;
          final start = k * seg;
          final end = (start + seg < total ? start + seg : total) - 1;
          for (var attempt = 0;; attempt++) {
            var got = 0;
            try {
              final HttpClientResponse res;
              if (ua.isEmpty) {
                final req = await client.getUrl(uri);
                headers.forEach(req.headers.set);
                req.headers.set('Range', 'bytes=$start-$end');
                res = await req.close();
              } else {
                res = await openYtStream(client, Uri.parse('$uri&range=$start-$end'), ua);
              }
              if (res.statusCode != 206 && (ua.isEmpty || res.statusCode != 200)) {
                await res.drain<void>();
                throw 'HTTP ${res.statusCode}';
              }
              var pos = start;
              await for (final chunk in res) {
                if (item.cancelled) throw 'Đã hủy';
                await write(pos, chunk);
                pos += chunk.length;
                got += chunk.length;
                item.received += chunk.length;
              }
              if (pos != end + 1) throw 'Thiếu dữ liệu';
              break;
            } catch (e) {
              item.received -= got;
              if (item.cancelled || attempt >= 3) rethrow;
            }
          }
          notifyListeners();
        }
      } catch (e) {
        fail ??= e;
      } finally {
        client.close(force: true);
      }
    }

    try {
      // YouTube hạ tốc nếu mở quá nhiều kết nối cùng lúc.
      final n = threads.clamp(1, ua.isEmpty ? 16 : 4);
      await Future.wait([for (var i = 0; i < n && i < count; i++) worker()]);
      await lock;
      if (fail != null) throw fail!;
    } finally {
      await raf.close();
    }
  }

  /// Tải [uri] bằng nhiều luồng (video YouTube...). Lỗi thì quay về tải một luồng bằng [fallback].
  Future<DownloadItem> startMulti(String name, Uri uri, int total,
      {Stream<List<int>> Function()? fallback, String sub = '', String ua = ''}) async {
    final item = DownloadItem('', _clean(name))..sub = sub;
    item.total = total;
    items.insert(0, item);
    notifyListeners();
    unawaited(() async {
      try {
        final dir = sub.isEmpty ? await _dir() : await dirSub(sub);
        final f = _unique(dir, item.name);
        item.path = f.path;
        item.name = f.uri.pathSegments.last;
        try {
          if (total < 1) throw 'Không biết dung lượng';
          await _fetchParallel(item, uri, const {}, total, f, ua: ua);
        } catch (e) {
          if (item.cancelled || fallback == null) rethrow;
          item.received = 0;
          final sink = f.openWrite();
          try {
            await for (final chunk in fallback()) {
              if (item.cancelled) throw 'Đã hủy';
              sink.add(chunk);
              item.received += chunk.length;
              notifyListeners();
            }
            await sink.flush();
          } finally {
            await sink.close();
          }
        }
        item.state = DlState.done;
      } catch (e) {
        item.state = DlState.failed;
        item.error = '$e';
        try {
          if (item.path.isNotEmpty) File(item.path).deleteSync();
        } catch (_) {}
      } finally {
        notifyListeners();
      }
    }());
    return item;
  }

  /// Tải nhiều phần rời vào thư mục tạm rồi chạy [convert] (ví dụ ffmpeg ghép video với tiếng, hoặc đổi sang mp3).
  /// [convert] trả null nếu xong, hoặc chữ báo lỗi. Thanh tiến độ chạy theo dung lượng các phần.
  Future<DownloadItem> startConvert(String name, List<DlPart> parts,
      Future<String?> Function(List<File> temps, File out) convert,
      {String sub = ''}) async {
    final item = DownloadItem('', _clean(name))..sub = sub;
    item.total = parts.fold<int>(0, (a, p) => a + p.total);
    items.insert(0, item);
    notifyListeners();
    final temps = <File>[];
    unawaited(() async {
      try {
        final dir = sub.isEmpty ? await _dir() : await dirSub(sub);
        final f = _unique(dir, item.name);
        item.path = f.path;
        item.name = f.uri.pathSegments.last;
        final tmpDir = await getTemporaryDirectory();
        var done = 0;
        for (var i = 0; i < parts.length; i++) {
          final p = parts[i];
          final t = File('${tmpDir.path}/cw_${DateTime.now().microsecondsSinceEpoch}_$i.${p.ext}');
          temps.add(t);
          final one = DownloadItem('', 'tmp')..total = p.total;
          final base = done;
          final timer = Timer.periodic(const Duration(milliseconds: 300), (_) {
            if (item.cancelled) one.cancelled = true;
            item.received = base + one.received;
            notifyListeners();
          });
          try {
            try {
              if (p.total < 1) throw 'Không biết dung lượng';
              await _fetchParallel(one, p.uri, const {}, p.total, t, ua: p.ua);
            } catch (e) {
              if (item.cancelled || p.fallback == null) rethrow;
              one.received = 0;
              final sink = t.openWrite();
              try {
                await for (final chunk in p.fallback!()) {
                  if (item.cancelled) throw 'Đã hủy';
                  sink.add(chunk);
                  one.received += chunk.length;
                }
                await sink.flush();
              } finally {
                await sink.close();
              }
            }
          } finally {
            timer.cancel();
          }
          done += p.total;
          item.received = done;
          notifyListeners();
        }
        if (item.cancelled) throw 'Đã hủy';
        item.phase = 'Đang xử lý (ghép/đổi định dạng)…';
        notifyListeners();
        final err = await convert(temps, f);
        if (err != null) throw err;
        item.phase = '';
        try {
          item.received = f.lengthSync();
          item.total = item.received;
        } catch (_) {}
        item.state = DlState.done;
      } catch (e) {
        item.state = DlState.failed;
        item.error = '$e';
        item.phase = '';
        try {
          if (item.path.isNotEmpty && File(item.path).existsSync()) File(item.path).deleteSync();
        } catch (_) {}
      } finally {
        for (final t in temps) {
          try {
            if (t.existsSync()) t.deleteSync();
          } catch (_) {}
        }
        notifyListeners();
      }
    }());
    return item;
  }

  /// Tải từ một luồng byte có sẵn (ví dụ video YouTube). [open] trả luồng, [total] là dung lượng nếu biết.
  Future<DownloadItem> startStream(String name, Stream<List<int>> Function() open,
      {int total = -1}) async {
    final item = DownloadItem('', _clean(name));
    item.total = total;
    items.insert(0, item);
    notifyListeners();
    unawaited(_runStream(item, open));
    return item;
  }

  Future<void> _runStream(DownloadItem item, Stream<List<int>> Function() open) async {
    IOSink? sink;
    try {
      final dir = await _dir();
      final f = _unique(dir, item.name);
      item.path = f.path;
      item.name = f.uri.pathSegments.last;
      sink = f.openWrite();
      var tick = 0;
      await for (final chunk in open()) {
        if (item.cancelled) throw 'Đã hủy';
        sink.add(chunk);
        item.received += chunk.length;
        if (++tick % 8 == 0) notifyListeners();
      }
      await sink.flush();
      await sink.close();
      sink = null;
      item.state = DlState.done;
    } catch (e) {
      item.state = DlState.failed;
      item.error = '$e';
      try {
        await sink?.close();
        if (item.path.isNotEmpty) File(item.path).deleteSync();
      } catch (_) {}
    } finally {
      notifyListeners();
    }
  }

  void remove(DownloadItem i) {
    i.cancelled = true;
    items.remove(i);
    notifyListeners();
  }

  void clearFinished() {
    items.removeWhere((i) => i.state != DlState.running);
    notifyListeners();
  }
}

String _size(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1024 * 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

Future<void> showDownloads(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final center = DownloadCenter.instance;
      return ListenableBuilder(
        listenable: center,
        builder: (ctx, _) {
          final h = MediaQuery.of(ctx).size.height * 0.7;
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NeoSheetHeader(title: 'Tải xuống'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Row(
                    children: [
                      const Text('Số luồng tải', style: TextStyle(fontSize: 13)),
                      const Spacer(),
                      for (final n in const [1, 4, 8, 12, 16])
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: ChoiceChip(
                            label: Text('$n', style: const TextStyle(fontSize: 12.5)),
                            selected: DownloadCenter.threads == n,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => center.setThreads(n),
                          ),
                        ),
                    ],
                  ),
                ),
                if (center.items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Text('Chưa có tệp nào.\nGiữ lâu lên ảnh hoặc bấm link tải để tải về.',
                        textAlign: TextAlign.center),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                      itemCount: center.items.length,
                      itemBuilder: (_, i) {
                        final d = center.items[i];
                        final sub = switch (d.state) {
                          DlState.running => d.phase.isNotEmpty
                              ? d.phase
                              : d.total > 0
                                  ? '${_size(d.received)} / ${_size(d.total)}'
                                  : _size(d.received),
                          DlState.done => 'Xong · ${_size(d.received)} · bấm để mở',
                          DlState.failed => 'Lỗi: ${d.error}',
                        };
                        return NeoTile(
                          child: ListTile(
                            leading: PhosphorIcon(
                                d.state == DlState.done
                                    ? PhosphorIconsDuotone.file
                                    : d.state == DlState.failed
                                        ? PhosphorIconsDuotone.warningCircle
                                        : PhosphorIconsDuotone.arrowCircleDown),
                            title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
                                if (d.state == DlState.running)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: LinearProgressIndicator(value: d.fraction),
                                  ),
                              ],
                            ),
                            trailing: IconButton(
                              icon: const PhosphorIcon(PhosphorIconsDuotone.x),
                              onPressed: () => center.remove(d),
                            ),
                            onTap: d.state == DlState.done
                                ? () async {
                                    final r = await OpenFilex.open(d.path);
                                    if (r.type != ResultType.done && ctx.mounted) {
                                      showToast(ctx, 'Không mở được tệp: ${r.message}');
                                    }
                                  }
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Tệp lưu trong: Android/data/com.cubix.cubix/files/Download',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: center.clearFinished,
                        child: const Text('Xóa danh sách'),
                      ),
                    ],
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

// ================================================================ quyền

/// Nhớ lựa chọn cho từng trang trong phiên này, để không hỏi lại.
class PermissionMemory {
  static final Map<String, bool> _m = {};
  static bool _loaded = false;
  static const _k = 'web_site_perms_v1';

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        j.forEach((k, v) => _m.putIfAbsent(k, () => v == true));
      }
    } catch (_) {}
  }

  static Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(_m));
    } catch (_) {}
  }

  // Tab riêng tư: nhớ tạm trong phiên, không ghi ra máy (không để lộ trang đã vào).
  static final Map<String, bool> _session = {};

  static bool? get(String host, String kind) =>
      _session['$host|$kind'] ?? _m['$host|$kind'];
  static void set(String host, String kind, bool v, {bool persist = true}) {
    if (!persist) {
      _session['$host|$kind'] = v;
      return;
    }
    _m['$host|$kind'] = v;
    _save();
  }

  static void remove(String key) {
    _m.remove(key);
    _save();
  }

  static void clear() {
    _m.clear();
    _save();
  }

  static Map<String, bool> get all => Map.unmodifiable(_m);
}

String _permKind(String k) => switch (k) {
      'cam' => 'Camera',
      'mic' => 'Micro',
      'cammic' => 'Camera và micro',
      'geo' => 'Vị trí',
      _ => k,
    };

/// Trang không có https: hỏi trước khi mở bằng http (dữ liệu không được mã hóa, dễ bị nghe lén).
Future<bool> confirmHttp(BuildContext context, String host) => _askYesNo(context,
    title: 'Trang không được mã hóa',
    body: '$host không hỗ trợ https nên mọi dữ liệu gửi đi (kể cả mật khẩu) đều có thể bị người khác đọc. Vẫn mở bằng http?');

/// Trang tự bắt tải tệp: hỏi trước, tránh tải ngầm.
Future<bool> confirmDownload(BuildContext context, String name, String host) =>
    _askYesNo(context,
        title: 'Tải tệp về máy?',
        body: '${host.isEmpty ? 'Trang này' : host} muốn tải "${name.isEmpty ? 'một tệp' : name}". Chỉ tải nếu bạn tin trang này.');

/// Danh sách quyền đã cho phép hoặc chặn theo từng trang; bấm xóa để trang hỏi lại lần sau.
Future<void> showSitePermissions(BuildContext context) async {
  await PermissionMemory.load();
  if (!context.mounted) return;
  await showNeoFloatingDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final e = PermissionMemory.all.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key));
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Quyền của trang',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              if (e.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Chưa có trang nào được cho phép hoặc chặn. Khi trang xin camera, micro hay vị trí, lựa chọn của bạn sẽ hiện ở đây.',
                      style: TextStyle(fontSize: 13.5, height: 1.4)),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(ctx).height * 0.5),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final it in e)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(it.key.split('|').first,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 14, fontWeight: FontWeight.w700)),
                                    Text(
                                        '${_permKind(it.key.split('|').last)}: ${it.value ? 'Cho phép' : 'Chặn'}',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            color: it.value
                                                ? Lux.accentText(Lux.isDark(context))
                                                : AppColors.coralRed)),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  PermissionMemory.remove(it.key);
                                  setS(() {});
                                },
                                icon: const PhosphorIcon(PhosphorIconsDuotone.trash, size: 20),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (e.isNotEmpty)
                    Expanded(
                      child: NeoBlockButton(
                        text: 'Xóa hết',
                        onTap: () {
                          PermissionMemory.clear();
                          setS(() {});
                        },
                      ),
                    ),
                  if (e.isNotEmpty) const SizedBox(width: 10),
                  Expanded(
                    child: NeoBlockButton(
                      text: 'Xong',
                      fill: AppColors.emeraldGreen,
                      foreground: Colors.white,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<bool> _askYesNo(BuildContext context,
    {required String title, required String body}) async {
  final ok = await showNeoFloatingDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(fontSize: 13.5, height: 1.4)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: NeoBlockButton(
                    text: 'Chặn', onTap: () => Navigator.of(ctx).pop(false)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NeoBlockButton(
                  text: 'Cho phép',
                  fill: AppColors.emeraldGreen,
                  foreground: Colors.white,
                  onTap: () => Navigator.of(ctx).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

/// Xử lý yêu cầu camera, micro, DRM của trang: hỏi người dùng, xin quyền hệ thống rồi trả lời.
Future<PermissionResponse> handleWebPermission(
    BuildContext context, String host, PermissionRequest req,
    {bool incognito = false}) async {
  var cam = false, mic = false, drm = false, other = false;
  for (final r in req.resources) {
    final s = r.toString().toLowerCase();
    if (s.contains('video') || s.contains('camera')) {
      cam = true;
    } else if (s.contains('audio') || s.contains('mic')) {
      mic = true;
    } else if (s.contains('protected')) {
      drm = true;
    } else {
      other = true;
    }
  }
  PermissionResponse deny() =>
      PermissionResponse(resources: req.resources, action: PermissionResponseAction.DENY);
  PermissionResponse grant() =>
      PermissionResponse(resources: req.resources, action: PermissionResponseAction.GRANT);

  if (other && !cam && !mic && !drm) return deny();
  // DRM (xem phim bản quyền) cho phép luôn, không cần hỏi.
  if (!cam && !mic) return drm ? grant() : deny();

  final kind = '${cam ? 'cam' : ''}${mic ? 'mic' : ''}';
  var allow = PermissionMemory.get(host, kind);
  if (allow == null) {
    if (!context.mounted) return deny();
    final what = cam && mic
        ? 'camera và micro'
        : cam
            ? 'camera'
            : 'micro';
    allow = await _askYesNo(context,
        title: 'Cho phép dùng $what?',
        body: '${host.isEmpty ? 'Trang này' : host} muốn dùng $what của máy.');
    PermissionMemory.set(host, kind, allow, persist: !incognito);
  }
  if (!allow) return deny();
  final need = <Permission>[if (cam) Permission.camera, if (mic) Permission.microphone];
  final got = await need.request();
  final okAll = got.values.every((s) => s.isGranted);
  return okAll ? grant() : deny();
}

/// Trang xin vị trí: hỏi rồi xin quyền hệ thống.
Future<GeolocationPermissionShowPromptResponse> handleWebGeolocation(
    BuildContext context, String origin,
    {bool incognito = false}) async {
  final host = Uri.tryParse(origin)?.host ?? origin;
  var allow = PermissionMemory.get(host, 'geo');
  if (allow == null) {
    if (!context.mounted) {
      return GeolocationPermissionShowPromptResponse(
          origin: origin, allow: false, retain: false);
    }
    allow = await _askYesNo(context,
        title: 'Cho phép dùng vị trí?',
        body: '$host muốn biết vị trí của bạn.');
    PermissionMemory.set(host, 'geo', allow, persist: !incognito);
  }
  if (allow) {
    final st = await Permission.locationWhenInUse.request();
    allow = st.isGranted;
  }
  return GeolocationPermissionShowPromptResponse(
      origin: origin, allow: allow, retain: false);
}

// ================================================ biểu ngữ cookie

/// Tự từ chối hoặc ẩn biểu ngữ xin cookie phổ biến, mở lại cuộn trang nếu bị khóa.
const String cookieBannerJs = r'''
(function () {
  var rejectSel = [
    '#onetrust-reject-all-handler', '#CybotCookiebotDialogBodyButtonDecline',
    'button[aria-label*="Reject" i]', 'button[aria-label*="Từ chối" i]',
    '.fc-cta-do-not-consent', '#truste-consent-required', '.cc-deny', '.cmp-reject'
  ];
  var hideSel = [
    '#onetrust-banner-sdk', '#onetrust-consent-sdk', '#CybotCookiebotDialog',
    '.fc-consent-root', '#cookie-law-info-bar', '.cc-window', '.cookie-banner',
    '#cookie-banner', '#cookieNotice', '.cookie-notice', '[id*="cookie-consent" i]',
    '[class*="cookie-consent" i]', '[class*="cookieconsent" i]'
  ];
  function run() {
    rejectSel.forEach(function (s) {
      var b = document.querySelector(s);
      if (b) { try { b.click(); } catch (e) {} }
    });
    hideSel.forEach(function (s) {
      document.querySelectorAll(s).forEach(function (n) { n.style.display = 'none'; });
    });
    if (document.body && document.body.style.overflow === 'hidden' &&
        !document.getElementById('__cwReader')) document.body.style.overflow = '';
  }
  var n = 0;
  var t = setInterval(function () { run(); if (++n > 6) clearInterval(t); }, 700);
  run();
})();
''';

// ===================================================== chế độ đọc

/// Bật/tắt chế độ đọc: lấy phần bài viết chính, hiện chữ lớn, nền dịu.
const String readerJs = r'''
(function () {
  var old = document.getElementById('__cwReader');
  if (old) { old.remove(); var ox = document.getElementById('__cwReaderX'); if (ox) ox.remove(); document.documentElement.style.overflow = ''; return 'off'; }
  var cands = Array.prototype.slice.call(document.querySelectorAll(
    'article,main,[role=main],#content,#main,.post,.entry-content,.article,.post-content,.content'));
  cands.push(document.body);
  var best = null, bestScore = 0;
  cands.forEach(function (el) {
    var ps = el.querySelectorAll('p');
    var len = 0;
    ps.forEach(function (p) { len += (p.innerText || '').length; });
    if (len > bestScore) { bestScore = len; best = el; }
  });
  if (!best || bestScore < 200) return 'none';
  var c = best.cloneNode(true);
  c.querySelectorAll('script,style,nav,aside,form,iframe,button,svg,noscript,footer,header,[class*=ad-],[class*=advert],[class*=share],[class*=comment]')
    .forEach(function (n) { n.remove(); });
  c.querySelectorAll('*').forEach(function (n) { n.removeAttribute('style'); n.removeAttribute('class'); n.removeAttribute('id'); });
  var box = document.createElement('div');
  box.id = '__cwReader';
  box.style.cssText = 'position:fixed;inset:0;z-index:2147483647;overflow:auto;background:#faf7f0;color:#222;font:18px/1.75 Georgia,serif;padding:60px 18px 80px;-webkit-text-size-adjust:100%';
  var inner = document.createElement('div');
  inner.style.cssText = 'max-width:720px;margin:0 auto';
  var h = document.createElement('h1');
  h.textContent = document.title;
  h.style.cssText = 'font:700 24px/1.3 sans-serif;margin:0 0 18px';
  inner.appendChild(h);
  inner.appendChild(c);
  inner.querySelectorAll('img,video').forEach(function (m) { m.style.maxWidth = '100%'; m.style.height = 'auto'; });
  var x = document.createElement('div');
  x.textContent = '\u2715 Tho\u00e1t ch\u1ebf \u0111\u1ed9 \u0111\u1ecdc';
  x.style.cssText = 'position:fixed;top:10px;right:12px;z-index:2147483647;background:#222;color:#fff;font:600 13px sans-serif;padding:8px 12px;border-radius:18px';
  x.id = '__cwReaderX';
  x.onclick = function () { box.remove(); x.remove(); document.documentElement.style.overflow = ''; };
  box.appendChild(inner);
  document.body.appendChild(box);
  document.body.appendChild(x);
  box.id = '__cwReader';
  document.documentElement.style.overflow = 'hidden';
  return 'on';
})()
''';

// ===================================================== lỗi tải trang

/// Màn báo lỗi khi trang không mở được (mất mạng, sai địa chỉ, chứng chỉ).
class WebErrorPage extends StatelessWidget {
  const WebErrorPage({
    super.key,
    required this.message,
    required this.url,
    required this.onRetry,
    this.insecure = false,
    this.onProceed,
  });

  final String message;
  final String url;
  final VoidCallback onRetry;

  /// Lỗi chứng chỉ.
  final bool insecure;

  /// Có thì cho bấm "Vẫn tiếp tục" (sẽ hỏi xác nhận 2 lần).
  final VoidCallback? onProceed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 146),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PhosphorIcon(insecure ? PhosphorIconsDuotone.shieldWarning : PhosphorIconsDuotone.cloudSlash,
                  size: 54, color: cs.onSurfaceVariant),
              const SizedBox(height: 14),
              Text(insecure ? 'Kết nối không an toàn' : 'Không mở được trang',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
              const SizedBox(height: 4),
              Text(url,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              const SizedBox(height: 18),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton(onPressed: onRetry, child: const Text('Thử lại')),
                  if (onProceed != null) ...[
                    const SizedBox(width: 10),
                    OutlinedButton(onPressed: onProceed, child: const Text('Vẫn tiếp tục')),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dịch mã lỗi của WebView sang tiếng Việt dễ hiểu.
String friendlyWebError(String raw) {
  final s = raw.toUpperCase();
  if (s.contains('INTERNET_DISCONNECTED') || s.contains('NETWORK_CHANGED')) {
    return 'Không có kết nối mạng. Kiểm tra Wi-Fi hoặc dữ liệu di động.';
  }
  if (s.contains('NAME_NOT_RESOLVED')) {
    return 'Không tìm thấy máy chủ. Kiểm tra lại địa chỉ.';
  }
  if (s.contains('TIMED_OUT')) return 'Trang phản hồi quá lâu.';
  if (s.contains('CONNECTION_REFUSED') || s.contains('CONNECTION_RESET')) {
    return 'Máy chủ từ chối kết nối.';
  }
  if (s.contains('CERT') || s.contains('SSL')) {
    return 'Chứng chỉ bảo mật của trang không hợp lệ.';
  }
  return raw;
}

/// Đảo màu trang cho chế độ tối; ảnh, video, khung nhúng đảo lại để giữ nguyên.
const String darkWebOnJs = r'''
(function () {
  var s = document.getElementById('__cwDark');
  if (!s) {
    s = document.createElement('style');
    s.id = '__cwDark';
    (document.head || document.documentElement).appendChild(s);
  }
  s.textContent = 'html{filter:invert(1) hue-rotate(180deg) !important;background:#fff !important}' +
    'img,video,canvas,picture,iframe,svg image,[style*="background-image"]{filter:invert(1) hue-rotate(180deg) !important}';
})();
''';

const String darkWebOffJs =
    "(function(){var s=document.getElementById('__cwDark');if(s)s.remove();})();";
