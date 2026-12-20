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

# Remove any previous sm_server.lua hook (including older sed-inserted lines) before appending cleanly
sed -i '/sm_server\.lua/d' /jci/scripts/start_network.sh
sed -i '/# Service Manager HTTP server/d' /jci/scripts/start_network.sh
cat >> /jci/scripts/start_network.sh << 'EOF'

# Service Manager HTTP server (127.0.0.1:8088)
(trap '' HUP; sleep 5; i=0; while [ ! -f /tmp/mnt/data_persist/service_manager/service/sm_server.lua ] && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done; LD_LIBRARY_PATH=/jci/lib:/usr/lib:/lib nice -n 19 /usr/bin/lua /tmp/mnt/data_persist/service_manager/service/sm_server.lua /tmp/mnt/data_persist/service_manager/ui </dev/null >/tmp/service_manager.log 2>&1) &
EOF
sync
mount -o ro,remount /
sync

# Start server cleanly using its own PID file (NEVER killall lua — Mazda audio_manager uses Lua!)
if [ -f /tmp/service_manager.pid ]; then
  kill "$(cat /tmp/service_manager.pid)" 2>/dev/null || true
fi
LD_LIBRARY_PATH=/jci/lib:/usr/lib:/lib nice -n 19 /usr/bin/lua "$INSTALL_DIR/service/sm_server.lua" "$INSTALL_DIR/ui" </dev/null >/tmp/service_manager.log 2>&1 &
echo $! > /tmp/service_manager.pid

echo "service_manager applied! Open Applications -> Service Manager after reboot."
