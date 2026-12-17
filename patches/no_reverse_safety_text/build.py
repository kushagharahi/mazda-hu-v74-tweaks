#!/usr/bin/env python3
"""Generate and validate a fully transparent 800x50 8-bit RGBA PNG for Mazda Connect v74
to replace /jci/nativegui/images/SafetyText_*.png on the reverse camera screen.

Produces:
  patches/no_reverse_safety_text/out/SafetyText_transparent.png
"""
import os
import struct
import sys
import zlib

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
WIDTH = 800
HEIGHT = 50
BIT_DEPTH = 8
COLOR_TYPE = 6  # RGBA


def png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    chunk = chunk_type + data
    return struct.pack(">I", len(data)) + chunk + struct.pack(">I", zlib.crc32(chunk) & 0xFFFFFFFF)


def make_transparent_png(width: int, height: int) -> bytes:
    sig = b"\x89PNG\r\n\x1a\n"
    ihdr = png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, BIT_DEPTH, COLOR_TYPE, 0, 0, 0))
    # Each scanline: 1 filter byte (0) + width * 4 zeroed RGBA bytes
    raw = (b"\x00" + (b"\x00" * (width * 4))) * height
    idat = png_chunk(b"IDAT", zlib.compress(raw, level=9))
    iend = png_chunk(b"IEND", b"")
    return sig + ihdr + idat + iend


def validate_png(data: bytes, path: str) -> int:
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        print(f"FAIL ({path}): Invalid PNG signature")
        return 1
    w, h, bd, ct = struct.unpack(">IIBB", data[16:26])
    if (w, h, bd, ct) != (WIDTH, HEIGHT, BIT_DEPTH, COLOR_TYPE):
        print(f"FAIL ({path}): Expected {WIDTH}x{HEIGHT} 8-bit RGBA, got {w}x{h} bd={bd} ct={ct}")
        return 1
    print(f"PASS ({path}): Valid {w}x{h} 8-bit RGBA transparent PNG ({len(data)} bytes).")
    return 0


def main() -> int:
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "SafetyText_transparent.png")
    png_bytes = make_transparent_png(WIDTH, HEIGHT)
    with open(out_path, "wb") as f:
        f.write(png_bytes)
    if validate_png(png_bytes, out_path) != 0:
        return 1
    print(f"Patched PNG ready at {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
