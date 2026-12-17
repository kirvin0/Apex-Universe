"""Fetch only the locked CC0 source maps for the offline Godot material packer."""
import argparse
import hashlib
import json
from pathlib import Path
from urllib.request import Request, urlopen


def download(cache:Path):
    cache.mkdir(exist_ok=True,parents=True)
    records=json.loads(Path(__file__).with_name("sources.json").read_text(encoding="utf-8"))
    for entry in records:
        for slot,resource in entry.get("assets",entry.get("files",{})).items():
            part="sky.hdr" if slot=="hdri" else slot+".jpg"
            name=cache/slot if "files" in entry else cache/(entry["id"]+"-"+part)
            if cache.resolve() not in name.resolve().parents:
                raise ValueError(f"{slot} escapes the asset cache")
            name.parent.mkdir(parents=True,exist_ok=True)
            if name.exists() and hashlib.sha256(name.read_bytes()).hexdigest()==resource["sha256"]:continue
            print(name.name,flush=True)
            req=Request(resource["url"],headers={"User-Agent":"Apex-Grand-Prix-Asset-Build/1.6"})
            with urlopen(req,timeout=80) as f:raw=f.read()
            if hashlib.sha256(raw).hexdigest()!=resource["sha256"]:
                raise ValueError(f"{name.name} checksum mismatch")
            name.write_bytes(raw)


if __name__=="__main__":
    cli=argparse.ArgumentParser()
    cli.add_argument("cache",type=Path)
    download(cli.parse_args().cache)
