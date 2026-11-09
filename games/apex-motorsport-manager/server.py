"""Local APEX server with cache-safe development updates (Python standard library)."""
from argparse import ArgumentParser
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

class GameHandler(SimpleHTTPRequestHandler):
    def send_head(self):
        # A running browser must receive changed modules after a Git update.
        if 'If-Modified-Since' in self.headers:
            del self.headers['If-Modified-Since']
        return super().send_head()

    def end_headers(self):
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()

if __name__ == '__main__':
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, default=4174)
    parser.add_argument('--directory', type=Path, default=Path(__file__).resolve().parent)
    arguments = parser.parse_args()
    directory = arguments.directory.resolve(strict=True)
    server = ThreadingHTTPServer(('127.0.0.1', arguments.port), partial(GameHandler, directory=str(directory)))
    print(f'APEX Motorsport Manager: http://127.0.0.1:{arguments.port}/', flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
