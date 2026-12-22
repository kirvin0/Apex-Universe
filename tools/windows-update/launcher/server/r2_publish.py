"""Publish verified, content-addressed Windows assets. Never store signing keys here."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import time
import tempfile

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

BUCKET = "moterrain-releases"
PUBLIC = Ed25519PublicKey.from_public_bytes(base64.b64decode("LY6VkppHelaSWZb8T3zFemXq7U9tN82AEM5zQal6Vak="))
HEX = re.compile("[0-9a-f]{64}")
TTL = 6 * 3600


def verified(path):
    wrapper = json.loads(path.read_bytes())
    raw = base64.b64decode(wrapper["payload"], validate=True)
    PUBLIC.verify(base64.b64decode(wrapper["signature"], validate=True), raw)
    return json.loads(raw)


def artifacts(root):
    game = verified(root / "windows/channel.json")
    setup = verified(root / "launcher.json")
    if not HEX.fullmatch(game["sha"]):
        raise ValueError("invalid version directory")
    prefix = "/windows/" + game["sha"] + "/APEXGrandPrix."
    items = [(prefix+"exe", game["sha"], game["size"]),
             ("/APEX-Launcher.exe", setup["sha"], setup["size"])]
    if game.get("patchSize", 0):
        items.append((prefix+"delta", game["patch"], game["patchSize"]))
    for path, digest, size in items:
        if not HEX.fullmatch(digest) or not 0 < size <= 2 << 30:
            raise ValueError("invalid file")
        filename = root / path[1:]
        if filename.is_symlink() or filename.stat().st_size != size:
            raise ValueError("incomplete release")
    return items


def ensure(s3, src, digest, size):
    key = f"windows/{digest}/{src.name}"
    args = dict(Bucket=BUCKET, Key=key)
    def correct():
        try:
            head = s3.head_object(**args)
        except s3.exceptions.ClientError as error:
            if error.response["ResponseMetadata"]["HTTPStatusCode"] == 404:
                return False
            raise
        return head["ContentLength"] == size and head["Metadata"].get("sha256") == digest
    if not correct():
        # Stay below the intended storage budget even with future releases.
        # No lifecycle rule or deletion of unrelated files is assumed.
        used = sum(item["Size"] for page in s3.get_paginator("list_objects_v2").paginate(Bucket=BUCKET)
                   for item in page.get("Contents", []))
        if used+size > 8_000_000_000:
            raise ValueError("storage budget exhausted")
        with src.open("rb") as f:
            if hashlib.file_digest(f, "sha256").hexdigest() != digest:
                raise ValueError("unverified local asset")
            f.seek(0)
            # A single transaction with an end-to-end content checksum.
            md5 = base64.b64encode(hashlib.file_digest(f, "md5").digest()).decode()
            f.seek(0)
            s3.put_object(**args, Body=f, ContentLength=size, ContentMD5=md5,
                          ContentType="application/octet-stream", Metadata={"sha256":digest})
        if not correct():
            raise ValueError("upload verification failed")
    # Verify both the HTTP byte range and its contents, including nonzero offsets.
    start = max(0, size-128)
    probe = s3.get_object(**args, Range=f"bytes={start}-{size-1}")
    try:
        with src.open("rb") as f:
            f.seek(start)
            if (probe.get("ContentRange") != f"bytes {start}-{size-1}/{size}" or
                    probe["Body"].read(129) != f.read(129)):
                raise ValueError("invalid range response")
    finally:
        probe["Body"].close()
    return args


def publish(root, out, s3):
    items = artifacts(root)
    if out.exists():
        old = json.loads(out.read_bytes())
        if old.get("expires", 0) > time.time()+TTL//2 and all(
                old.get("files", {}).get(p, {}).get("sha") == sha for p, sha, _ in items):
            return
    keys = [ensure(s3, root / p[1:], sha, size) for p, sha, size in items]
    expires = int(time.time())+TTL
    files = {path: dict(sha=digest, size=size, url=s3.generate_presigned_url(
        "get_object", Params=args, ExpiresIn=TTL)) for (path,digest,size),args in zip(items,keys)}
    if artifacts(root) != items:
        raise ValueError("channel changed during upload")
    with tempfile.NamedTemporaryFile(dir=out.parent, delete=False) as tmp:
        tmp.write(json.dumps(dict(files=files, expires=expires)).encode())
    os.chmod(tmp.name, 0o644)
    os.replace(tmp.name, out)
    print("R2 ready:", len(files), "objects", sum(row[2] for row in items), "bytes")


def main():
    import boto3
    from botocore.config import Config
    account = os.environ["R2_ACCOUNT"]
    if not re.fullmatch("[0-9a-f]{32}", account):
        raise ValueError("invalid account")
    s3 = boto3.client("s3", region_name="auto",
        endpoint_url=f"https://{account}.r2.cloudflarestorage.com",
        aws_access_key_id=os.environ["R2_ACCESS_KEY_ID"],
        aws_secret_access_key=os.environ["R2_SECRET_ACCESS_KEY"],
        config=Config(signature_version="s3v4", s3={"addressing_style":"path"},
                      connect_timeout=6, read_timeout=300, retries={"max_attempts":2}))
    publish(Path("/run/moterrain-releases"), Path("/run/moterrain-links/r2.json"), s3)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        # SDK errors can include credentials or signed URLs.
        raise SystemExit("R2 publication deferred: "+type(error).__name__) from None
