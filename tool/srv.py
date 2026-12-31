# Máy chủ thử: ghi lại mọi yêu cầu; HEAD tới /slow.html bị treo 40 giây.
import http.server, socketserver, sys, time
PAGE = '''<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<style>body{margin:0;font:20px sans-serif}a,div.b{display:block;height:100px;box-sizing:border-box;padding:30px 16px;border-bottom:2px solid #888;color:#114}</style>
<a href="/slow.html">1. Link cham HEAD</a>
<a href="https://example.com/" target="_blank">2. Link that mo tab moi</a>
<a href="https://doubleclick.net/">3. Link nam trong danh sach chan</a>
<a href="/ok.html">4. Link thuong</a>
<div class=b onclick="setTimeout(function(){location.href='https://example.org/'},600)">5. Nut chuyen trang bang ma</div>
<a href="intent://x#Intent;scheme=zzz;S.browser_fallback_url=http%3A%2F%2F10.0.2.2%3A8001%2Fok.html;end">6. Link intent</a>
<div class=b onclick="location.href='https://ad.doubleclick.net/x'">7. Nut toi trang quang cao</div>
''' + ''.join('<img src="/i%d.gif" width=20 height=20>' % i for i in range(30))
GIF = b'GIF89a\x01\x00\x01\x00\x80\x00\x00\x00\x00\x00\xff\xff\xff!\xf9\x04\x00\x00\x00\x00\x00,\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02D\x01\x00;'
class H(http.server.BaseHTTPRequestHandler):
    def send(self, head=False):
        ck = ' cookie=[%s]' % self.headers.get('Cookie', '') if self.path.startswith('/echo') else ''
        print('%s %s %s%s' % (time.strftime('%T'), self.command, self.path, ck), flush=True)
        if head and self.path == '/slow.html':
            time.sleep(40)
        body, t = (GIF, 'image/gif') if self.path.endswith('.gif') else (
            (PAGE if self.path == '/index.html' else '<meta name=viewport content="width=device-width"><h1>DA VAO %s</h1>' % self.path).encode(), 'text/html; charset=utf-8')
        self.send_response(200); self.send_header('Content-Type', t); self.send_header('Content-Length', str(len(body)))
        if self.path.startswith('/setck'):
            self.send_header('Set-Cookie', self.path.split('=')[-1] + '=1; Max-Age=3600; Path=/')
        self.send_header('Cache-Control', 'no-store'); self.end_headers()
        if not head: self.wfile.write(body)
    def do_GET(self): self.send()
    def do_HEAD(self): self.send(True)
    def log_message(self, *a): pass
class S(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True
S(('', 8001), H).serve_forever()
