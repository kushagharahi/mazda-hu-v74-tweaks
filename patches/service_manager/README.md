# In-HU Service Manager (`service_manager`)

Native **800×480** toggle UI added to **Applications → Service Manager** on Mazda Connect v74 (same iframe + local Lua HTTP server architecture as `miata_telemetry`).

![Service Manager screenshot](screenshot.png)

## Architecture (Zero Boot Performance Impact)
- **`service/sm_server.lua`**: Loopback-only (`127.0.0.1:8088`) Lua 5.1 HTTP + JSON server using the HU's built-in `socket` + `cjson`. Launched with `sleep 45; nice -n 19` from `start_network.sh` (**0 ms added to CarPlay boot**, 0% CPU while idle).
- **`ui/`**: Strict ES5 HTML/CSS/JS served same-origin from `127.0.0.1:8088` inside an `800×480` iframe overlay. Open `ui/index.html` directly in any desktop browser for an interactive **DEMO** preview!
- **Reverse Camera & App-Switch Guard**: Automatically hides during Reverse (`backupparking`), restores when shifting out, and closes cleanly on Home / CarPlay / other apps.
- **Layerable `build.py`**: Injects into both `_initApplicationsDataList` and `_applicationsCtxtWiseAppNames`, and layers cleanly on top of `fast_startup_disclaimer` and `miata_telemetry`.

## Toggleable Feature Groups
- **Vehicle Gauges Data** (`jciblmVdt`) · **Fuel Economy Monitor** (`jciEem`) · **Warning Guidance** (`jciVwm`)
- **Android Auto** (`aap_service`, `jciAAPA`) · **USB Music Browser** (`jciUSBMS`, `jciUSBM`, `jciITT`, `jciITTS`) · **SiriusXM Satellite Radio** (`jciSXMS`, `jciXMMGR`, `jciXMDATA`, `jcixmad`, `jcixm`)
- **Built-in Navigation** (`stage_navi`, `jcinavi`, `NNG`, `JVMM`) · **HD Traffic** (`jcitraffic`) · **Gracenote Music DB** (`gracenote_server`)
- **Voice Recognition / TTS** (`stage_vr`, `natp`, `jciTTSPlayer`, `jciVUI`, `kapture`)
- **Built-in SMS** (`jciMSGS`, `jciMSG`) · **Built-in Phonebook** (`jciPB`, `pbs`, `jcibteca`) · **Drive Record / i-DM** (`jciIdm`, `jciDriverid`, `jciVdtcon`)

**Always OFF (absent hardware / discontinued):** DVD (`jcidvd`), TV (`jcitv`), EU DAB (`jciDAB`), Pandora/Aha/Stitcher (`stage_ir`, `blm_ira_*`, `irs_*`, `offboard_service`).

**Always locked ON:** Apple CarPlay (`carplayd`, `jciCARPLAY`, `jciCDRP`, `jciBTMUSIC`, `jciLDS`), Backup Camera (`jciBUCPSA`), Audio, Core UI, and USB Recovery (`jciUpdateS`/`jciUpdatea`).

## Usage

```sh
# Preview live DEMO UI on your Mac
open patches/service_manager/ui/index.html

# Build & validate (layered on top of fast_startup_disclaimer + miata_telemetry!)
python3 patches/fast_startup_disclaimer/build.py --tar <path/to/rootfs.tar.gz>
python3 patches/miata_telemetry/build.py patches/fast_startup_disclaimer/out/systemApp.js
python3 patches/service_manager/build.py patches/miata_telemetry/out/systemApp.js

# On the HU (SSH or USB)
sh apply.sh
reboot

# Roll back to stock
sh rollback.sh
reboot
```
