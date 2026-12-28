import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/select.dart';
import '../music_models.dart';
import '../music_player.dart';
import '../../../core/yt_jar.dart';

/// Địa chỉ gốc của trang chứa trình phát. YouTube bắt buộc ứng dụng gửi Referer là mã gói của app,
/// thiếu thì báo lỗi 153.
const _origin = 'https://com.cubix.cubix';

/// Chiều cao khung trình phát chính thức (YouTube yêu cầu khung tối thiểu 200x200 và phải nhìn thấy).
double embedHeight(String source) => switch (source) {
      'ytmusic' => 202,
      'soundcloud' => 166,
      _ => 152,
    };

/// Khung chứa trình phát nhúng chính thức của YouTube / SoundCloud / Spotify.
/// Chỉ tạo WebView khi [MusicPlayer] đang phát một bài kiểu nhúng.
class EmbedHost extends StatefulWidget {
  const EmbedHost({super.key});

  @override
  State<EmbedHost> createState() => _EmbedHostState();
}

class _EmbedHostState extends State<EmbedHost> with WidgetsBindingObserver {
  bool _visible = true;
  bool _front = true;

  MusicPlayer get p => MusicPlayer.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // TickerMode tắt khi người dùng sang mục khác của app.
    _visible = TickerMode.of(context);
    _guard();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _front = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    _guard();
  }

  /// Điều khoản YouTube không cho phát khi trình phát bị che hoặc chạy nền.
  void _guard() {
    if ((!_visible || !_front) && p.current?.source == 'ytmusic' && p.embed) {
      unawaited(p.pause());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Select<int>(
      listenable: p,
      // Chỉ dựng lại khi mở bài khác, không phải mỗi lần trình phát báo vị trí.
      select: () => p.embed && p.current != null ? p.openSerial : -1,
      builder: (context, _) {
        final t = p.current;
        if (t == null || !p.embed) return const SizedBox.shrink();
        return SizedBox(
          height: embedHeight(t.source),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: _EmbedView(
              key: ValueKey('embed-${p.openSerial}'),
              track: t,
              serial: p.openSerial,
              canPlay: () => t.source != 'ytmusic' || (_visible && _front),
            ),
          ),
        );
      },
    );
  }
}

class _EmbedView extends StatefulWidget {
  const _EmbedView({super.key, required this.track, required this.serial, required this.canPlay});
  final Track track;
  final int serial;
  final bool Function() canPlay;

  @override
  State<_EmbedView> createState() => _EmbedViewState();
}

class _EmbedViewState extends State<_EmbedView> implements EmbedBridge {
  InAppWebViewController? _web;
  Timer? _slow;

  MusicPlayer get p => MusicPlayer.instance;

  @override
  void initState() {
    super.initState();
    p.bridge = this;
    _slow = Timer(const Duration(seconds: 30), () {
      p.embedError(widget.serial, 'Trình phát chưa phản hồi. Kiểm tra mạng rồi bấm lại bài.');
    });
  }

  @override
  void dispose() {
    _slow?.cancel();
    if (p.bridge == this) p.bridge = null;
    super.dispose();
  }

  Future<void> _js(String s) async {
    try {
      await _web?.evaluateJavascript(source: 'window.ctl && window.ctl.$s');
    } catch (_) {}
  }

  @override
  Future<void> play() => _js('play()');
  @override
  Future<void> pause() => _js('pause()');
  @override
  Future<void> seek(Duration d) => _js('seek(${d.inMilliseconds})');
  @override
  Future<void> skip(int i) => _js('skip($i)');

