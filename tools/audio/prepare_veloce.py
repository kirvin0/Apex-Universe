"""Rebuild the Veloce bank from the original GT-R valve recording."""
import argparse
import json
from pathlib import Path

from prepare_engine_banks import OUTPUT, prepare


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("recording", type=Path)
    args = parser.parse_args()
    path = OUTPUT / "bank.json"
    manifest = json.loads(path.read_text(encoding="utf-8"))
    prepare("veloce", args.recording, OUTPUT, manifest)
    path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
