#!/bin/sh
# Idempotent installer for fast_carplay (works over SSH or from USB)
# Backs up stock sm_WCP.conf ONCE to /tmp/mnt/data_persist/stock_backup before modifying /.
set -e

HERE=$(cd "$(dirname "$0")" && pwd)
STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
mkdir -p "$STOCK_DIR"

[ -f "$STOCK_DIR/sm_WCP.conf" ] || cp -a /jci/sm/sm_WCP.conf "$STOCK_DIR/sm_WCP.conf"
sync

[ -f "$HERE/out/sm_WCP.conf" ] || { echo "Missing $HERE/out/sm_WCP.conf"; exit 1; }

mount -o rw,remount /
cp -f "$HERE/out/sm_WCP.conf" /jci/sm/sm_WCP.conf
chmod 644 /jci/sm/sm_WCP.conf
sync
mount -o ro,remount /
sync

echo "fast_carplay applied! Stock backup preserved in $STOCK_DIR/sm_WCP.conf."
