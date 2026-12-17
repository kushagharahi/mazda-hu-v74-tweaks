#!/bin/sh
# Idempotent rollback script: restores stock sm_WCP.conf
set -e

STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
[ -f "$STOCK_DIR/sm_WCP.conf" ] || { echo "Missing $STOCK_DIR/sm_WCP.conf"; exit 1; }

mount -o rw,remount /
cp -f "$STOCK_DIR/sm_WCP.conf" /jci/sm/sm_WCP.conf
chmod 644 /jci/sm/sm_WCP.conf
sync
mount -o ro,remount /
sync

echo "Stock sm_WCP.conf restored! Reboot to take effect."
