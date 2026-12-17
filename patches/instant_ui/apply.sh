#!/bin/sh
# Idempotent installer for instant_ui (0ms menu transitions + snappier list controls)
# Backs up stock files ONCE to /tmp/mnt/data_persist/stock_backup before modifying /.
set -e

HERE=$(cd "$(dirname "$0")" && pwd)
STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
mkdir -p "$STOCK_DIR"

TG="/jci/gui/common/transitions/js/TransitionsGen.js"
L2="/jci/gui/common/controls/List2/js/List2Ctrl.js"

[ -f "$STOCK_DIR/TransitionsGen.js" ] || cp -a "$TG" "$STOCK_DIR/TransitionsGen.js"
[ -f "$STOCK_DIR/List2Ctrl.js" ]      || cp -a "$L2" "$STOCK_DIR/List2Ctrl.js"
sync

[ -f "$HERE/out/TransitionsGen.js" ] || { echo "Missing $HERE/out/TransitionsGen.js"; exit 1; }
[ -f "$HERE/out/List2Ctrl.js" ]      || { echo "Missing $HERE/out/List2Ctrl.js"; exit 1; }

mount -o rw,remount /
cp -f "$HERE/out/TransitionsGen.js" "$TG"
chmod 644 "$TG"
cp -f "$HERE/out/List2Ctrl.js" "$L2"
chmod 644 "$L2"
sync
mount -o ro,remount /
sync

echo "instant_ui applied! Stock backups preserved in $STOCK_DIR. Reboot to take effect."
