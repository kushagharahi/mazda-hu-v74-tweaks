# Instant UI Transitions (`instant_ui`)

Removes the hardcoded `200ms–600ms` menu transition animations and input locks across Mazda Connect v74 so clicking through menus feels instant.

## What It Changes
1. **`/jci/gui/common/transitions/js/TransitionsGen.js`:**
   - Routes all 29 standard UI transitions (`Crossfade`, `Slide Left/Right`, `Explode`, `Fadeover`, `UMP`, etc., originally `200ms–600ms`) to Mazda's built-in `0ms` `_ApplyTransition_Snap`.
   - Leaves the 4 `*Carplay` surface handoff transitions (`CrossfadeToCarplay`, `CrossfadeFromCarplay`, etc.) untouched for safety.
2. **`/jci/gui/common/controls/List2/js/List2Ctrl.js`:**
   - Reduces `toggleMinChangeInterval` and `checkMinChangeInterval` from `250ms` → `50ms`.
   - Reduces `swipeAnimationDuration` from `300ms` → `0ms`.

## Usage

```sh
# 1. Build & validate locally (ES5 + Node runtime check)
python3 patches/instant_ui/build.py --tar <path/to/rootfs.tar.gz>

# 2. Copy patches/instant_ui/ to the HU (SSH or USB) and apply
sh apply.sh
reboot

# 3. Roll back to stock
sh rollback.sh
reboot
```
