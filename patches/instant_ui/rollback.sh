#!/bin/sh
# Idempotent rollback script: restores stock TransitionsGen.js and List2Ctrl.js
set -e

STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
[ -f "$STOCK_DIR/TransitionsGen.js" ] || { echo "Missing $STOCK_DIR/TransitionsGen.js"; exit 1; }
[ -f "$STOCK_DIR/List2Ctrl.js" ]      || { echo "Missing $STOCK_DIR/List2Ctrl.js"; exit 1; }

mount -o rw,remount /
cp -f "$STOCK_DIR/TransitionsGen.js" /jci/gui/common/transitions/js/TransitionsGen.js
chmod 644 /jci/gui/common/transitions/js/TransitionsGen.js
cp -f "$STOCK_DIR/List2Ctrl.js" /jci/gui/common/controls/List2/js/List2Ctrl.js
chmod 644 /jci/gui/common/controls/List2/js/List2Ctrl.js
sync
mount -o ro,remount /
sync

echo "Stock TransitionsGen.js and List2Ctrl.js restored! Reboot to take effect."
