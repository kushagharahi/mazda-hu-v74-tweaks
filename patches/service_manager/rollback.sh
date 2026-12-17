#!/bin/sh
# Idempotent rollback for service_manager
set -e

STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
[ -f "$STOCK_DIR/systemApp.js" ]     || { echo "Missing $STOCK_DIR/systemApp.js"; exit 1; }
[ -f "$STOCK_DIR/start_network.sh" ] || { echo "Missing $STOCK_DIR/start_network.sh"; exit 1; }

if [ -f /tmp/service_manager.pid ]; then
  kill "$(cat /tmp/service_manager.pid)" 2>/dev/null || true
  rm -f /tmp/service_manager.pid
fi

mount -o rw,remount /
cp -f "$STOCK_DIR/systemApp.js" /jci/gui/apps/system/js/systemApp.js
chmod 644 /jci/gui/apps/system/js/systemApp.js
cp -f "$STOCK_DIR/start_network.sh" /jci/scripts/start_network.sh
chmod 755 /jci/scripts/start_network.sh
sync
mount -o ro,remount /
sync

rm -rf /tmp/mnt/data_persist/service_manager
echo "service_manager removed and stock files restored! Reboot to take effect."
