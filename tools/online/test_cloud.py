import concurrent.futures
import gzip
import json
import os
import secrets
import sqlite3
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from contextlib import closing
from pathlib import Path
from unittest import mock
import cloud


def save(xp):
    return json.dumps(dict(format="apex-save", version=1, career=dict(version=10, credits=90, xp=xp,
                      races=2, wins=1, podiums=1, distanceKm=300, upgrades={}, ownedCars=["aurora"]),
                      practice=dict(version=1, records=[]))).encode()


class CloudTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name)/"db"
        self.key = secrets.token_hex(32)
        self.server = cloud.Server(self.path)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()
        self.tmp.cleanup()

    def query(self, revision=0, body=None, key=None, encoding=None):
        headers = {"Authorization": "Bearer "+(key or self.key), "Content-Type": "application/json",
                   "X-Save-Revision": str(revision)}
        if encoding: headers["Content-Encoding"] = encoding
        url = "http://127.0.0.1:%s%s" % (self.server.server_port, cloud.PATH)
        try:
            r = urllib.request.urlopen(urllib.request.Request(url, body, headers, method="PUT" if body else "GET"), timeout=4)
        except urllib.error.HTTPError as ex:
            r = ex
        with r:
            return r.status, int(r.headers["X-Save-Revision"]), r.read()

    def test_traccia_is_tied_to_cloud_identity(self):
        keys = [secrets.token_hex(32) for i in range(3)]
        nonce = secrets.token_hex(24)
        def lookup(key):
            headers = {"Authorization": "Bearer "+key, "Content-Type": "application/json"}
            data = json.dumps(dict(action="traccia", seat=1, nickname="same", nonce=nonce)).encode()
            url = "http://127.0.0.1:%s%s" % (self.server.server_port, cloud.ACCOUNT)
            try:
                with urllib.request.urlopen(urllib.request.Request(url, data, headers), timeout=3) as r:
                    return r.status, json.load(r)
            except urllib.error.HTTPError as ex:
                return ex.code, {}
        for key in keys:
            self.assertEqual(self.query(body=save(0), key=key)[0], 200)
        with closing(sqlite3.connect(self.path)) as db, mock.patch.dict(os.environ, {"CREDENTIALS_DIRECTORY": self.tmp.name}):
            for seat, key in enumerate(keys[:2], 1):
                db.execute("INSERT INTO traccia_owners VALUES(?,?)", (cloud.credential_id(key), seat))
            dev = cloud.DEVICE_PREFIX+secrets.token_hex(24)
            db.execute("INSERT INTO pilot_devices VALUES(?,?,?)",
                       (cloud.credential_id(dev), cloud.credential_id(keys[1]), 42))
            db.commit()
            self.assertEqual(lookup(keys[0])[1]["pass"], "")
            (Path(self.tmp.name)/"traccia.key").write_bytes(secrets.token_bytes(32))
            for key, seat in [(keys[0],1), (keys[1],2), (dev,2)]:
                status, result = lookup(key)
                self.assertEqual((status, result["test_seat"]), (200, seat))
                self.assertEqual(len(result["pass"]), 77)
            self.assertEqual(lookup(keys[2]), (200, {"vehicle":"traccia", "test_seat":0}))
            self.assertEqual(lookup("invalid")[0], 401)
            db.execute("DELETE FROM pilot_devices")
            db.execute("DELETE FROM traccia_owners WHERE seat=1")
            db.commit()
            self.assertEqual(lookup(dev)[0], 401)
            self.assertNotIn("pass", lookup(keys[0])[1])

    def test_roundtrip(self):
        self.assertEqual(self.query(key="broken")[0], 401)
        self.assertEqual(self.query()[0], 404)
        self.assertEqual(self.query(body=b"{}")[0], 422)
        self.assertEqual(self.query(body=save(5))[:2], (200, 1))
        self.assertEqual(self.query(body=save(5))[:2], (200, 1))
        self.assertEqual(self.query(), (200, 1, save(5)))
        self.assertEqual(self.query(1)[0], 304)
        self.assertEqual(self.query(key=secrets.token_hex(32))[0], 404)
        self.assertEqual(self.query(body=save(12))[0], 409)
        self.assertEqual(self.query(1, save(15))[:2], (200, 2))
        self.assertEqual(self.query(), (200, 2, save(15)))
        self.assertNotIn(self.key.encode(), self.path.read_bytes())

    def test_drive_checkpoint(self):
        raw = save(123)
        body = gzip.compress(raw)
        self.assertEqual(self.query(body=body,encoding="br")[0],415)
        for bad in (b"bad",body[:-1],body+body,gzip.compress(raw+b" "*cloud.MAX)):
            self.assertEqual(self.query(body=bad,encoding="gzip")[0],422)
        self.assertEqual(self.query(body=body,encoding="gzip")[:2],(200,1))
        self.assertEqual(self.query(),(200,1,raw))
        self.assertEqual(self.query(body=raw)[:2],(200,1))
        self.assertEqual(self.query(body=gzip.compress(save(455)),encoding="gzip")[0],409)
        self.assertEqual(self.query(),(200,1,raw))

    def test_concurrent(self):
        self.query(body=save(1))
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            result = list(pool.map(lambda score:self.query(1,save(score))[0], (2,3)))
        self.assertEqual(sorted(result),[200,409])
        for i in range(2,7):
            self.assertEqual(self.query(i,save(i+10))[0],200)
        with closing(sqlite3.connect(self.path)) as db:
            self.assertEqual(db.execute("SELECT COUNT(*) FROM saves").fetchone()[0],3)

if __name__ == "__main__":
    unittest.main()