  void _event(Map m) {
    if (!mounted) return;
    _slow?.cancel();
    switch (m['t']) {
      case 'ready':
        p.embedState(widget.serial);
      case 'st':
        final playing = m['playing'] == true;
        if (playing && !widget.canPlay()) unawaited(pause());
        p.embedState(
          widget.serial,
          playing: playing,
          posMs: (m['pos'] as num?)?.toInt(),
          durMs: (m['dur'] as num?)?.toInt(),
          title: m['title'] as String?,
          artist: m['artist'] as String?,
          index: (m['idx'] as num?)?.toInt(),
        );
      case 'list':
        p.embedList(widget.serial, [
          for (final e in (m['items'] as List? ?? const []))
            if (e is Map) ('${e['title'] ?? ''}', '${e['artist'] ?? ''}')
        ]);
      case 'end':
        p.embedEnded(widget.serial);
      case 'err':
        p.embedError(widget.serial, '${m['msg']}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return InAppWebView(
      initialData: InAppWebViewInitialData(data: _html(widget.track), baseUrl: WebUri('$_origin/')),
      // Chỉ bài YouTube Music dùng kho đăng nhập của YouTube.
      initialSettings: _jar(
          InAppWebViewSettings(
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        transparentBackground: true,
        useShouldOverrideUrlLoading: true,
        disableVerticalScroll: true,
        disableHorizontalScroll: true,
        allowFileAccess: false,
        allowContentAccess: false,
        safeBrowsingEnabled: true,
      )),
      onWebViewCreated: (c) {
        _web = c;
        c.addJavaScriptHandler(
            handlerName: 'e',
            callback: (args) {
              if (args.isNotEmpty && args.first is Map) _event(args.first as Map);
            });
      },
      // Chỉ cho quyền phát nội dung có bản quyền (Widevine) mà trình phát chính thức cần.
      onPermissionRequest: (c, r) async {
        final ok = r.resources.every((x) => x == PermissionResourceType.PROTECTED_MEDIA_ID);
        return PermissionResponse(
            resources: r.resources,
            action: ok ? PermissionResponseAction.GRANT : PermissionResponseAction.DENY);
      },
      // Bấm vào logo / tên bài trong trình phát: mở bằng app hoặc trình duyệt ngoài.
      shouldOverrideUrlLoading: (c, a) async {
        final u = a.request.url;
        if (!a.isForMainFrame || u == null || u.host == 'com.cubix.cubix' || u.scheme == 'about') {
          return NavigationActionPolicy.ALLOW;
        }
        if (u.scheme == 'https') {
          unawaited(launchUrl(u, mode: LaunchMode.externalApplication));
        }
        return NavigationActionPolicy.CANCEL;
      },
    );
  }

  InAppWebViewSettings _jar(InAppWebViewSettings s) => widget.track.source == 'ytmusic' ? YtJar.mark(s) : s;

  String _html(Track t) {
    const head = '<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<meta name="referrer" content="strict-origin-when-cross-origin">'
        '<style>html,body{margin:0;height:100%;overflow:hidden;background:#000}iframe{border:0;width:100%;height:100%}</style>'
        '</head><body>';
    const send = 'function send(o){try{window.flutter_inappwebview.callHandler("e",o)}catch(e){}}';
    final body = switch (t.source) {
      'ytmusic' => _youtube(t),
      'soundcloud' => _soundcloud(t),
      _ => _spotify(t),
    };
    return '$head<script>$send</script>$body</body></html>';
  }

  String _youtube(Track t) {
    final isList = t.sourceId.startsWith('list:');
    final id = jsonEncode(isList ? t.sourceId.substring(5) : t.ytId);
    final load = isList ? 'playerVars:{listType:"playlist",list:$id,' : 'videoId:$id,playerVars:{';
    return '''
<div id="p"></div>
<script>
var pl, done=false;
function onYouTubeIframeAPIReady(){
  pl=new YT.Player("p",{width:"100%",height:"100%",
    ${load}autoplay:1,playsinline:1,rel:0,origin:"$_origin"},
    events:{
      onReady:function(e){send({t:"ready"});e.target.playVideo();setInterval(tick,500)},
      onStateChange:function(e){
        if(e.data===0){
          var l=pl.getPlaylist();
          if((!l||pl.getPlaylistIndex()>=l.length-1)&&!done){done=true;send({t:"end"})}
        } else done=false;
      },
      onError:function(e){send({t:"err",msg:(e.data===101||e.data===150)?"Chủ video không cho phát ngoài YouTube.":"YouTube báo lỗi "+e.data})}
    }});
}
function tick(){
  var s=pl.getPlayerState(), d=pl.getVideoData()||{}, o={t:"st",playing:s===1||s===3,
    pos:Math.round((pl.getCurrentTime()||0)*1000),dur:Math.round((pl.getDuration()||0)*1000)};
  if(${isList ? 'true' : 'false'}){o.title=d.title;o.artist=d.author;o.idx=pl.getPlaylistIndex()}
  send(o);
}
window.ctl={play:function(){pl&&pl.playVideo()},pause:function(){pl&&pl.pauseVideo()},
  seek:function(ms){pl&&pl.seekTo(ms/1000,true)},skip:function(i){pl&&pl.playVideoAt(i)}};
</script>
<script src="https://www.youtube.com/iframe_api"></script>''';
  }

  String _soundcloud(Track t) {
    final raw = t.sourceId.startsWith('http') ? t.sourceId : 'https://api.soundcloud.com/tracks/${t.sourceId}';
    final src = 'https://w.soundcloud.com/player/?url=${Uri.encodeComponent(raw)}'
        '&auto_play=true&visual=false&show_teaser=false&hide_related=true&show_comments=false';
    return '''
<iframe id="w" allow="autoplay; encrypted-media" src="$src"></iframe>
<script src="https://w.soundcloud.com/player/api.js"></script>
<script>
var w=SC.Widget("w"), playing=false, pos=0, dur=0, title="", artist="", idx=0, count=1;
function st(){send({t:"st",playing:playing,pos:Math.round(pos),dur:Math.round(dur),
  title:count>1?title:null,artist:count>1?artist:null,idx:idx})}
function info(){
  w.getDuration(function(d){dur=d;st()});
  w.getCurrentSound(function(s){if(s){title=s.title||"";artist=(s.user&&s.user.username)||"";st()}});
  w.getCurrentSoundIndex(function(i){idx=i});
}
function list(){w.getSounds(function(a){count=a.length;if(count>1)send({t:"list",items:a.map(function(s){
  return {title:s.title||"",artist:(s.user&&s.user.username)||""}})})})}
w.bind(SC.Widget.Events.READY,function(){
  send({t:"ready"});list();info();setTimeout(list,4000);w.play();
  w.bind(SC.Widget.Events.PLAY,function(){playing=true;info();st()});
  w.bind(SC.Widget.Events.PAUSE,function(){playing=false;st()});
  w.bind(SC.Widget.Events.PLAY_PROGRESS,function(e){pos=e.currentPosition;playing=true;st()});
  w.bind(SC.Widget.Events.FINISH,function(){playing=false;w.getCurrentSoundIndex(function(i){
    if(i>=count-1)send({t:"end"})})});
  w.bind(SC.Widget.Events.ERROR,function(){send({t:"err",msg:"SoundCloud không phát được link này."})});
});
window.ctl={play:function(){w.play()},pause:function(){w.pause()},
  seek:function(ms){w.seekTo(ms)},skip:function(i){w.skip(i)}};
</script>''';
  }

  String _spotify(Track t) {
    final part = t.sourceId.contains('/') ? t.sourceId.replaceFirst('/', ':') : 'track:${t.sourceId}';
    final uri = jsonEncode('spotify:$part');
    final single = part.startsWith('track:') ? 'true' : 'false';
    return '''
<div id="s"></div>
<script>
var c=null, max=0, done=false;
window.onSpotifyIframeApiReady=function(api){
  api.createController(document.getElementById("s"),{uri:$uri,width:"100%",height:152},function(x){
    c=x;
    c.addListener("ready",function(){send({t:"ready"});c.play()});
    c.addListener("playback_update",function(e){
      var d=e.data;
      if(!d.isPaused){max=Math.max(max,d.position);done=false}
      send({t:"st",playing:!d.isPaused,pos:Math.round(d.position),dur:Math.round(d.duration)});
      if($single&&!done&&d.isPaused&&d.duration>0&&max>=d.duration-1500){done=true;max=0;send({t:"end"})}
    });
  });
};
window.ctl={play:function(){c&&c.resume()},pause:function(){c&&c.pause()},
  seek:function(ms){c&&c.seek(Math.round(ms/1000))},skip:function(i){}};
</script>
<script src="https://open.spotify.com/embed/iframe-api/v1" async></script>''';
  }
}
