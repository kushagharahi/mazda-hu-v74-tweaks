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

# Remove any previous telemetry_server.lua hook (including older sed-inserted lines) before appending cleanly
sed -i '/telemetry_server\.lua/d' /jci/scripts/start_network.sh
sed -i '/# Miata Telemetry HTTP server/d' /jci/scripts/start_network.sh
cat >> /jci/scripts/start_network.sh << 'EOF'

# Miata Telemetry HTTP server (127.0.0.1:8787)
(trap '' HUP; i=0; while [ ! -f /tmp/mnt/data_persist/miata_telemetry/service/telemetry_server.lua ] && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done; LD_LIBRARY_PATH=/jci/lib:/usr/lib:/lib nice -n 19 /usr/bin/lua /tmp/mnt/data_persist/miata_telemetry/service/telemetry_server.lua /tmp/mnt/data_persist/miata_telemetry/ui </dev/null >/tmp/miata_telemetry.log 2>&1) &
EOF
sync
mount -o ro,remount /
sync

# Start server cleanly using its own PID file (NEVER killall lua — Mazda audio_manager uses Lua!)
if [ -f /tmp/miata_telemetry.pid ]; then
  kill "$(cat /tmp/miata_telemetry.pid)" 2>/dev/null || true
fi
LD_LIBRARY_PATH=/jci/lib:/usr/lib:/lib nice -n 19 /usr/bin/lua "$INSTALL_DIR/service/telemetry_server.lua" "$INSTALL_DIR/ui" </dev/null >/tmp/miata_telemetry.log 2>&1 &
echo $! > /tmp/miata_telemetry.pid

echo "miata_telemetry applied! Open Applications -> Miata Telemetry after reboot."
