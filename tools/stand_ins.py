"""Readies a download that hasn't got all its big files for building the server, which needs none of the pictures. Every picture
that's still only a Git LFS pointer becomes a tiny grey one, and anything else that is gets deleted.

  python tools/stand_ins.py --really

This writes over the project's files, so it's only for a throwaway copy, such as GitHub's (.github/workflows/server.yml).
"""
import struct, subprocess, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def picture(size: int) -> bytes:
    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = (b"\0" + b"\x80\x80\x80\xff" * size) * size
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")

if sys.argv[1:] != ["--really"]:
    sys.exit(__doc__)
made = gone = 0
for name in subprocess.run(["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True).stdout.decode().split("\0"):
    file = ROOT / name
    if not name or not file.is_file() or file.stat().st_size > 1024 or not file.read_bytes().startswith(b"version https://git-lfs"):
        continue
    if file.suffix == ".png":
        file.write_bytes(picture(16))
        made += 1
    else:
        file.unlink()
        gone += 1
print(f"{made} stand-ins made, {gone} other files left out")
