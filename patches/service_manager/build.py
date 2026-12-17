#!/usr/bin/env python3
"""Build and validate the service_manager Applications menu hook for systemApp.js.

Usage:
  python3 patches/service_manager/build.py [path/to/systemApp.js]
  python3 patches/service_manager/build.py --tar <path/to/rootfs.tar.gz>

Note: Layerable on top of fast_startup_disclaimer and/or miata_telemetry!
Produces:
  patches/service_manager/out/systemApp.js
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tarfile

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_INPUT = os.path.join(REPO_ROOT, "jci", "gui", "apps", "system", "js", "systemApp.js")
HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "out")

MENU_MARKER = "{ appData : { appName : 'warnguide',"
MENU_INJECT = (
    "{ appData : { appName : 'servicemanager', isVisible : true,  audioSourceId : 'None',        "
    "mmuiEvent : 'SelectServiceManager'            }, text1   : 'Service Manager',             "
    "disabled : false, itemStyle : 'style01', hasCaret : false },\n        "
)
CTXT_APPS_MARKER = '"ecoenergy","driverid"'
CTXT_APPS_REPLACE = '"servicemanager","ecoenergy","driverid"'

CALLBACK_HEADER = "systemApp.prototype._menuItemSelectCallback = function(listCtrlObj, appData, params)\n{"
CALLBACK_INJECT = """systemApp.prototype._menuItemSelectCallback = function(listCtrlObj, appData, params)
{
    if (appData && appData.appName === 'servicemanager')
    {
        if (!document.getElementById('serviceManagerOverlay'))
        {
            var ov = document.createElement('iframe');
            ov.id = 'serviceManagerOverlay';
            ov.src = 'http://127.0.0.1:8088/';
            ov.style.cssText = 'position:fixed;top:0;left:0;width:800px;height:480px;border:0;z-index:99999;background:#0a0c10;';
            document.body.appendChild(ov);
            var watchId = null;
            var onSmKey = function (e) {
                var k = e ? (e.keyCode || e.which) : 0;
                if (k === 77 || k === 78 || k === 37 || k === 38 || k === 39 || k === 40 || k === 13 || k === 27 || k === 8) {
                    if (e.preventDefault) { e.preventDefault(); }
                    if (e.stopPropagation) { e.stopPropagation(); }
                    if (k === 8 || k === 27) {
                        cleanup();
                    } else if (ov && ov.contentWindow) {
                        ov.contentWindow.postMessage('smKey:' + k, '*');
                    }
                }
            };
            var cleanup = function () {
                if (watchId !== null) { clearInterval(watchId); watchId = null; }
                window.removeEventListener('keydown', onSmKey, true);
                var el = document.getElementById('serviceManagerOverlay');
                if (el && el.parentNode) { el.parentNode.removeChild(el); }
                window.removeEventListener('message', onSmMsg, false);
            };
            var onSmMsg = function (e) {
                if (e && e.data === 'serviceManagerClose') { cleanup(); }
            };
            window.addEventListener('keydown', onSmKey, true);
            window.addEventListener('message', onSmMsg, false);
            // Hide during Reverse camera (restore when shifting out); close on Home/CarPlay/other apps
            watchId = setInterval(function () {
                try {
                    var app = framework.getCurrentApp();
                    var ctxt = framework.getCurrCtxtId();
                    if (app === 'backupparking') {
                        ov.style.display = 'none';
                    } else if (app === 'system' && ctxt === 'Applications') {
                        ov.style.display = 'block';
                    } else {
                        cleanup();
                    }
                } catch (err) {}
            }, 250);
        }
        return;
    }"""


def patch_system_app(raw_js: str) -> str:
    js = raw_js.replace("\r\n", "\n")
    if "servicemanager" in js:
        return js
    if MENU_MARKER not in js:
        raise RuntimeError("Could not find warnguide entry in _initApplicationsDataList")
    if CTXT_APPS_MARKER not in js:
        raise RuntimeError("Could not find ecoenergy/driverid entry in _applicationsCtxtWiseAppNames")
    if CALLBACK_HEADER not in js:
        raise RuntimeError("Could not find _menuItemSelectCallback in systemApp.js")
    js = js.replace(MENU_MARKER, MENU_INJECT + MENU_MARKER, 1)
    js = js.replace(CTXT_APPS_MARKER, CTXT_APPS_REPLACE)
    js = js.replace(CALLBACK_HEADER, CALLBACK_INJECT, 1)
    return js


def check_es5(code: str, label: str) -> list:
    errors = []
    stripped = re.sub(r"/\*[\s\S]*?\*/", "", code)
    stripped = re.sub(r"//[^\n]*", "", stripped)
    stripped = re.sub(r"'(?:\\.|[^'\\])*'", "''", stripped)
    stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', stripped)
    if re.search(r"\b(const|let)\s+[A-Za-z_$]", stripped):
        errors.append(f"{label}: ES6 'const'/'let' detected")
    if "=>" in stripped:
        errors.append(f"{label}: ES6 arrow function '=>' detected")
    if "`" in stripped:
        errors.append(f"{label}: ES6 template literal detected")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Build and validate service_manager systemApp.js hook.")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("system_app", nargs="?", help="Path to input systemApp.js (stock, disclaimer-patched, or miata_telemetry-patched)")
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

    ui_js_path = os.path.join(HERE, "ui", "app.js")
    with open(ui_js_path, "r", encoding="utf-8") as f:
        ui_js = f.read()

    errors = check_es5(patched, "out/systemApp.js") + check_es5(ui_js, "ui/app.js")
    if "systemApp.prototype._displayedDisclaimer = function()" not in patched:
        errors.append("Missing _displayedDisclaimer prototype method")
    if "servicemanager" not in patched:
        errors.append("Missing servicemanager menu entry")

    if shutil.which("node"):
        for p in (js_out, ui_js_path):
            r = subprocess.run(["node", "--check", p])
            if r.returncode != 0:
                errors.append(f"node --check failed on {p}")

    if errors:
        print("FAIL:")
        for e in errors:
            print("  -", e)
        return 1

    print(f"PASS ({js_out} + ui/app.js): ES5 OK, Applications menu hook OK.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
