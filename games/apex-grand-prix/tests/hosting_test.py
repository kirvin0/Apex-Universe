"""Hosted origins, public controls and existing local invitations."""
import functools
import http.client
import importlib.util
import os
from pathlib import Path
import sys
import threading
import unittest
from unittest.mock import patch

GAME = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(GAME))
with patch.dict(os.environ, {'PORT': '8123', 'APEX_PUBLIC_TUNNEL': '1', 'RENDER_EXTERNAL_HOSTNAME': 'apex-test.onrender.com'}):
    spec = importlib.util.spec_from_file_location('apex_hosting_server', GAME / 'server.py')
    server = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(server)

class HostingTests(unittest.TestCase):
    def test_configured_host_builds_https_qr_origin(self):
        self.assertTrue(server.is_public_host('apex-test.onrender.com'))
        self.assertEqual(server.room_origin('apex-test.onrender.com'), 'https://apex-test.onrender.com')
        self.assertEqual(server.room_origin('localhost', 'https://apex-test.onrender.com'), 'https://apex-test.onrender.com')

    def test_foreign_and_malformed_origins_are_not_trusted(self):
        for origin in ['https://other.onrender.com', 'https://apex-test.onrender.com.evil.invalid', 'https://u:p@apex-test.onrender.com', 'http://apex-test.onrender.com', 'https://apex-test.onrender.com/path']:
            with self.subTest(origin=origin):
                self.assertEqual(server.room_origin('localhost', origin), 'https://apex-test.onrender.com')

    def test_configured_origin_cannot_be_overridden_by_a_legacy_tunnel_parameter(self):
        self.assertEqual(server.room_origin('apex-test.onrender.com', 'https://other.free.pinggy.net'), 'https://apex-test.onrender.com')

    def test_existing_tunnel_and_local_invites(self):
        with patch.object(server, 'PUBLIC_HOST', ''):
            self.assertEqual(server.room_origin('race.trycloudflare.com'), 'https://race.trycloudflare.com')
            self.assertEqual(server.room_origin('race.free.pinggy.net'), 'https://race.free.pinggy.net')
        with patch.object(server, 'PUBLIC_HOST', ''), patch.object(server, 'PUBLIC_TUNNEL', False), patch.object(server, 'own_addresses', return_value=['192.168.1.40']):
            self.assertEqual(server.room_origin('192.168.1.40:8123'), 'http://192.168.1.40:8123')
            self.assertEqual(server.room_origin('localhost:8123'), 'http://192.168.1.40:8123')

    def test_public_http_serves_game_but_hides_local_controls_and_source(self):
        handler = functools.partial(server.Handler, directory=str(GAME))
        httpd = server.RoomServer(('127.0.0.1', 0), handler)
        httpd.control_port = 43210
        thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        thread.start()
        try:
            def get(path, host='localhost'):
                conn = http.client.HTTPConnection('127.0.0.1', httpd.server_port, timeout=5)
                conn.request('GET', path, headers={'Host': host})
                response = conn.getresponse()
                result = response.status, response.read()
                conn.close()
                return result
            self.assertEqual(get('/healthz')[0], 200)
            self.assertIn(b'<html', get('/')[1].lower())
            self.assertEqual(get('/assets/brand/apex-grand-prix-logo.png')[0], 200)
            self.assertEqual(get('/server.py')[0], 404)
            self.assertEqual(get('/control.json')[0], 403)
            self.assertEqual(get('/network.json')[1], b'{"addresses": []}')
            with patch.object(server, 'PUBLIC_TUNNEL', False):
                self.assertEqual(get('/control.json')[0], 200)
            status, body = get('/qr.json?c=TEST1234', 'apex-test.onrender.com')
            self.assertEqual(status, 200)
            self.assertIn(b'https://apex-test.onrender.com', body)
        finally:
            httpd.shutdown()
            httpd.server_close()
            thread.join(5)

if __name__ == '__main__':
    unittest.main()
