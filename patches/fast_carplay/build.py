#!/usr/bin/env python3
"""Generate and validate the reusable fast_carplay patch for Mazda Connect v74.

Usage:
  python3 patches/fast_carplay/build.py <path/to/stock/sm_WCP.conf>
  python3 patches/fast_carplay/build.py --tar <path/to/rootfs.tar.gz>

Produces:
  patches/fast_carplay/out/sm_WCP.conf
and validates XML syntax, dependency satisfaction, cycles, and required CarPlay/safety services.
"""
import argparse
import os
import sys
import tarfile
import xml.etree.ElementTree as ET

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")

# Heavy / unused services to disable (autorun="no") when optimizing for Apple CarPlay + Backup Cam + Audio
# Note: keep stage_navi, jcinavi, NNG, JVMM enabled — Mazda's Traffic Sign Recognition (dash speed limit
# indicator) depends on the navigation map database / NNG service!
DISABLE_SERVICES = {
    # Gracenote music DB
    "gracenote_server",
    # Dead Internet Radio
    "stage_ir", "irs_server", "irsstitcher_server", "offboard_service",
    "blm_ira_pandora", "blm_ira_stitcher", "blm_ira_aha",
    # Voice Recognition / TTS (Siri via CarPlay unaffected)
    "stage_vr", "natp", "jciTTSPlayer", "jciVUI", "kapture",
    # SiriusXM / DAB / DVD / TV / USB Media / iTunes Tagging / Android Auto
    # (keep jciCDRP & jciBTMUSIC — required for Wireless CarPlay handshake!)
    "jciSXMS", "jciXMMGR", "jciXMDATA", "jcixmad", "jcixm",
    "jciDAB", "jcidvd", "jcitv",
    "jciUSBMS", "jciUSBM", "jciITT", "jciITTS",
    "aap_service", "jciAAPA",
    # SMS / Phonebook / Misc Driving Stats / Traffic (keep jciEem, jciVwm & jciblmVdt for telemetry!)
    "jciMSGS", "jciMSG", "jciPB", "pbs", "jcibteca",
    "jciDriverid", "jciIdm", "jciVdtcon", "jcitraffic",
}

# CarPlay & UI critical-path services to allow on both i.MX6 CPU cores (0x03)
DUAL_CORE_SERVICES = {
    "Opera", "jciMMUI", "bds", "devicemanager", "carplayd", "jciCARPLAY", "jciCDRP", "NMS_svc", "blm_nms_svc",
}

# Services that must always remain enabled for CarPlay, Backup Cam, Audio, and USB Recovery
REQUIRED_SERVICES = {
    "lvds_service", "dbus_service", "dbus_hmi", "nativeguictrl",
    "jciNativegui", "jciBUCPSA", "jciVideoctrl", "system_mazda_my14",
    "settings", "devices", "jciBLMSettings", "jciVBS", "jciMMUI", "Opera",
    "usb_drivers", "jciUSBMGR", "emmc_mount", "mdnsd", "carplayd", "mfid",
    "jciCARPLAY", "jciCDRP", "jciLDS", "jciBTMUSIC", "bds",
    "start_network", "start_wifi", "audio_manager", "jciUpdateS",
}


