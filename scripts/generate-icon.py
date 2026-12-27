#!/usr/bin/env python3
"""Generate the 1024x1024 AppIcon PNG with only the Python standard library.

The repository snapshot is text-only, so the binary icon is generated in CI
(and can be generated locally the same way) instead of being committed.
Design: warm paper background, terracotta sun disc, deep-ink horizon line.
"""
import struct
import zlib
from pathlib import Path

SIZE = 1024
OUT = Path(__file__).resolve().parent.parent / "LiveALife/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

PAPER = (247, 240, 228)
TERRACOTTA = (196, 90, 60)
INK = (38, 34, 30)


def pixel(x: int, y: int):
    cx, cy, r = SIZE // 2, 430, 230
    if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
        return TERRACOTTA
    if 700 <= y <= 716 and 180 <= x <= SIZE - 180:
        return INK
    if 760 <= y <= 770 and 300 <= x <= SIZE - 300:
        return INK
    return PAPER


def chunk(tag: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def main() -> None:
    raw = bytearray()
    for y in range(SIZE):
        raw.append(0)  # filter: none
        for x in range(SIZE):
            raw.extend(pixel(x, y))
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(png)
    print(f"Wrote {OUT} ({len(png)} bytes)")


if __name__ == "__main__":
    main()
