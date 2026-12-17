#!/bin/sh
# Idempotent rollback script: restores stock /jci/nativegui/images/SafetyText_*.png
set -e

STOCK_DIR="/tmp/mnt/data_persist/stock_backup/nativegui_images"
[ -d "$STOCK_DIR" ] || { echo "Missing $STOCK_DIR"; exit 1; }

mount -o rw,remount /
COUNT=0
for f in "$STOCK_DIR"/SafetyText_*.png; do
  [ -f "$f" ] || continue
  BASE=$(basename "$f")
  cp -f "$f" "/jci/nativegui/images/$BASE"
  chmod 644 "/jci/nativegui/images/$BASE"
  COUNT=$((COUNT + 1))
done
sync
mount -o ro,remount /
sync

echo "Restored $COUNT stock SafetyText PNG(s)! Reboot to take effect."
