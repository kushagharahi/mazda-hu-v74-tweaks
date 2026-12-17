# Fast Startup Disclaimer (`fast_startup_disclaimer`)

Safely shortens the Mazda Connect v74 startup safety disclaimer from **`3500ms` → `100ms`** in `/jci/gui/apps/system/js/systemApp.js`.

## Why this works (and why the old `sed` script bootlooped)

The legacy `scripts/removeStartupDisclaimer.sh` renamed `systemApp.prototype._displayedDisclaimer` to `_noDisplayedDisclaimer`. However, `systemApp.prototype.appInit()` still binds `this._displayedDisclaimer.bind(this)` during startup, throwing an uncaught `TypeError` on boot and triggering a watchdog bootloop.

Instead, this patch keeps `_displayedDisclaimer` and its full MMUI lifecycle (`DisposeIntroVideo`, `Timeout`, `NotifyDisclaimerEnd`) intact and simply changes:

```js
this._disclaimerTime.remaining = 3500;
// ->
this._disclaimerTime.remaining = 100;
```

## Validation

`build.py` validates the generated file before writing success:
- Enforces **ES5-only** syntax (old Opera on the CMU crashes on `let`/`const`/arrow functions).
- Verifies `systemApp.prototype._displayedDisclaimer = function()` remains intact and the `100ms` timer is present.

## Usage

```sh
# Build & validate locally (defaults to jci/gui/apps/system/js/systemApp.js if omitted)
python3 patches/fast_startup_disclaimer/build.py
# Or from a specific file / rootfs tarball:
python3 patches/fast_startup_disclaimer/build.py /path/to/stock/systemApp.js
python3 patches/fast_startup_disclaimer/build.py --tar /path/to/rootfs.tar.gz

# On the HU (SSH or USB)
sh apply.sh
reboot

# Roll back to stock
sh rollback.sh
reboot
```
