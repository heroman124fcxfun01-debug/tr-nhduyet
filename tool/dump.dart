// CHỈ TRÊN NHÁNH emu-probe: gọi thử InnerTube (khách) và ghi nguyên văn phản hồi để viết bộ đọc.
import 'dart:convert';
import 'dart:io';

final http = HttpClient();
final ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';
String two(int n) => n.toString().padLeft(2, '0');

Future<Map<String, dynamic>> call(String host, String client, String version, String endpoint, Map<String, Object?> body) async {
  final req = await http.postUrl(Uri.parse('https://$host/youtubei/v1/$endpoint?prettyPrint=false'));
  req.headers
    ..contentType = ContentType.json
    ..set(HttpHeaders.userAgentHeader, ua)
    ..set('Origin', 'https://$host')
    ..set(HttpHeaders.refererHeader, 'https://$host/');
  req.add(utf8.encode(jsonEncode({
    'context': {
      'client': {'clientName': client, 'clientVersion': version, 'hl': 'vi', 'gl': 'VN'},
      'user': {},
    },
    ...body,
  })));
  final res = await req.close();
  final text = await res.transform(utf8.decoder).join();
  print('$endpoint ${jsonEncode(body).substring(0, jsonEncode(body).length.clamp(0, 120))} -> ${res.statusCode} ${text.length}');
  return jsonDecode(text) as Map<String, dynamic>;
}

Object? find(Object? o, String key) {
  if (o is Map) {
    if (o.containsKey(key)) return o[key];
    for (final v in o.values) {
      final r = find(v, key);
      if (r != null) return r;
    }
  } else if (o is List) {
    for (final v in o) {
      final r = find(v, key);
      if (r != null) return r;
    }
  }
  return null;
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

Future<void> save(String name, Object? j) async {
  File('out/$name.json').writeAsStringSync(jsonEncode(j));
}

Future<void> main() async {
  Directory('out').createSync();
  final d = DateTime.now().toUtc();
  final mv = '1.${d.year}${two(d.month)}${two(d.day)}.01.00';
  final wv = '2.${d.year}${two(d.month)}${two(d.day)}.00.00';
  Future<Map<String, dynamic>> m(String e, Map<String, Object?> b) => call('music.youtube.com', 'WEB_REMIX', mv, e, b);
  Future<Map<String, dynamic>> w(String e, Map<String, Object?> b) => call('www.youtube.com', 'WEB', wv, e, b);

  String? browseOf(Map<String, dynamic> j, String prefix) {
    for (final b in findAll(j, 'browseEndpoint')) {
      final id = (b as Map)['browseId'];
      if (id is String && id.startsWith(prefix)) return id;
    }
    return null;
  }

  // --- YouTube Music ---
  final artists = await m('search', {'query': 'Sơn Tùng M-TP', 'params': 'EgWKAQIgAWoMEA4QChADEAQQCRAF'});
  final artist = browseOf(artists, 'UC');
  if (artist != null) await save('ytm_artist', await m('browse', {'browseId': artist}));
  final albums = await m('search', {'query': 'Sơn Tùng M-TP', 'params': 'EgWKAQIYAWoMEA4QChADEAQQCRAF'});
  final album = browseOf(albums, 'MPRE');
  if (album != null) await save('ytm_album', await m('browse', {'browseId': album}));
  final lists = await m('search', {'query': 'nhạc trẻ', 'params': 'EgeKAQQoADgBagwQDhAKEAMQBBAJEAU%3D'});
  final pl = browseOf(lists, 'VL');
  if (pl != null) await save('ytm_playlist', await m('browse', {'browseId': pl}));
  final songs = await m('search', {'query': 'Lạc Trôi', 'params': 'EgWKAQIIAWoMEA4QChADEAQQCRAF'});
  final vid = (find(songs, 'playlistItemData') as Map?)?['videoId'] as String?;
  if (vid != null) {
    await save('ytm_next', await m('next', {'videoId': vid, 'playlistId': 'RDAMVM$vid', 'isAudioOnly': true}));
  }
  await save('ytm_suggest', await m('music/get_search_suggestions', {'input': 'son tung'}));
  await save('ytm_home', await m('browse', {'browseId': 'FEmusic_home'}));

  // --- YouTube (bản web) ---
  final next = await w('next', {'videoId': 'jNQXAC9IVRw'});
  await save('yt_next', next);
  final owner = find(next, 'videoOwnerRenderer');
  var channel = owner == null ? null : ((find(owner, 'browseEndpoint') as Map?)?['browseId'] as String?);
  // Một kênh có cả video lẫn playlist để soát cấu trúc.
  final s = await w('search', {'query': 'VTV24'});
  channel = browseOf(s, 'UC') ?? channel;
  await save('yt_search', s);
  if (channel != null) {
    await save('yt_channel_home', await w('browse', {'browseId': channel}));
    await save('yt_channel_videos', await w('browse', {'browseId': channel, 'params': 'EgZ2aWRlb3PyBgQKAjoA'}));
    final p = await w('browse', {'browseId': channel, 'params': 'EglwbGF5bGlzdHPyBgQKAkIA'});
    await save('yt_channel_playlists', p);
    String? list;
    for (final c in findAll(p, 'contentId')) {
      if (c is String && c.startsWith('PL')) {
        list = c;
        break;
      }
    }
    list ??= (find(p, 'gridPlaylistRenderer') as Map?)?['playlistId'] as String?;
    if (list != null) await save('yt_playlist', await w('browse', {'browseId': 'VL$list'}));
    final cont = find(await w('browse', {'browseId': channel, 'params': 'EgZ2aWRlb3PyBgQKAjoA'}), 'continuationCommand') as Map?;
    if (cont != null) await save('yt_channel_videos_more', await w('browse', {'continuation': cont['token']}));
  }
  print('done channel=$channel artist=$artist album=$album playlist=$pl video=$vid');
  http.close(force: true);
}
