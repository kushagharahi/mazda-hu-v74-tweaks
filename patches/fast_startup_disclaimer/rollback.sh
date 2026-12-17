#!/bin/sh
# Idempotent rollback script: restores stock systemApp.js
set -e

STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
[ -f "$STOCK_DIR/systemApp.js" ] || { echo "Missing $STOCK_DIR/systemApp.js"; exit 1; }

mount -o rw,remount /
cp -f "$STOCK_DIR/systemApp.js" /jci/gui/apps/system/js/systemApp.js
chmod 644 /jci/gui/apps/system/js/systemApp.js
sync
mount -o ro,remount /
sync

echo "Stock systemApp.js restored! Reboot to take effect."
