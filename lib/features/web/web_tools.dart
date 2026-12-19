import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../core/widgets/neo_components.dart';

// ============================================================ tải xuống

enum DlState { running, done, failed }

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

  double? get fraction => total > 0 ? (received / total).clamp(0.0, 1.0) : null;
}

/// Trình tải xuống riêng của app: tải bằng đúng cookie và User-Agent của trang.
class DownloadCenter extends ChangeNotifier {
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
      final req = await client.getUrl(uri);
      if (userAgent.isNotEmpty) req.headers.set('User-Agent', userAgent);
      if (referer.isNotEmpty) req.headers.set('Referer', referer);
      try {
        final cookies = await CookieManager.instance().getCookies(url: WebUri(uri.toString()));
        if (cookies.isNotEmpty) {
          req.headers.set(
              'Cookie', cookies.map((c) => '${c.name}=${c.value}').join('; '));
        }
      } catch (_) {}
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
                          DlState.running => d.total > 0
                              ? '${_size(d.received)} / ${_size(d.total)}'
                              : _size(d.received),
                          DlState.done => 'Xong · ${_size(d.received)} · bấm để mở',
                          DlState.failed => 'Lỗi: ${d.error}',
                        };
                        return NeoTile(
                          child: ListTile(
                            leading: Icon(
                                d.state == DlState.done
                                    ? Icons.insert_drive_file_outlined
                                    : d.state == DlState.failed
                                        ? Icons.error_outline_rounded
                                        : Icons.downloading_rounded),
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
                              icon: const Icon(Icons.close_rounded),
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
  static bool? get(String host, String kind) => _m['$host|$kind'];
  static void set(String host, String kind, bool v) => _m['$host|$kind'] = v;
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
    BuildContext context, String host, PermissionRequest req) async {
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
    PermissionMemory.set(host, kind, allow);
  }
  if (!allow) return deny();
  final need = <Permission>[if (cam) Permission.camera, if (mic) Permission.microphone];
  final got = await need.request();
  final okAll = got.values.every((s) => s.isGranted);
  return okAll ? grant() : deny();
}

/// Trang xin vị trí: hỏi rồi xin quyền hệ thống.
Future<GeolocationPermissionShowPromptResponse> handleWebGeolocation(
    BuildContext context, String origin) async {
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
    PermissionMemory.set(host, 'geo', allow);
  }
  if (allow) {
    final st = await Permission.locationWhenInUse.request();
    allow = st.isGranted;
  }
  return GeolocationPermissionShowPromptResponse(
      origin: origin, allow: allow, retain: false);
}

// ===================================================== lỗi tải trang

/// Màn báo lỗi khi trang không mở được (mất mạng, sai địa chỉ, chứng chỉ).
class WebErrorPage extends StatelessWidget {
  const WebErrorPage({
    super.key,
    required this.message,
    required this.url,
    required this.onRetry,
    this.onProceed,
  });

  final String message;
  final String url;
  final VoidCallback onRetry;

  /// Có khi lỗi chứng chỉ: cho phép vẫn tiếp tục (không an toàn).
  final VoidCallback? onProceed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 120),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(onProceed != null ? Icons.gpp_maybe_outlined : Icons.cloud_off_rounded,
                  size: 54, color: cs.onSurfaceVariant),
              const SizedBox(height: 14),
              Text(onProceed != null ? 'Kết nối không an toàn' : 'Không mở được trang',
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
                    OutlinedButton(
                        onPressed: onProceed, child: const Text('Vẫn tiếp tục')),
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
