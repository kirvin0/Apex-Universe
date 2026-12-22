import base64
import hashlib
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
import r2_publish as job


class FixtureStore:
    class exceptions:
        class ClientError(Exception):
            response = {"ResponseMetadata":{"HTTPStatusCode":404}}

    def __init__(self):
        self.files = {}
        self.used = 0
        self.bad = False

    def get_paginator(self, operation):
        assert operation == "list_objects_v2"
        return self

    def paginate(self, Bucket):
        yield {"Contents":[{"Size":self.used}]}

    def head_object(self, Bucket, Key):
        if Key not in self.files:
            raise self.exceptions.ClientError()
        data, meta = self.files[Key]
        return dict(ContentLength=len(data), Metadata=meta)

    def put_object(self, Key, Body, Metadata, ContentMD5, **kwargs):
        data = Body.read()
        assert base64.b64encode(hashlib.md5(data).digest()).decode() == ContentMD5
        self.files[Key] = (data, Metadata)

    def get_object(self, Bucket, Key, Range):
        data = self.files[Key][0]
        return dict(Body=io.BytesIO(data[-128:]), ContentRange="" if self.bad else
                    "bytes "+Range.split("=")[1]+"/"+str(len(data)))

    def generate_presigned_url(self, action, Params, ExpiresIn):
        assert action == "get_object" and ExpiresIn == 21600
        return "https://example.invalid/"+Params["Key"]


class TestExport(unittest.TestCase):
    def test_signed_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            catalog = base/"r2.json"
            signer = Ed25519PrivateKey.generate()
            def sign(path, obj):
                raw = json.dumps(obj).encode()
                path.write_text(json.dumps({"payload":base64.b64encode(raw).decode(),
                                           "signature":base64.b64encode(signer.sign(raw)).decode()}))
            sha = lambda data: hashlib.sha256(data).hexdigest()
            game, delta, launcher = b"game"*1000, b"diff", b"MZsetup"
            directory = base/"windows"/sha(game)
            directory.mkdir(parents=True)
            (directory/"APEXGrandPrix.exe").write_bytes(game)
            (directory/"APEXGrandPrix.delta").write_bytes(delta)
            (base/"APEX-Launcher.exe").write_bytes(launcher)
            sign(base/"windows/channel.json",dict(sha=sha(game),size=len(game),patch=sha(delta),patchSize=len(delta)))
            sign(base/"launcher.json",dict(sha=sha(launcher),size=len(launcher)))
            store = FixtureStore()
            with patch.object(job,"PUBLIC",signer.public_key()):
                store.used=8_000_000_000
                with self.assertRaises(ValueError):job.publish(base,catalog,store)
                self.assertFalse(store.files)
                store.used=0
                store.bad=True
                with self.assertRaises(ValueError):job.publish(base,catalog,store)
                self.assertFalse(catalog.exists())
                store.bad=False
                job.publish(base,catalog,store)
                before=catalog.read_bytes()
                self.assertEqual(len(json.loads(before)["files"]),3)
                self.assertEqual(len(store.files),3)
                job.publish(base,catalog,store)
                self.assertEqual(before,catalog.read_bytes())
                (base/"launcher.json").write_text("{}")
                with self.assertRaises(KeyError):job.publish(base,catalog,store)
                self.assertEqual(before,catalog.read_bytes())


if __name__ == "__main__":
    unittest.main()
