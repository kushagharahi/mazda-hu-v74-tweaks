#!/usr/bin/env python3
"""Build and validate the self-contained instant_ui patch for Mazda Connect v74.

Eliminates the hardcoded 200ms-600ms menu transition delays in TransitionsGen.js
(routing them to Mazda's built-in 0ms _ApplyTransition_Snap while preserving CarPlay
surface transitions) and trims List2Ctrl.js toggle/swipe delays.

Usage:
  python3 patches/instant_ui/build.py --tar <path/to/rootfs.tar.gz>
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "out")


def check_es5_and_syntax(path: str) -> None:
    with open(path, "r", encoding="utf-8") as f:
        code = f.read()
    stripped = re.sub(r"/\*[\s\S]*?\*/", "", code)
    stripped = re.sub(r"//[^\n]*", "", stripped)
    stripped = re.sub(r"'(?:\\.|[^'\\])*'", "''", stripped)
    stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', stripped)
    for pat, msg in [
        (r"\b(const|let)\s+[A-Za-z_$]", "const/let"),
        (r"=>", "arrow function"),
        (r"`", "template literal"),
    ]:
        if re.search(pat, stripped):
            raise RuntimeError(f"ES6 syntax ({msg}) detected in {path} — crashes Opera on CMU!")
    if shutil.which("node"):
        r = subprocess.run(["node", "--check", path])
        if r.returncode != 0:
            raise RuntimeError(f"node --check failed on {path}")


def patch_transitions_gen(raw_js: str) -> str:
    # Replace every non-Carplay transition entry in _TRANSITION_FUNCTIONS with _ApplyTransition_Snap (0ms)
    count = 0

    def repl(m):
        nonlocal count
        key = m.group(1)
        if "Carplay" in key or "CarPlay" in key:
            return m.group(0)
        count += 1
        return f'"{key}" : {{ "functionName" : "_ApplyTransition_Snap", "duration_ms" : 0 }}'

    pattern = r'"([^"]+)"\s*:\s*\{\s*"functionName"\s*:\s*"(_ApplyTransition_[^"]+)"\s*,\s*"duration_ms"\s*:\s*\d+\s*\}'
    out = re.sub(pattern, repl, raw_js)
    if count < 20:
        raise RuntimeError(f"Expected >=20 transitions patched in TransitionsGen.js, got {count}")
    return out


def patch_list2_ctrl(raw_js: str) -> str:
    replacements = [
        (r"(toggleMinChangeInterval\s*:\s*)250", r"\g<1>50"),
        (r"(checkMinChangeInterval\s*:\s*)250", r"\g<1>50"),
        (r"(swipeAnimationDuration\s*:\s*)300", r"\g<1>0"),
    ]
    out = raw_js
    for pat, rep in replacements:
        out, n = re.subn(pat, rep, out, count=1)
        if n != 1:
            raise RuntimeError(f"Expected 1 replacement for {pat} in List2Ctrl.js, got {n}")
    return out


def validate_transitions_runtime(path: str) -> None:
    if not shutil.which("node"):
        return
    test_js = f"""
    const fs = require('fs');
    const vm = require('vm');
    const code = fs.readFileSync({path!r}, 'utf8');
    const ctx = {{
      log: {{ addSrcFile: () => {{}}, debug: () => {{}}, info: () => {{}}, warn: () => {{}}, error: () => {{}} }},
      utility: {{ toType: (x) => typeof x }}
    }};
    vm.createContext(ctx);
    vm.runInContext(code, ctx);
    const tg = new ctx.TransitionsGen({{}});
    const tbl = tg._TRANSITION_FUNCTIONS;
    let snap = 0, cp = 0;
    for (const k of Object.keys(tbl)) {{
      if (k.includes('Carplay')) {{ cp++; continue; }}
      if (tbl[k].functionName !== '_ApplyTransition_Snap' || tbl[k].duration_ms !== 0) {{
        throw new Error('Not snapped: ' + k);
      }}
      snap++;
    }}
    console.log('TransitionsGen runtime OK: ' + snap + ' transitions snapped to 0ms, ' + cp + ' CarPlay transitions preserved.');
    """
    r = subprocess.run(["node", "-e", test_js])
    if r.returncode != 0:
        raise RuntimeError("Runtime validation of TransitionsGen.js failed")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tar", required=True, help="Path to HU rootfs.tar.gz backup")
    args = ap.parse_args()

    os.makedirs(OUT_DIR, exist_ok=True)
    with tarfile.open(args.tar, "r:gz") as tf:
        tg_raw = tf.extractfile("./jci/gui/common/transitions/js/TransitionsGen.js").read().decode("utf-8")
        l2_raw = tf.extractfile("./jci/gui/common/controls/List2/js/List2Ctrl.js").read().decode("utf-8")

    tg_out = os.path.join(OUT_DIR, "TransitionsGen.js")
    l2_out = os.path.join(OUT_DIR, "List2Ctrl.js")

    with open(tg_out, "w", encoding="utf-8") as f:
        f.write(patch_transitions_gen(tg_raw))
    with open(l2_out, "w", encoding="utf-8") as f:
        f.write(patch_list2_ctrl(l2_raw))

    check_es5_and_syntax(tg_out)
    check_es5_and_syntax(l2_out)
    validate_transitions_runtime(tg_out)
    print(f"PASS: instant_ui output ready in {OUT_DIR}/")
    return 0


if __name__ == "__main__":
    sys.exit(main())
