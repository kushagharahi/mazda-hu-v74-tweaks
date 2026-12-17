#!/bin/sh
# Idempotent installer for fast_startup_disclaimer (works over SSH or from USB)
# Backs up stock systemApp.js ONCE to /tmp/mnt/data_persist/stock_backup before modifying /.
set -e

HERE=$(cd "$(dirname "$0")" && pwd)
STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
mkdir -p "$STOCK_DIR"

[ -f "$STOCK_DIR/systemApp.js" ] || cp -a /jci/gui/apps/system/js/systemApp.js "$STOCK_DIR/systemApp.js"
sync

[ -f "$HERE/out/systemApp.js" ] || { echo "Missing $HERE/out/systemApp.js"; exit 1; }

mount -o rw,remount /
cp -f "$HERE/out/systemApp.js" /jci/gui/apps/system/js/systemApp.js
chmod 644 /jci/gui/apps/system/js/systemApp.js
sync
mount -o ro,remount /
sync

echo "fast_startup_disclaimer applied! Stock backup preserved in $STOCK_DIR/systemApp.js."
