#!/usr/bin/python3
"""Run manually on a reviewed launcher installer, not on application startup."""
import argparse
from pathlib import Path
from mirror import digest, signed, HASH
p=argparse.ArgumentParser()
p.add_argument('installer',type=Path)
p.add_argument('hash')
p.add_argument('build',type=int)
p.add_argument('out',type=Path)
args=p.parse_args()
size=args.installer.stat().st_size
if not (0<size<=32<<20 and HASH.fullmatch(args.hash) and args.hash==digest(args.installer) and args.build>0):
    raise ValueError('bad setup digest or size')
args.out.write_bytes(signed(dict(sha=args.hash,build=args.build,size=size)))
