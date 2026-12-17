#!/usr/bin/env python3
"""Build and validate the miata_telemetry Applications menu hook for systemApp.js.

Usage:
  python3 patches/miata_telemetry/build.py [path/to/systemApp.js]
  python3 patches/miata_telemetry/build.py --tar <path/to/rootfs.tar.gz>

Note: Can be layered on top of patches/fast_startup_disclaimer/out/systemApp.js!
Produces:
  patches/miata_telemetry/out/systemApp.js
"""
import argparse
import os
import re
import sys
import tarfile

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_INPUT = os.path.join(REPO_ROOT, "jci", "gui", "apps", "system", "js", "systemApp.js")
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")

MENU_MARKER = "{ appData : { appName : 'warnguide',"
MENU_INJECT = (
    "{ appData : { appName : 'miatatelemetry', isVisible : true,  audioSourceId : 'None',        "
    "mmuiEvent : 'SelectMiataTelemetry'            }, text1   : 'Vehicle Gauges',              "
    "disabled : false, itemStyle : 'style01', hasCaret : false },\n        "
)
CTXT_APPS_MARKER = '"ecoenergy","driverid"'
CTXT_APPS_REPLACE = '"miatatelemetry","ecoenergy","driverid"'

CALLBACK_TARGET = (
    "systemApp.prototype._menuItemSelectCallback = function(listCtrlObj, appData, params)\n"
    "{\n"
    "    framework.sendEventToMmui(this.uiaId, appData.mmuiEvent, {}, params.fromVui);\n"
    "};"
)

CALLBACK_REPLACEMENT = """systemApp.prototype._menuItemSelectCallback = function(listCtrlObj, appData, params)
{
    if (appData && appData.appName === 'miatatelemetry')
    {
        if (!document.getElementById('miataTelemetryOverlay'))
        {
            var ov = document.createElement('iframe');
            ov.id = 'miataTelemetryOverlay';
            ov.src = 'http://127.0.0.1:8787/';
            ov.style.cssText = 'position:fixed;top:0;left:0;width:800px;height:480px;border:0;z-index:99999;background:#000000;';
            document.body.appendChild(ov);
            var watchId = null;
            var cleanup = function () {
                if (watchId !== null) { clearInterval(watchId); watchId = null; }
                var el = document.getElementById('miataTelemetryOverlay');
                if (el && el.parentNode) { el.parentNode.removeChild(el); }
                window.removeEventListener('message', onMiataMsg, false);
            };
            var onMiataMsg = function (e) {
                if (e && e.data === 'miataTelemetryClose') { cleanup(); }
            };
            window.addEventListener('message', onMiataMsg, false);
            // Hide during Reverse camera (restore automatically when shifting out); close on Home/CarPlay/other apps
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
    }
    framework.sendEventToMmui(this.uiaId, appData.mmuiEvent, {}, params.fromVui);
};"""


def patch_system_app(raw_js: str) -> str:
    # Normalize CRLF to LF for reliable matching
    js = raw_js.replace("\r\n", "\n")
    if "miatatelemetry" in js:
        return js
    if MENU_MARKER not in js:
        raise RuntimeError("Could not find warnguide entry in _initApplicationsDataList")
    if CTXT_APPS_MARKER not in js:
        raise RuntimeError("Could not find warnguide entry in _applicationsCtxtWiseAppNames")
    if CALLBACK_TARGET not in js:
        raise RuntimeError("Could not find expected _menuItemSelectCallback in systemApp.js")
    js = js.replace(MENU_MARKER, MENU_INJECT + MENU_MARKER, 1)
    js = js.replace(CTXT_APPS_MARKER, CTXT_APPS_REPLACE)
    js = js.replace(CALLBACK_TARGET, CALLBACK_REPLACEMENT, 1)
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
    parser = argparse.ArgumentParser(description="Build and validate miata_telemetry systemApp.js hook.")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("system_app", nargs="?", help="Path to input systemApp.js (stock or already disclaimer-patched)")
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

    ui_js_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ui", "app.js")
    with open(ui_js_path, "r", encoding="utf-8") as f:
        ui_js = f.read()

    errors = check_es5(patched, "out/systemApp.js") + check_es5(ui_js, "ui/app.js")
    if "systemApp.prototype._displayedDisclaimer = function()" not in patched:
        errors.append("Missing _displayedDisclaimer prototype method")
    if "miatatelemetry" not in patched:
        errors.append("Missing miatatelemetry menu entry")

    if errors:
        print("FAIL:")
        for e in errors:
            print("  -", e)
        return 1

    print(f"PASS ({js_out} + ui/app.js): ES5 OK, Applications menu hook OK.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
