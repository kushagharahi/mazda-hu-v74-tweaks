# Head Unit Tools

## `backup_usb/`
Plug-and-play USB kit to take a full backup of a Mazda Connect v74 head unit (`info/`, `mtd/`, `fs/`, and `emmc/`) directly onto a USB drive.

### Usage
1. Format a USB drive as **FAT32**.
2. Copy the contents of `tools/backup_usb/` to the root of the USB drive.
3. Plug the USB drive into the car — the CMU auto-triggers `autorun.sh` → `run.sh` on boot or hot-plug, disables the hardware watchdog so the HU doesn't reboot mid-backup, and displays on-screen progress dialogs.
4. Once complete, the backup is saved in `hu_backup_<timestamp>/` on the USB drive.
