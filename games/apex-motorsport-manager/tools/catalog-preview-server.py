"""Local-only studio: python tools/catalog-preview-server.py [port].
Open /tools/catalog-preview.html and use its controls to rebuild authentic car photographs.
No game state is read or changed. Only known catalog WebP assets may be replaced.
"""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json, sys
ROOT = Path(__file__).resolve().parents[1]
MODELS = {car['id'] for car in json.loads((ROOT / 'src/universe.json').read_text(encoding='utf-8'))['cars']}
class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)
    def end_headers(self):
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()
    def do_POST(self):
        model = self.path.removeprefix('/__catalog/')
        length = int(self.headers.get('Content-Length', '0'))
        if not self.path.startswith('/__catalog/') or model not in MODELS or not 0 < length <= 5_000_000 or self.headers.get('Content-Type') != 'image/webp':
            self.send_error(400); return
        origin = self.headers.get('Origin')
        if origin != f'http://127.0.0.1:{self.server.server_port}':
            self.send_error(403); return
        data = self.rfile.read(length)
        if data[:4] != b'RIFF' or data[8:12] != b'WEBP':
            self.send_error(415); return
        (ROOT / 'assets/cars' / (model + '.webp')).write_bytes(data)
        self.send_response(200); self.end_headers(); self.wfile.write(b'saved')
if __name__ == '__main__':
    server = ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1]) if len(sys.argv) > 1 else 18826), Handler)
    print(f'Catalog studio: http://127.0.0.1:{server.server_port}/tools/catalog-preview.html', flush=True)
    server.serve_forever()
