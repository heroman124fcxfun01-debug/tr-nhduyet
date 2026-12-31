# Máy chủ thử có hỗ trợ Range để video tua được.
import http.server, os, re, sys

class H(http.server.SimpleHTTPRequestHandler):
    left = None
    def send_head(self):
        path = self.translate_path(self.path)
        rng = re.match(r'bytes=(\d*)-(\d*)', self.headers.get('Range') or '')
        if not rng or not os.path.isfile(path):
            return super().send_head()
        size = os.path.getsize(path)
        a = int(rng.group(1) or 0)
        b = min(int(rng.group(2) or size - 1), size - 1)
        f = open(path, 'rb'); f.seek(a)
        self.send_response(206)
        self.send_header('Content-Type', self.guess_type(path))
        self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Content-Range', 'bytes %d-%d/%d' % (a, b, size))
        self.send_header('Content-Length', str(b - a + 1))
        self.end_headers()
        self.left = b - a + 1
        return f
    def copyfile(self, src, out):
        if self.left is None:
            return super().copyfile(src, out)
        left, self.left = self.left, None
        while left > 0:
            d = src.read(min(65536, left))
            if not d: break
            out.write(d); left -= len(d)

http.server.ThreadingHTTPServer(('', 8002), H).serve_forever()
