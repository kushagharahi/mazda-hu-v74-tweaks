# Miata Telemetry (`miata_telemetry`)

Native, zero-extra-hardware **800×480** live telemetry app added to **Applications → Miata Telemetry** on Mazda Connect v74.

![Miata Telemetry screenshot](screenshot.png)

## What It Shows (100% Native, Zero OBD-II Hardware)
- **Tires & Chassis:** Binary TPMS status (`OK` / `LOW` / `FAULT` via `jciVWM`), live **4-wheel speeds** (`FL`/`FR`/`RL`/`RR` via `com.jci.vbs.bcm.GetWheelSpeed`), **Steering Wheel Angle**, and **Brake Pressure**.
- **G-Force & Drivetrain:** Live **2D G-Force Meter** (Lateral G, Longitudinal G, Yaw Rate), **Gear / Neutral / Clutch** indicators, **RPM**, **Throttle %**, and **Engine Load %**.
- **Temps, Battery & Fluids:** **Coolant Temp** (color-coded cold/optimal/hot), **Intake Air Temp**, **Outside Temp**, **Battery State of Charge %**, **Fuel Level %**, **Oil Life / Warning**, and **A/C Compressor & Pressure**.
- **Controls:** Touchscreen + Commander Knob (`IMPERIAL` / `METRIC` toggle, `BACK` / Escape closes the overlay cleanly).

## Architecture
- **`service/telemetry_server.lua`**: Demand-driven Lua 5.1 HTTP+JSON server on `127.0.0.1:8787` using the HU's built-in `socket`, `cjson`, `/jci/smdb/smdb-read`, and `dbus-send`. Uses **0% CPU** when the app is closed.
- **`ui/`**: Strict ES5 HTML/CSS/JS designed for Mazda Connect's Opera 12 engine (works completely offline). Open `ui/index.html` directly in any desktop browser for an interactive **DEMO** preview!
- **`build.py`**: Injects the **Miata Telemetry** entry into `systemApp.js` (`_initApplicationsDataList` + `_menuItemSelectCallback` overlay) and validates ES5 syntax. Can be layered directly on top of `patches/fast_startup_disclaimer/out/systemApp.js`.

## Note on `fast_carplay`
`vdm_vdt_current_data` is populated by `jciblmVdt`. Make sure `jciblmVdt` is enabled in `patches/fast_carplay/build.py` (it runs after `stage_3` and adds ~0.5s).

## Usage

```sh
# Preview live DEMO UI on your Mac
open patches/miata_telemetry/ui/index.html

# Build & validate (layered on top of fast_startup_disclaimer if using both!)
python3 patches/fast_startup_disclaimer/build.py --tar <path/to/rootfs.tar.gz>
python3 patches/miata_telemetry/build.py patches/fast_startup_disclaimer/out/systemApp.js

# On the HU (SSH or USB)
sh apply.sh
reboot

# Roll back to stock
sh rollback.sh
reboot
```
