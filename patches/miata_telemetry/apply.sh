#!/bin/sh
# Idempotent installer for miata_telemetry (works over SSH or from USB)
set -e

HERE=$(cd "$(dirname "$0")" && pwd)
INSTALL_DIR="/tmp/mnt/data_persist/miata_telemetry"
STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
mkdir -p "$INSTALL_DIR" "$STOCK_DIR"

# 1. Preserve untouched stock files once
[ -f "$STOCK_DIR/systemApp.js" ] || cp -a /jci/gui/apps/system/js/systemApp.js "$STOCK_DIR/systemApp.js"
[ -f "$STOCK_DIR/start_network.sh" ] || cp -a /jci/scripts/start_network.sh "$STOCK_DIR/start_network.sh"
sync

# 2. Install UI & demand-driven Lua telemetry server into data_persist
if [ "$HERE" != "$INSTALL_DIR" ]; then
  rm -rf "$INSTALL_DIR/ui" "$INSTALL_DIR/service"
  cp -a "$HERE/ui" "$INSTALL_DIR/ui"
  cp -a "$HERE/service" "$INSTALL_DIR/service"
fi
chmod +x "$INSTALL_DIR/service/telemetry_server.lua"

# 3. Install patched systemApp.js and boot startup hook in start_network.sh
[ -f "$HERE/out/systemApp.js" ] || { echo "Missing $HERE/out/systemApp.js — run build.py first"; exit 1; }

mount -o rw,remount /
cp -f "$HERE/out/systemApp.js" /jci/gui/apps/system/js/systemApp.js
chmod 644 /jci/gui/apps/system/js/systemApp.js

if ! grep -Fq "telemetry_server.lua" /jci/scripts/start_network.sh; then
  sed -i '/touch \/var\/run\/start_network_ready/i \
\/usr\/bin\/lua \/tmp\/mnt\/data_persist\/miata_telemetry\/service\/telemetry_server.lua \/tmp\/mnt\/data_persist\/miata_telemetry\/ui <\/dev\/null >\/dev\/null 2>&1 &' /jci/scripts/start_network.sh
fi
sync
mount -o ro,remount /
sync

# Start server cleanly using its own PID file (NEVER killall lua — Mazda audio_manager uses Lua!)
if [ -f /tmp/miata_telemetry.pid ]; then
  kill "$(cat /tmp/miata_telemetry.pid)" 2>/dev/null || true
fi
/usr/bin/lua "$INSTALL_DIR/service/telemetry_server.lua" "$INSTALL_DIR/ui" </dev/null >/dev/null 2>&1 &
echo $! > /tmp/miata_telemetry.pid

echo "miata_telemetry applied! Open Applications -> Miata Telemetry after reboot."
