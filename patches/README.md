# Mazda Connect v74 Head Unit Patches

Self-contained, locally-validated patches for Mazda Connect Gen 1 (firmware `74.00.324`, Wireless CarPlay / `sm_WCP.conf`).

## Available Patches

| Patch | Target File | Purpose |
| :--- | :--- | :--- |
| [fast_carplay/](fast_carplay/README.md) | `/jci/sm/sm_WCP.conf` | Cuts Wireless CarPlay boot-ready time by ~20s (`52.3s` → `32.6s`) by unblocking Wi-Fi/BT dependencies, disabling unused services, and unlocking dual-core affinity. |
| [fast_startup_disclaimer/](fast_startup_disclaimer/README.md) | `/jci/gui/apps/system/js/systemApp.js` | Safely disables the startup safety disclaimer (instant `0ms` synchronous dismiss instead of `3500ms`) without causing a bootloop. |
| [no_reverse_safety_text/](no_reverse_safety_text/README.md) | `/jci/nativegui/images/SafetyText_*.png` | Removes the "Please check surroundings for safety" banner at the bottom of the reverse camera screen. |
| [miata_telemetry/](miata_telemetry/README.md) | `/jci/gui/apps/system/js/systemApp.js`, `/jci/scripts/start_network.sh` | Zero-hardware **Applications → Miata Telemetry** 800×480 live dashboard (TPMS status, 4-wheel speeds, G-meter, steering, brake, gear/RPM/throttle, temps, battery SOC, fuel, oil, A/C). |
| [service_manager/](service_manager/README.md) | `/jci/gui/apps/_servicemanager/`, `systemApp.js`, `start_network.sh` | Lazy-loaded in-HU **Applications → Service Manager** toggle UI + loopback Lua backend (`127.0.0.1:8088`) to enable/disable service groups on the car with zero boot perf hit. |
| [instant_ui/](instant_ui/README.md) | `/jci/gui/common/transitions/js/TransitionsGen.js`, `List2Ctrl.js` | Routes all 29 standard `200ms–600ms` UI transitions to Mazda's built-in `0ms` Snap transition (preserving CarPlay transitions) and cuts list toggle/swipe delays. |
| [pause_on_mute/](pause_on_mute/README.md) | `/jci/carplay/blmjcicarplay.so`, `/jci/gui/common/js/Common.js`, `/jci/scripts/start_network.sh` | Automatically pauses Apple CarPlay on mute and resumes on unmute via a static ARMv7 Go D-Bus daemon (`127.0.0.1:8089`), 1-byte HID `Play/Pause` patch, and 3-line `Common.js` volume hook. |

## Safety & Workflow

1. **Bring your own stock files:** Pass your stock `/jci/sm/sm_WCP.conf` or `/jci/gui/apps/system/js/systemApp.js` (or a `rootfs.tar.gz` via `--tar`) into each patch's `build.py`. Generated files are written to `patches/<name>/out/` (gitignored).
2. **Built-in offline validation:** Each `build.py` validates its output before finishing (XML/dependency/cycle/required-service checks for `sm_WCP.conf`, and ES5 + `_displayedDisclaimer` checks for `systemApp.js`).
3. **Idempotent apply & 1-command rollback:**
   - Every `apply.sh` saves an untouched copy of the original stock file to `/tmp/mnt/data_persist/stock_backup/` **once** (never overwritten on re-runs), remounts `/` read-write, installs the file, syncs, and remounts `/` read-only.
   - Every `rollback.sh` restores the stock file from `/tmp/mnt/data_persist/stock_backup/` cleanly.

## Usage

```sh
# 1. Build & validate locally
python3 patches/fast_carplay/build.py /path/to/stock/sm_WCP.conf
python3 patches/fast_startup_disclaimer/build.py /path/to/stock/systemApp.js

# 2. Copy patch directory to the HU (over SSH or USB) and apply
sh apply.sh
reboot

# 3. Roll back to stock at any time
sh rollback.sh
reboot
```
