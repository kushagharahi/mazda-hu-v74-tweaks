# Remove Reverse Camera Safety Text (`no_reverse_safety_text`)

Removes the **"Please check surroundings for safety"** warning banner at the bottom of the backup camera screen on Mazda Connect v74.

## How it works

The reverse camera overlay is rendered natively by `jciNativegui` using `/jci/nativegui/images/SafetyText_<locale>.png` (`800×50`, 8-bit RGBA PNG).

`build.py` generates a valid, fully transparent `800×50` 8-bit RGBA PNG (matching the exact dimensions and color format expected by `jciNativegui`), and `apply.sh` replaces `/jci/nativegui/images/SafetyText_*.png` after backing up the originals to `/tmp/mnt/data_persist/stock_backup/nativegui_images/`.

## Usage

```sh
# Build & validate locally (no external dependencies)
python3 patches/no_reverse_safety_text/build.py

# On the HU (SSH or USB)
sh apply.sh
reboot

# Roll back to stock
sh rollback.sh
reboot
```
