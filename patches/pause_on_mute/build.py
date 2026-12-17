#!/usr/bin/env python3
"""Build and validate the pause_on_mute patch (Go ARMv7 binary + Common.js hook).

Usage:
  python3 patches/pause_on_mute/build.py --tar <path/to/rootfs.tar.gz>
"""
import argparse
import os
import re
import shutil
import struct
import subprocess
import sys
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "out")

# 1) Unique 16-byte instruction sequence in CarPlaySMList::PressKey (case 7):
#   148e54: mov r3, #2        (0xe3a03002 -> InputKeys(2) = HID 0xB0 Play ONLY)
#   148e58: str r3, [fp, #-24]
#   148e5c: mov r3, #2        (callFuncType = 2 = InputKeys)
#   148e60: str r3, [fp, #-28]
# Patching #2 -> #4 changes InputKeys(2) to InputKeys(4) = HID 0xCD Play/Pause toggle!
CP_ORIG_SEQ  = struct.pack("<IIII", 0xE3A03002, 0xE50B3018, 0xE3A03002, 0xE50B301C)
CP_PATCH_SEQ = struct.pack("<IIII", 0xE3A03004, 0xE50B3018, 0xE3A03002, 0xE50B301C)

# 2) Unique 16-byte sequence in RaceCarPlay::Create (playKeyInfo bitmask):
#   b08dc: ldr r3, [r3, #116] (0xe5933074)
#   b08e0: mov r2, #0x64      (0xe3a02064 = bits 2,5,6: Play|Next|Prev)
#   b08e4: str r2, [r3, #12]  (0xe583200c)
#   b08e8: ldr r3, [fp, #-184](0xe51b30b8)
# Patching 0x64 -> 0x74 enables bit 4 (HID 0xCD Play/Pause) in carplayd!
MASK_ORIG_SEQ  = struct.pack("<IIII", 0xE5933074, 0xE3A02064, 0xE583200C, 0xE51B30B8)
MASK_PATCH_SEQ = struct.pack("<IIII", 0xE5933074, 0xE3A02074, 0xE583200C, 0xE51B30B8)

COMMON_ANCHOR = """            if (isMuted !== this._isMuted)
            {
                this._isMuted = isMuted;
                this._isMutedChanged();
            }"""

COMMON_REPLACE = """            if (isMuted !== this._isMuted)
            {
                this._isMuted = isMuted;
                this._isMutedChanged();
                try
                {
                    var _pomReq = new XMLHttpRequest();
                    _pomReq.open("GET", "http://127.0.0.1:8089/" + (isMuted ? "mute" : "unmute"), true);
                    _pomReq.send();
                }
                catch (_pomErr) {}
            }"""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tar", required=True, help="Path to HU rootfs.tar.gz backup")
    args = ap.parse_args()

    os.makedirs(OUT_DIR, exist_ok=True)

    # 1. Cross-compile static ARMv7 Go binary
    env = os.environ.copy()
    env.update({"GOOS": "linux", "GOARCH": "arm", "GOARM": "7", "CGO_ENABLED": "0"})
    bin_out = os.path.join(OUT_DIR, "pause_on_mute")
    r = subprocess.run(
        ["go", "build", "-ldflags=-s -w", "-o", bin_out, os.path.join(HERE, "main.go")],
        env=env,
    )
    if r.returncode != 0:
        return r.returncode

    # 2. Patch Common.js cleanly (strictly ES5) + 1-byte Play->Play/Pause patch on blmjcicarplay.so
    with tarfile.open(args.tar, "r:gz") as tf:
        raw_js = tf.extractfile("./jci/gui/common/js/Common.js").read().decode("utf-8")
        raw_cp = tf.extractfile("./jci/carplay/blmjcicarplay.so").read()

    if COMMON_ANCHOR not in raw_js:
        raise RuntimeError("Could not find _HandleStatusUpdateVolume anchor in Common.js")

    patched_js = raw_js.replace(COMMON_ANCHOR, COMMON_REPLACE, 1)
    js_out = os.path.join(OUT_DIR, "Common.js")
    with open(js_out, "w", encoding="utf-8") as f:
        f.write(patched_js)

    if shutil.which("node"):
        r2 = subprocess.run(["node", "--check", js_out])
        if r2.returncode != 0:
            raise RuntimeError("node --check failed on patched Common.js")

    count = raw_cp.count(CP_ORIG_SEQ)
    if count != 1:
        raise RuntimeError(f"Expected 1 match for PressKey(7) sequence in blmjcicarplay.so, found {count}")
    mcount = raw_cp.count(MASK_ORIG_SEQ)
    if mcount != 1:
        raise RuntimeError(f"Expected 1 match for playKeyInfo bitmask in blmjcicarplay.so, found {mcount}")
    patched_cp = raw_cp.replace(CP_ORIG_SEQ, CP_PATCH_SEQ, 1).replace(MASK_ORIG_SEQ, MASK_PATCH_SEQ, 1)
    cp_out = os.path.join(OUT_DIR, "blmjcicarplay.so")
    with open(cp_out, "wb") as f:
        f.write(patched_cp)

    print(f"PASS: Built {bin_out}, validated {js_out}, and patched {cp_out} (2 bytes: enable & map HID Play/Pause)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
