#!/bin/sh
# Idempotent rollback for pause_on_mute
set -e

STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
killall pause_on_mute 2>/dev/null || true
rm -rf /tmp/mnt/data_persist/pause_on_mute

mount -o rw,remount /
[ -f "$STOCK_DIR/Common.js" ] && cp -f "$STOCK_DIR/Common.js" /jci/gui/common/js/Common.js && chmod 644 /jci/gui/common/js/Common.js
[ -f "$STOCK_DIR/blmjcicarplay.so" ] && cp -f "$STOCK_DIR/blmjcicarplay.so" /jci/carplay/blmjcicarplay.so && chmod 755 /jci/carplay/blmjcicarplay.so
[ -f "$STOCK_DIR/start_network.sh" ] && cp -f "$STOCK_DIR/start_network.sh" /jci/scripts/start_network.sh && chmod 755 /jci/scripts/start_network.sh
sync
mount -o ro,remount /
sync

echo "pause_on_mute removed and stock Common.js + start_network.sh restored! Reboot to take effect."
