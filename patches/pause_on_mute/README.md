# Apple CarPlay Pause on Mute (`pause_on_mute`)

Automatically pauses Apple CarPlay when you press the volume/mute knob and resumes it when you unmute — with **zero** binary patching, **zero** UI JS edits, and **0 ms** boot-time impact.

## How It Works
- Cross-compiled static ARMv7 Go binary ([main.go](main.go), zero runtime dependencies) listening on `127.0.0.1:8089` (`/mute` and `/unmute`) and speaking D-Bus wire protocol directly over `/tmp/dbus_hmi_socket`.
- 1-byte patch in `/jci/carplay/blmjcicarplay.so` (`0x148e54`: `mov r3, #2` → `mov r3, #4`) changes `com.jci.carplay.PressKey(7)` from HID `0x00B0` (`Play` only) to HID `0x00CD` (`Play/Pause` toggle).
- 3-line ES5 hook in `/jci/gui/common/js/Common.js` (`_HandleStatusUpdateVolume`) notifies `127.0.0.1:8089` whenever the Mute state flips, tracking `pausedByMute` so unmuting only resumes if mute paused it.
- Launched from `/jci/scripts/start_network.sh` with `nice -n 19` (sits idle at 0% CPU).

## Usage

```sh
# 1. Cross-compile locally for ARMv7 Linux
mkdir -p patches/pause_on_mute/out
GOOS=linux GOARCH=arm GOARM=7 CGO_ENABLED=0 go build -ldflags="-s -w" \
  -o patches/pause_on_mute/out/pause_on_mute patches/pause_on_mute/main.go

# 2. Copy patches/pause_on_mute/ to the HU and apply
sh apply.sh

# 3. Roll back at any time
sh rollback.sh
```