def patch_sm_conf(raw_xml: bytes) -> bytes:
    root = ET.fromstring(raw_xml)
    for svc in root.findall(".//service"):
        name = svc.get("name")

        if name in DISABLE_SERVICES:
            svc.set("autorun", "no")
            continue

        # Unblock stage_wifi from dead blm_ira_aha (keep after jciBCA so WCP CarPlayMode=1 is never missed)
        if name == "stage_wifi":
            for dep in list(svc.findall("dependency")):
                svc.remove(dep)
            d = ET.SubElement(svc, "dependency")
            d.set("type", "service")
            d.set("value", "jciBCA")

        # Unblock stage_gap2 (needed by jciEem & jciVwm) from dead blm_ira_aha
        if name == "stage_gap2":
            for dep in list(svc.findall("dependency")):
                if dep.get("value") == "blm_ira_aha":
                    svc.remove(dep)

        # Unblock jciLDS (GPS for CarPlay) from disabled stage_navi
        if name == "jciLDS":
            for dep in list(svc.findall("dependency")):
                if dep.get("value") == "stage_navi":
                    dep.set("value", "stage_2")

        # Ensure blm_nms_svc starts AFTER jciBCA so BCA receives Wi-Fi CarPlayMode=1
        if name == "blm_nms_svc":
            existing = {d.get("value") for d in svc.findall("dependency")}
            if "jciBCA" not in existing:
                d = ET.SubElement(svc, "dependency")
                d.set("type", "service")
                d.set("value", "jciBCA")

        # Keep jciBTMUSIC (required for Wireless CarPlay AVP/A2DP handshake) without gracenote_server
        if name == "jciBTMUSIC":
            for dep in list(svc.findall("dependency")):
                if dep.get("value") == "gracenote_server":
                    svc.remove(dep)

        # Unblock start_network (start right after usb_drivers instead of stage_usb -> stage_3)
        if name == "start_network":
            for dep in list(svc.findall("dependency")):
                svc.remove(dep)
            d = ET.SubElement(svc, "dependency")
            d.set("type", "service")
            d.set("value", "usb_drivers")

        # Shift bds, stage_bt, emmc_mount earlier to stage_2 instead of waiting for stage_3 (jciMMUI)
        if name in ("bds", "stage_bt", "emmc_mount"):
            for dep in list(svc.findall("dependency")):
                if dep.get("value") == "stage_3":
                    dep.set("value", "stage_2")

        # Unlock dual-core affinity (0x03) on CarPlay + UI critical path (keep sched_priority < sm's -5)
        if name in DUAL_CORE_SERVICES:
            svc.set("affinity_mask", "0x03")

    return b'<?xml version="1.0" encoding="UTF-8" ?>\n' + ET.tostring(root, encoding="utf-8")


def validate_sm_conf(path: str) -> int:
    errors = []
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as e:
        print(f"FAIL ({path}): XML parse error: {e}")
        return 1

    svcs = {}
    for svc in root.findall(".//service"):
        name = svc.get("name")
        if name in svcs:
            errors.append(f"Duplicate service name: {name}")
        svcs[name] = {
            "autorun": svc.get("autorun", "yes"),
            "reset_board": svc.get("reset_board", "no"),
            "deps": [d.get("value") for d in svc.findall("dependency")],
        }

    for req in sorted(REQUIRED_SERVICES):
        if req not in svcs:
            errors.append(f"Required service missing: {req}")
        elif svcs[req]["autorun"] != "yes":
            errors.append(f"Required service disabled (autorun!=yes): {req}")

    for name, info in svcs.items():
        if info["autorun"] != "yes":
            continue
        for dep in info["deps"]:
            if dep not in svcs:
                errors.append(f"Enabled service '{name}' depends on missing service '{dep}'")
            elif svcs[dep]["autorun"] != "yes":
                errors.append(
                    f"BOOT HANG RISK: Enabled service '{name}' (reset_board={info['reset_board']}) "
                    f"depends on DISABLED service '{dep}'"
                )

    visiting, visited = set(), set()

    def dfs(n, trail):
        if n in visiting:
            errors.append(f"Dependency cycle detected: {' -> '.join(trail + [n])}")
            return
        if n in visited or n not in svcs or svcs[n]["autorun"] != "yes":
            return
        visiting.add(n)
        for d in svcs[n]["deps"]:
            dfs(d, trail + [n])
        visiting.remove(n)
        visited.add(n)

    for name in svcs:
        if svcs[name]["autorun"] == "yes":
            dfs(name, [])

    enabled = sum(1 for v in svcs.values() if v["autorun"] == "yes")
    disabled = len(svcs) - enabled
    if errors:
        print(f"FAIL ({path}): {len(errors)} error(s):")
        for e in errors:
            print(f"  - {e}")
        return 1

    print(f"PASS ({path}): XML valid, 0 cycles, all dependencies satisfied ({enabled} enabled, {disabled} disabled).")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Build and validate fast_carplay sm_WCP.conf patch.")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("sm_conf", nargs="?", help="Path to stock /jci/sm/sm_WCP.conf")
    group.add_argument("--tar", help="Path to HU rootfs.tar.gz containing ./jci/sm/sm_WCP.conf")
    args = parser.parse_args()

    if args.tar:
        with tarfile.open(args.tar, "r:gz") as tf:
            sm_raw = tf.extractfile("./jci/sm/sm_WCP.conf").read()
    else:
        with open(args.sm_conf, "rb") as f:
            sm_raw = f.read()

    os.makedirs(OUT_DIR, exist_ok=True)
    sm_out = os.path.join(OUT_DIR, "sm_WCP.conf")
    with open(sm_out, "wb") as f:
        f.write(patch_sm_conf(sm_raw))

    if validate_sm_conf(sm_out) != 0:
        print("VALIDATION FAILED — refusing to release patch!")
        return 1

    print(f"Patched file ready at {sm_out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
