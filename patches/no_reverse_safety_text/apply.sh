#!/bin/sh
# Idempotent installer for no_reverse_safety_text (works over SSH or from USB)
# Backs up stock /jci/nativegui/images/SafetyText_*.png ONCE before modifying /.
set -e

HERE=$(cd "$(dirname "$0")" && pwd)
IMG="$HERE/out/SafetyText_transparent.png"
STOCK_DIR="/tmp/mnt/data_persist/stock_backup/nativegui_images"

[ -f "$IMG" ] || { echo "Missing $IMG"; exit 1; }

mkdir -p "$STOCK_DIR"
for f in /jci/nativegui/images/SafetyText_*.png; do
  [ -f "$f" ] || continue
  BASE=$(basename "$f")
  [ -f "$STOCK_DIR/$BASE" ] || cp -a "$f" "$STOCK_DIR/$BASE"
done
sync

mount -o rw,remount /
COUNT=0
for f in /jci/nativegui/images/SafetyText_*.png; do
  [ -f "$f" ] || continue
  cp -f "$IMG" "$f"
  chmod 644 "$f"
  COUNT=$((COUNT + 1))
done
sync
mount -o ro,remount /
sync

echo "no_reverse_safety_text applied ($COUNT files updated)! Stock backup preserved in $STOCK_DIR."
