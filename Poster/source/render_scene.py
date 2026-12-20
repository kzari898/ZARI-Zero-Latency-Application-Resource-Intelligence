"""Renders scene.html to hero.jpg with Chrome. Run: python render_scene.py [width] [samples]"""
import http.server, pathlib, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
w, n = int(sys.argv[1]) if len(sys.argv) > 1 else 3600, sys.argv[2] if len(sys.argv) > 2 else 64
got = []

class Save(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        got.append(self.rfile.read(int(self.headers['Content-Length'])))
        self.send_response(204); self.end_headers()
    def log_message(self, *a): pass

srv = http.server.HTTPServer(('127.0.0.1', 8123), Save)
srv.timeout = 500
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as prof:
    p = subprocess.Popen([r'C:\Program Files\Google\Chrome\Application\chrome.exe', '--headless=new', f'--user-data-dir={prof}', '--remote-debugging-port=0',
                          f'{(HERE / "scene.html").as_uri()}?w={w}&h={round(w * .42)}&n={n}'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        srv.handle_request()
    finally:
        p.terminate(); p.wait()
assert got and got[0][:2] == b'\xff\xd8', got[0][:300] if got else 'timed out'
(HERE / 'hero.jpg').write_bytes(got[0])
print('hero.jpg', w, 'px,', len(got[0]) // 1024, 'KB')
