# Fast Startup Disclaimer (`fast_startup_disclaimer`)

Safely disables the Mazda Connect v74 startup safety disclaimer (instant `0ms` synchronous dismiss instead of the stock `3500ms` wait) in `/jci/gui/apps/system/js/systemApp.js`.

## How it works

Keeps `systemApp.prototype._displayedDisclaimer` and its full MMUI lifecycle (`DisposeIntroVideo`, `Timeout`, `NotifyDisclaimerEnd`) intact and uses Mazda's built-in `< 0` immediate-timeout branch:

```js
this._disclaimerTime.remaining = 3500;
// ->
this._disclaimerTime.remaining = -1;
```

When `_displayedDisclaimer()` runs, `this._disclaimerTime.remaining < 0` is immediately true and synchronously sends `framework.sendEventToMmui(this.uiaId, "Timeout")` with zero `setTimeout` delay.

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
