#!/usr/bin/env python3
"""Generate and validate the fast_startup_disclaimer patch for Mazda Connect v74.

Usage:
  python3 patches/fast_startup_disclaimer/build.py [path/to/stock/systemApp.js]
  python3 patches/fast_startup_disclaimer/build.py --tar <path/to/rootfs.tar.gz>

Defaults to jci/gui/apps/system/js/systemApp.js if no input is provided.
Produces:
  patches/fast_startup_disclaimer/out/systemApp.js
"""
import argparse
import os
import re
import sys
import tarfile

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_INPUT = os.path.join(REPO_ROOT, "jci", "gui", "apps", "system", "js", "systemApp.js")
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")


def patch_system_app(raw_js: str) -> str:
    target = "this._disclaimerTime.remaining = 3500;"
    replacement = "this._disclaimerTime.remaining = -1;"
    if target not in raw_js:
        raise RuntimeError("Could not find expected 3500ms disclaimer timer in systemApp.js")
    return raw_js.replace(target, replacement)


def validate_system_app(code: str, path: str) -> int:
    errors = []
    # Strip comments and string literals for basic ES5-only checks (Opera on CMU crashes on ES6)
    stripped = re.sub(r"/\*[\s\S]*?\*/", "", code)
    stripped = re.sub(r"//[^\n]*", "", stripped)
    stripped = re.sub(r"'(?:\\.|[^'\\])*'", "''", stripped)
    stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', stripped)

    if re.search(r"\b(const|let)\s+[A-Za-z_$]", stripped):
        errors.append("ES6 syntax detected: 'const' or 'let'")
    if "=>" in stripped:
        errors.append("ES6 syntax detected: arrow function '=>'")
    if "`" in stripped:
        errors.append("ES6 syntax detected: template literal backtick")

    # Ensure _displayedDisclaimer prototype method is still defined (preventing appInit TypeError bootloop)
    if "systemApp.prototype._displayedDisclaimer = function()" not in code:
        errors.append("Missing systemApp.prototype._displayedDisclaimer = function() (causes bootloop!)")
    if "this._disclaimerTime.remaining = -1;" not in code:
        errors.append("Expected -1 (instant dismiss) disclaimer timer not found in patched output")

    if errors:
        print(f"FAIL ({path}):")
        for e in errors:
            print(f"  - {e}")
        return 1

    print(f"PASS ({path}): ES5 OK, _displayedDisclaimer intact, instant dismiss (-1) enabled.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Build and validate fast_startup_disclaimer systemApp.js patch.")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("system_app", nargs="?", help="Path to stock systemApp.js")
    group.add_argument("--tar", help="Path to HU rootfs.tar.gz containing ./jci/gui/apps/system/js/systemApp.js")
    args = parser.parse_args()

    if args.tar:
        with tarfile.open(args.tar, "r:gz") as tf:
            js_raw = tf.extractfile("./jci/gui/apps/system/js/systemApp.js").read().decode("utf-8")
    else:
        src = args.system_app or DEFAULT_INPUT
        with open(src, "r", encoding="utf-8") as f:
            js_raw = f.read()

    patched = patch_system_app(js_raw)
    os.makedirs(OUT_DIR, exist_ok=True)
    js_out = os.path.join(OUT_DIR, "systemApp.js")
    with open(js_out, "w", encoding="utf-8") as f:
        f.write(patched)

    if validate_system_app(patched, js_out) != 0:
        print("VALIDATION FAILED — refusing to release patch!")
        return 1

    print(f"Patched file ready at {js_out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
