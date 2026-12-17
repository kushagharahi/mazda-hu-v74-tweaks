#!/bin/sh
# Mazda Connect CMU Full Backup Script
# Works via boot-time autorun (run.sh) or hot-plug (dataRetrieval_config.txt)

LOCKFILE="/tmp/hu_backup.lock"
if [ -f "$LOCKFILE" ]; then
  exit 0
fi
touch "$LOCKFILE"

# Disable hardware watchdog so the HU does not reboot during backup
if [ -w "/sys/class/gpio/Watchdog Disable/value" ]; then
  echo 1 > "/sys/class/gpio/Watchdog Disable/value"
fi

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# Remount USB drive read-write just in case
mount -o rw,remount "$SCRIPT_DIR" 2>/dev/null

TS=$(date +"%Y%m%d_%H%M%S" 2>/dev/null || echo "backup")
BACKUP_DIR="$SCRIPT_DIR/hu_backup_$TS"
mkdir -p "$BACKUP_DIR/info" "$BACKUP_DIR/mtd" "$BACKUP_DIR/fs" "$BACKUP_DIR/emmc"

LOG="$BACKUP_DIR/backup.log"

log() {
  echo "[$(date '+%H:%M:%S' 2>/dev/null)] $1" >> "$LOG"
}

show_dialog() {
  TITLE="$1"
  TEXT="$2"
  if [ -x /jci/tools/jci-dialog ]; then
    killall jci-dialog 2>/dev/null
    /jci/tools/jci-dialog --info --title="$TITLE" --text="$TEXT" --no-cancel &
  fi
}

log "=== Mazda Connect HU Backup Started ==="
log "Script dir: $SCRIPT_DIR"
log "Backup dir: $BACKUP_DIR"

show_dialog "HU Backup Started" "Backing up Head Unit to USB.\nDo NOT turn off the car or unplug USB.\nThis may take 5-15 minutes."

# 1. Collect system information
log "Collecting system info..."
uname -a > "$BACKUP_DIR/info/uname.txt" 2>&1
cat /proc/version > "$BACKUP_DIR/info/proc_version.txt" 2>&1
cat /proc/cmdline > "$BACKUP_DIR/info/proc_cmdline.txt" 2>&1
cat /proc/partitions > "$BACKUP_DIR/info/proc_partitions.txt" 2>&1
cat /proc/mtd > "$BACKUP_DIR/info/proc_mtd.txt" 2>&1
mount > "$BACKUP_DIR/info/mount.txt" 2>&1
df -h > "$BACKUP_DIR/info/df.txt" 2>&1
ls -la /dev/mtd* /dev/mmcblk* /dev/sd* > "$BACKUP_DIR/info/dev_list.txt" 2>&1
cp -a /jci/version.ini "$BACKUP_DIR/info/version.ini" 2>/dev/null
ifconfig -a > "$BACKUP_DIR/info/ifconfig.txt" 2>&1
ps > "$BACKUP_DIR/info/ps.txt" 2>&1
ls -laR /tmp/mnt/data_persist/dev/bin > "$BACKUP_DIR/info/autorun_bin.txt" 2>&1

# Check free space on USB (in KB)
FREE_KB=$(df -k "$SCRIPT_DIR" | awk 'NR==2 {print $4}')
log "USB free space: ${FREE_KB} KB"

# 2. Dump all MTD (NOR/NAND flash) partitions
log "Dumping MTD partitions..."
if [ -r /proc/mtd ]; then
  awk -F: '/^mtd[0-9]+:/ {print $1, $2}' /proc/mtd | while read -r DEV REST; do
    NAME=$(echo "$REST" | sed -n 's/.*"\(.*\)".*/\1/p' | tr ' /' '__')
    [ -z "$NAME" ] && NAME="unknown"
    if [ -e "/dev/$DEV" ]; then
      log "Dumping /dev/$DEV ($NAME)..."
      dd if="/dev/$DEV" bs=65536 2>>"$LOG" | gzip -1 > "$BACKUP_DIR/mtd/${DEV}_${NAME}.img.gz"
      log "Finished /dev/$DEV ($?)"
    fi
  done
fi

