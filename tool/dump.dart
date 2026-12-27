// CHỈ TRÊN NHÁNH emu-probe: lấy trang danh sách phát của một kênh (khách) để viết bộ đọc.
import 'dart:convert';
import 'dart:io';

final http = HttpClient();
final ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';
String two(int n) => n.toString().padLeft(2, '0');

Future<Map<String, dynamic>> call(String endpoint, Map<String, Object?> body) async {
  final d = DateTime.now().toUtc();
  final req = await http.postUrl(Uri.parse('https://www.youtube.com/youtubei/v1/$endpoint?prettyPrint=false'));
  req.headers
    ..contentType = ContentType.json
    ..set(HttpHeaders.userAgentHeader, ua)
    ..set('Origin', 'https://www.youtube.com');
  req.add(utf8.encode(jsonEncode({
    'context': {
      'client': {'clientName': 'WEB', 'clientVersion': '2.${d.year}${two(d.month)}${two(d.day)}.00.00', 'hl': 'vi', 'gl': 'VN'},
    },
    ...body,
  })));
  final res = await req.close();
  final text = await res.transform(utf8.decoder).join();
  print('$endpoint ${jsonEncode(body)} -> ${res.statusCode} ${text.length}');
  return jsonDecode(text) as Map<String, dynamic>;
}

List<Object?> findAll(Object? o, String key, [List<Object?>? out]) {
  out ??= [];
  if (o is Map) {
    if (o.containsKey(key)) out.add(o[key]);
    for (final v in o.values) findAll(v, key, out);
  } else if (o is List) {
    for (final v in o) findAll(v, key, out);
  }
  return out;
}

Future<void> main() async {
  Directory('out').createSync();
  Future<void> save(String n, Object? j) => File('out/$n.json').writeAsString(jsonEncode(j));
  var n = 0;
  for (final q in ['MixiGaming', 'Sơn Tùng M-TP Official']) {
    final s = await call('search', {'query': q, 'params': 'EgIQAg=='});
    final ch = findAll(s, 'browseId').whereType<String>().firstWhere((e) => e.startsWith('UC'), orElse: () => '');
    if (ch.isEmpty) continue;
    final tab = await call('browse', {'browseId': ch, 'params': 'EglwbGF5bGlzdHPyBgQKAkIA'});
    await save('lists$n', tab);
    final pl = findAll(tab, 'contentId').whereType<String>().firstWhere((e) => e.startsWith('PL'), orElse: () => '');
    final pl2 = findAll(tab, 'playlistId').whereType<String>().firstWhere((e) => e.startsWith('PL'), orElse: () => pl);
    if (pl2.isNotEmpty) await save('videos$n', await call('browse', {'browseId': 'VL$pl2'}));
    n++;
  }
  exit(0);
}
