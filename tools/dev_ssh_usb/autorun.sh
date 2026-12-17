#!/bin/sh
# RAM-only Mazda Connect v74 Wi-Fi + Dev SSH bridge
# Makes ZERO modifications to the HU root filesystem.
# Configure credentials in .env (copy from .env.example) next to this script.

SELF=$(readlink -f "$0") || exit 1
HERE=$(dirname "$SELF")
if [ "${1:-}" != "--session" ]; then
  sh "$SELF" --session </dev/null >/dev/null 2>&1 &
  exit 0
fi

LOCK="/tmp/hu_dev_ssh.lock"
[ -f "$LOCK" ] && exit 0
touch "$LOCK"

# Disable hardware watchdog while working in dev session
if [ -w "/sys/class/gpio/Watchdog Disable/value" ]; then
  echo 1 > "/sys/class/gpio/Watchdog Disable/value"
fi

mount -o rw,remount "$HERE" 2>/dev/null
LOG="$HERE/dev_ssh.log"
echo "=== HU Dev SSH Bridge Starting ===" > "$LOG"

show_dialog() {
  if [ -x /jci/tools/jci-dialog ]; then
    killall jci-dialog 2>/dev/null
    /jci/tools/jci-dialog --info --title="$1" --text="$2" --no-cancel &
  fi
}

# Load .env from the same directory as autorun.sh
if [ ! -f "$HERE/.env" ]; then
  echo "ERROR: Missing $HERE/.env (copy from .env.example)" >> "$LOG"
  show_dialog "Dev SSH Error" "Missing .env on USB drive.\nCopy .env.example to .env and fill in Wi-Fi + SSH key."
  rm -f "$LOCK"
  exit 1
fi
# shellcheck disable=SC1090
. "$HERE/.env"

SSH_PORT="${SSH_PORT:-2222}"
if [ -z "$SSH_PUBKEY" ] && [ -f "$HERE/hu_dev_rsa.pub" ]; then
  SSH_PUBKEY=$(cat "$HERE/hu_dev_rsa.pub")
fi

if [ -z "$WIFI_SSID" ] || [ -z "$WIFI_PSK" ] || [ -z "$SSH_PUBKEY" ]; then
  echo "ERROR: WIFI_SSID, WIFI_PSK, and SSH_PUBKEY (or hu_dev_rsa.pub) must be set in .env" >> "$LOG"
  show_dialog "Dev SSH Error" "Incomplete .env on USB.\nSet WIFI_SSID, WIFI_PSK, and SSH_PUBKEY."
  rm -f "$LOCK"
  exit 1
fi

# Snapshot boot timeline & CarPlay logs BEFORE touching wlan0
cp -f /tmp/smevents.txt "$HERE/last_smevents.txt" 2>/dev/null
grep -iE "CarPlay|WCP|NMS|BCA|LDS|not provided by any" /var/log/running_log/log 2>/dev/null | tail -n 80 > "$HERE/last_carplay_log.txt"
ifconfig -a > "$HERE/last_ifconfig.txt" 2>/dev/null
sync

show_dialog "Dev SSH Starting" "Joining $WIFI_SSID Wi-Fi and starting SSH on port $SSH_PORT..."

# Ensure Wi-Fi driver is loaded
if ! ifconfig wlan0 >/dev/null 2>&1; then
  echo "wlan0 missing, running start_wifi.sh..." >> "$LOG"
  /bin/sh /jci/scripts/start_wifi.sh >> "$LOG" 2>&1
  sleep 2
fi

# Stop AP mode / existing Wi-Fi daemons so wlan0 can join as client
killall hostapd udhcpd wpa_supplicant udhcpc 2>/dev/null
sleep 1

ifconfig wlan0 down 2>>"$LOG"
ifconfig wlan0 0.0.0.0 up 2>>"$LOG"
ip addr flush dev wlan0 2>>"$LOG"

# Write RAM-only wpa_supplicant config
cat > /tmp/wpa_dev_ssh.conf << EOF
ctrl_interface=/var/run/wpa_supplicant
update_config=0
network={
    ssid="$WIFI_SSID"
    psk="$WIFI_PSK"
    scan_ssid=1
}
EOF
chmod 600 /tmp/wpa_dev_ssh.conf

echo "Starting wpa_supplicant..." >> "$LOG"
/usr/sbin/wpa_supplicant -B -Dnl80211 -iwlan0 -c /tmp/wpa_dev_ssh.conf >> "$LOG" 2>&1 || \
  /usr/sbin/wpa_supplicant -B -Dwext -iwlan0 -c /tmp/wpa_dev_ssh.conf >> "$LOG" 2>&1

# Wait up to 20s for WPA association
i=0
while [ "$i" -lt 20 ]; do
  STATE=$(/usr/sbin/wpa_cli -i wlan0 status 2>/dev/null | grep "^wpa_state=" | cut -d= -f2)
  if [ "$STATE" = "COMPLETED" ]; then
    echo "WPA COMPLETED after ${i}s" >> "$LOG"
    break
  fi
  sleep 1
  i=$((i + 1))
done
/usr/sbin/wpa_cli -i wlan0 status >> "$LOG" 2>&1

# Open firewall for DHCP client (68), SSH ($SSH_PORT), and ICMP on wlan0 BEFORE udhcpc
/usr/sbin/iptables -I INPUT 1 -i wlan0 -p udp --dport 68 -j ACCEPT 2>>"$LOG"
/usr/sbin/iptables -I INPUT 1 -i wlan0 -p tcp --dport "$SSH_PORT" -j ACCEPT 2>>"$LOG"
/usr/sbin/iptables -I INPUT 1 -i wlan0 -p icmp -j ACCEPT 2>>"$LOG"

# Obtain DHCP lease
ip addr flush dev wlan0 2>>"$LOG"
echo "Running udhcpc on wlan0..." >> "$LOG"
/sbin/udhcpc -i wlan0 -s /usr/share/udhcpc/default.script -n -q -t 15 -T 2 >> "$LOG" 2>&1

IP=$(ifconfig wlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p')
echo "Assigned wlan0 IP: $IP" >> "$LOG"
ifconfig wlan0 >> "$LOG" 2>&1

# Write RAM-only authorized_keys and sshd_config
printf '%s\n' "$SSH_PUBKEY" > /tmp/hu_dev_authorized_keys
chmod 600 /tmp/hu_dev_authorized_keys

cat > /tmp/sshd_dev.conf << EOF
Port $SSH_PORT
AddressFamily inet
ListenAddress 0.0.0.0
Protocol 2
HostKey /etc/ssh/ssh_host_rsa_key
PermitRootLogin yes
StrictModes no
PubkeyAuthentication yes
AuthorizedKeysFile /tmp/hu_dev_authorized_keys
PasswordAuthentication no
UsePrivilegeSeparation no
Subsystem sftp /usr/libexec/sftp-server
PidFile /tmp/sshd_dev.pid
EOF

# Kill previous dev sshd if any and start fresh
[ -f /tmp/sshd_dev.pid ] && kill "$(cat /tmp/sshd_dev.pid)" 2>/dev/null
/usr/sbin/sshd -f /tmp/sshd_dev.conf >> "$LOG" 2>&1
echo "sshd exit code: $?" >> "$LOG"
sync

if [ -n "$IP" ]; then
  show_dialog "Dev SSH Ready" "Connected to $WIFI_SSID!\nIP: $IP : $SSH_PORT\nSafe to unplug USB or leave plugged in."
else
  show_dialog "Dev SSH Failed" "Could not get IP on $WIFI_SSID.\nCheck dev_ssh.log on USB."
fi

rm -f "$LOCK"
exit 0
