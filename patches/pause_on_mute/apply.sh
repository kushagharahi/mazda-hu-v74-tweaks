#!/bin/sh
# Idempotent installer for pause_on_mute (Apple CarPlay Pause-on-Mute)
set -e

HERE=$(cd "$(dirname "$0")" && pwd)
STOCK_DIR="/tmp/mnt/data_persist/stock_backup"
INSTALL_DIR="/tmp/mnt/data_persist/pause_on_mute"
mkdir -p "$STOCK_DIR" "$INSTALL_DIR"

[ -f "$STOCK_DIR/start_network.sh" ] || cp -a /jci/scripts/start_network.sh "$STOCK_DIR/start_network.sh"
[ -f "$STOCK_DIR/Common.js" ]        || cp -a /jci/gui/common/js/Common.js "$STOCK_DIR/Common.js"
[ -f "$STOCK_DIR/blmjcicarplay.so" ] || cp -a /jci/carplay/blmjcicarplay.so "$STOCK_DIR/blmjcicarplay.so"
[ -f "$HERE/out/pause_on_mute" ]     || { echo "Missing $HERE/out/pause_on_mute"; exit 1; }
[ -f "$HERE/out/Common.js" ]         || { echo "Missing $HERE/out/Common.js"; exit 1; }
[ -f "$HERE/out/blmjcicarplay.so" ]  || { echo "Missing $HERE/out/blmjcicarplay.so"; exit 1; }

killall pause_on_mute 2>/dev/null || true
cp -f "$HERE/out/pause_on_mute" "$INSTALL_DIR/pause_on_mute"
chmod 755 "$INSTALL_DIR/pause_on_mute"

mount -o rw,remount /
cp -f "$HERE/out/Common.js" /jci/gui/common/js/Common.js
chmod 644 /jci/gui/common/js/Common.js
cp -f "$HERE/out/blmjcicarplay.so" /jci/carplay/blmjcicarplay.so
chmod 755 /jci/carplay/blmjcicarplay.so

if ! grep -q "pause_on_mute" /jci/scripts/start_network.sh; then
  cat >> /jci/scripts/start_network.sh << 'EOF'

# Pause Apple CarPlay on Mute (0ms boot impact; sits idle on 127.0.0.1:8089)
if [ -x /tmp/mnt/data_persist/pause_on_mute/pause_on_mute ]; then
  nice -n 19 /tmp/mnt/data_persist/pause_on_mute/pause_on_mute </dev/null >/dev/null 2>&1 &
fi
EOF
fi
sync
mount -o ro,remount /
sync

nice -n 19 "$INSTALL_DIR/pause_on_mute" </dev/null >/dev/null 2>&1 &
echo "pause_on_mute installed! Reboot to load updated Common.js."