# 3. Backup key filesystems as tar.gz (easy to browse/restore)
log "Backing up root filesystem via bind mount..."
mkdir -p /tmp/hu_rootfs_bind
if mount --bind / /tmp/hu_rootfs_bind 2>>"$LOG"; then
  tar -czf "$BACKUP_DIR/fs/rootfs.tar.gz" -C /tmp/hu_rootfs_bind . 2>>"$LOG"
  log "Finished rootfs.tar.gz ($?)"
  umount /tmp/hu_rootfs_bind 2>>"$LOG"
else
  log "Bind mount failed; falling back to /jci + /etc + /usr/bin"
  tar -czf "$BACKUP_DIR/fs/jci_etc.tar.gz" /jci /etc 2>>"$LOG"
fi
rmdir /tmp/hu_rootfs_bind 2>/dev/null

for DIR_PAIR in \
  "data_persist:/tmp/mnt/data_persist" \
  "data:/tmp/mnt/data" \
  "resources:/tmp/mnt/resources" \
  "config_mfg:/config-mfg"
do
  LABEL="${DIR_PAIR%%:*}"
  TARGET="${DIR_PAIR#*:}"
  if [ -d "$TARGET" ]; then
    log "Backing up $TARGET -> fs/${LABEL}.tar.gz..."
    tar -czf "$BACKUP_DIR/fs/${LABEL}.tar.gz" -C "$TARGET" . 2>>"$LOG"
    log "Finished ${LABEL}.tar.gz ($?)"
  fi
done

# 4. Dump internal eMMC partitions (identify eMMC device backing / or /tmp/mnt/data_persist)
EMMC_DEV=""
ROOT_DEV=$(awk '$2 == "/" {print $1}' /proc/mounts | head -n 1)
case "$ROOT_DEV" in
  /dev/mmcblk[0-9]p*)
    EMMC_DEV=$(echo "$ROOT_DEV" | sed 's/p[0-9]*$//')
    ;;
esac

if [ -z "$EMMC_DEV" ] && [ -b /dev/mmcblk0 ]; then
  EMMC_DEV="/dev/mmcblk0"
fi

if [ -n "$EMMC_DEV" ] && [ -b "$EMMC_DEV" ]; then
  EMMC_BASE=$(basename "$EMMC_DEV")
  log "Identified internal eMMC: $EMMC_DEV"
  show_dialog "HU Backup Progress" "Filesystems & flash backed up.\nNow imaging internal eMMC ($EMMC_BASE)...\nDo NOT unplug USB."

  # Dump MBR / partition table header (first 16 MB)
  dd if="$EMMC_DEV" bs=1048576 count=16 2>>"$LOG" | gzip -1 > "$BACKUP_DIR/emmc/${EMMC_BASE}_header_16M.img.gz"

  # Dump each partition individually (stays well under FAT32 4GB file limit)
  for PART in "${EMMC_DEV}"p*; do
    if [ -b "$PART" ]; then
      PNAME=$(basename "$PART")
      log "Imaging $PART..."
      if command -v split >/dev/null 2>&1; then
        dd if="$PART" bs=1048576 2>>"$LOG" | gzip -1 | split -b 1000m - "$BACKUP_DIR/emmc/${PNAME}.img.gz.part_"
      else
        dd if="$PART" bs=1048576 2>>"$LOG" | gzip -1 > "$BACKUP_DIR/emmc/${PNAME}.img.gz"
      fi
      log "Finished $PART ($?)"
    fi
  done
else
  log "No internal mmcblk device found; skipping raw eMMC dump."
fi

# 5. Generate MD5 checksums and flush all writes to USB
log "Generating MD5 checksums..."
(cd "$BACKUP_DIR" && find . -type f ! -name "checksums.md5" ! -name "backup.log" -exec md5sum {} + > checksums.md5 2>>"$LOG")

log "Syncing USB drive..."
sync
sleep 2
sync

TOTAL_SIZE=$(du -sh "$BACKUP_DIR" 2>/dev/null | awk '{print $1}')
log "=== Backup Complete! Total size: $TOTAL_SIZE ==="

show_dialog "HU Backup Complete!" "Backup finished ($TOTAL_SIZE).\nSaved to: hu_backup_$TS\nYou can safely unplug USB now."

rm -f "$LOCKFILE"
exit 0
