# Fast Apple CarPlay Boot (`fast_carplay`)

Optimizes `/jci/sm/sm_WCP.conf` on Mazda Connect v74 so **Apple CarPlay (wired & wireless)** boots ~20 seconds faster while keeping Backup Camera, Fuel Economy Monitor, Warning Guidance, Audio, and USB Recovery intact.

## Measured Results (`/tmp/smevents.txt`)

| Milestone | Stock v74 | With `fast_carplay` | Saved |
| :--- | :---: | :---: | :---: |
| `start_wifi` ready | `40.3s` | `30.8s` | ~9.5s |
| `NMS_svc` ready | `44.5s` | `31.6s` | ~12.9s |
| `blm_nms_svc` ready | `46.4s` | `32.5s` | ~13.9s |
| `jciCARPLAY` ready | **`52.3s`** | **`32.6s`** | **~19.7s** |
| Wireless CarPlay connected (`AP-STA-CONNECTED`) | — | **`39.9s`** | — |

## What It Changes

1. **Unblocks Wi-Fi & Networking:**
   - Removes dead internet radio (`blm_ira_aha` / `stage_ir`) from `stage_wifi` and orders `stage_wifi` + `blm_nms_svc` cleanly right after `jciBCA` (preventing the `Wi-Fi CarPlayMode:[0]` race condition).
   - Moves `start_network` right after `usb_drivers`.
2. **Starts Bluetooth & eMMC Earlier:**
   - Shifts `bds`, `stage_bt`, and `emmc_mount` from `stage_3` (`jciMMUI`) up to `stage_2`.
3. **Disables 37 Unused Services (`autorun="no"`):**
   - **Navigation:** `stage_navi`, `jcinavi`, `NNG`, `JVMM` *(keeps `jciLDS` for CarPlay GPS)*
   - **Gracenote:** `gracenote_server`
   - **Dead Internet Radio:** `stage_ir`, `irs_server`, `irsstitcher_server`, `offboard_service`, `blm_ira_pandora`, `blm_ira_stitcher`, `blm_ira_aha`
   - **Built-in Voice Recognition / TTS:** `stage_vr`, `natp`, `jciTTSPlayer`, `jciVUI`, `kapture` *(Siri in CarPlay still works)*
   - **Unused Media / Radio / Disc / AA:** `jciSXMS`, `jciXMMGR`, `jciDAB`, `jcidvd`, `jcitv`, `jciUSBMS`, `jciUSBM`, `jciITT`, `jciITTS`, `aap_service`, `jciAAPA`
   - **SMS / Phonebook / Misc Stats / Traffic:** `jciMSGS`, `jciMSG`, `jciPB`, `pbs`, `jcibteca`, `jciDriverid`, `jciblmVdt`, `jciIdm`, `jciVdtcon`, `jcitraffic`
4. **Dual-Core Affinity (`0x03`):**
   - Unlocks both i.MX6 CPU cores for `Opera`, `jciMMUI`, `bds`, `devicemanager`, `carplayd`, `jciCARPLAY`, `jciCDRP`, `NMS_svc`, and `blm_nms_svc`.

### Critical Wireless CarPlay Dependencies Kept Enabled
- `jciCDRP` — CarPlay Device Recognition Proxy (disabling causes `CDRP_CONNECT_TIMEOUT`)
- `jciBTMUSIC` — Bluetooth AVP/A2DP (required for Wireless iAP handshake; `gracenote_server` dependency removed)
- `jciLDS` — Car GPS daemon (queried by `BLM_CARPLAY` over D-Bus)
- `jciEem` & `jciVwm` — Fuel Economy Monitor & Warning Guidance (`stage_gap2` unblocked from `blm_ira_aha`)

## Usage

```sh
# Build & validate locally (built-in XML, cycle, dependency, and CarPlay safety checks)
python3 patches/fast_carplay/build.py /path/to/stock/sm_WCP.conf
# Or directly from a rootfs tarball:
python3 patches/fast_carplay/build.py --tar /path/to/rootfs.tar.gz

# On the HU (SSH or USB)
sh apply.sh
reboot

# Roll back to stock
sh rollback.sh
reboot
```
