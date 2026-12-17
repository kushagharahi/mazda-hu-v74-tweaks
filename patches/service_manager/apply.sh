#!/bin/sh
# Idempotent installer for service_manager (works over SSH or from USB)
# Coexists cleanly with miata_telemetry and fast_startup_disclaimer.
set -e

HERE=$(cd "$(dirname "$0")" && pwd)
INSTALL_DIR="/tmp/mnt/data_persist/service_manager"
STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
mkdir -p "$INSTALL_DIR" "$STOCK_DIR"

# 1. Preserve untouched stock files once
[ -f "$STOCK_DIR/sm_WCP.conf" ]      || cp -a /jci/sm/sm_WCP.conf "$STOCK_DIR/sm_WCP.conf"
[ -f "$STOCK_DIR/systemApp.js" ]     || cp -a /jci/gui/apps/system/js/systemApp.js "$STOCK_DIR/systemApp.js"
[ -f "$STOCK_DIR/start_network.sh" ] || cp -a /jci/scripts/start_network.sh "$STOCK_DIR/start_network.sh"
sync

# 2. Install UI & Lua HTTP server into data_persist (zero files added to /jci/gui/apps/)
if [ "$HERE" != "$INSTALL_DIR" ]; then
  rm -rf "$INSTALL_DIR/ui" "$INSTALL_DIR/service"
  cp -a "$HERE/ui" "$INSTALL_DIR/ui"
  cp -a "$HERE/service" "$INSTALL_DIR/service"
fi
chmod +x "$INSTALL_DIR/service/sm_server.lua"

# 3. Install patched systemApp.js and delayed boot hook in start_network.sh (0ms CarPlay boot impact)
[ -f "$HERE/out/systemApp.js" ] || { echo "Missing $HERE/out/systemApp.js — run build.py first"; exit 1; }

mount -o rw,remount /
cp -f "$HERE/out/systemApp.js" /jci/gui/apps/system/js/systemApp.js
chmod 644 /jci/gui/apps/system/js/systemApp.js

if ! grep -Fq "sm_server.lua" /jci/scripts/start_network.sh; then
  sed -i '/touch \/var\/run\/start_network_ready/i \
(sleep 45; nice -n 19 \/usr\/bin\/lua \/tmp\/mnt\/data_persist\/service_manager\/service\/sm_server.lua \/tmp\/mnt\/data_persist\/service_manager\/ui <\/dev\/null >\/dev\/null 2>&1) &' /jci/scripts/start_network.sh
fi
sync
mount -o ro,remount /
sync

# Start server cleanly using its own PID file (NEVER killall lua — Mazda audio_manager uses Lua!)
if [ -f /tmp/service_manager.pid ]; then
  kill "$(cat /tmp/service_manager.pid)" 2>/dev/null || true
fi
nice -n 19 /usr/bin/lua "$INSTALL_DIR/service/sm_server.lua" "$INSTALL_DIR/ui" </dev/null >/dev/null 2>&1 &
echo $! > /tmp/service_manager.pid

echo "service_manager applied! Open Applications -> Service Manager after reboot."
