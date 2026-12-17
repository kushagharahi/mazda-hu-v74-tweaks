## v74 CMU Info

> [!IMPORTANT]
> **Back up your head unit before modifying anything.** Use [tools/backup_usb/](tools/backup_usb/) to take a full backup (`info`, `mtd`, `fs`, `emmc`) onto a FAT32 USB drive first so you always have a clean stock copy to recover from if something goes wrong.

### patches
Self-contained, locally-validated patches for Mazda Connect Gen 1 (`74.00.324`) tested on a 2023 Mazda MX-5 RF (Miata ND2). See [patches/README.md](patches/README.md) for full details and usage:
- [fast_carplay](patches/fast_carplay/README.md) — Cuts Wireless CarPlay boot-ready time by ~20s via dependency, service, and CPU affinity tuning.
- [fast_startup_disclaimer](patches/fast_startup_disclaimer/README.md) — Instantly dismisses the startup safety disclaimer (`0ms`) without causing a bootloop.
- [no_reverse_safety_text](patches/no_reverse_safety_text/README.md) — Removes the safety warning text banner from the reverse camera screen.
- [miata_telemetry](patches/miata_telemetry/README.md) — Native 800×480 live vehicle telemetry dashboard (TPMS, 4-wheel speeds, G-meter, temps, fluids) with zero extra hardware.
- [service_manager](patches/service_manager/README.md) — In-HU 800×480 toggle UI to enable or disable head unit service groups on the car.
- [instant_ui](patches/instant_ui/README.md) — Replaces standard UI screen transitions with instant `0ms` snaps and trims list input delays.
- [pause_on_mute](patches/pause_on_mute/README.md) — Automatically pauses Apple CarPlay when muted and resumes when unmuted.

### tools
Head unit utility USB kits. See [tools/README.md](tools/README.md) for details:
- [backup_usb](tools/backup_usb/) — full CMU backup (`info`, `mtd`, `fs`, `emmc`) to USB
- [dev_ssh_usb](tools/dev_ssh_usb/) — RAM-only Wi-Fi + SSH bridge for deploying patches over the network with zero rootfs changes

### XSS_attack
Used to gain root access on a v74 firmware Mazda Connect HU:
- Format a USB drive to **FAT32**
- Copy the contents of `XSS_attack/` to the root of the USB drive
- Plug into the vehicle and play the MP3 track to open the debug menu / root terminal

### jci
`/jci/gui/system/js/systemApp.js` is from the v74 firmware. This should remain unmodified as a reference; apply tweaks via `patches/` instead.

### scripts
Legacy scripts called from the terminal:
- `removeStartupDisclaimer.sh` — legacy WIP (causes a bootloop; use [patches/fast_startup_disclaimer/](patches/fast_startup_disclaimer/README.md) instead)

### spi_flash_backups
See [spi_flash_backups/readme.md](spi_flash_backups/readme.md) for more information.
