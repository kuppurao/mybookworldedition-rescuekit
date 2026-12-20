#!/usr/bin/env bash
# Mounts the NAS DataVolume from ONE disk on a Linux PC, READ-ONLY, so you can copy
# files off when the NAS box itself is dead or will not boot. Changes nothing on disk.
#
#   sudo scripts/mbwe-recover-data.sh --disk /dev/disk/by-id/ata-WDC_..._WD-XXXX
#   sudo scripts/mbwe-recover-data.sh --stop        (unmount and stop when finished)
#
# Files appear under /mnt/mbwe-data (shares are folders such as Public, Download).
# Needs a Linux kernel that can still mount old-format (V4) XFS. Ubuntu releases up
# to at least 26.04 can; kernels from ~2030 may drop it. Keep your Ubuntu USB stick.
source "$(dirname "$0")/lib.sh"
DISK_ARG=""; STOP=0; MNT=/mnt/mbwe-data; MD=/dev/md/mbwe-data
while [ $# -gt 0 ]; do
  case "$1" in
    --disk) DISK_ARG=$2; shift 2 ;;
    --stop) STOP=1; shift ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done
require_linux; require_root; pick_mdadm
if [ "$STOP" = 1 ]; then
  mountpoint -q "$MNT" && run umount "$MNT"
  [ -e "$MD" ] && run "$MDADM" --stop "$MD"
  ok "stopped"; exit 0
fi
[ -n "$DISK_ARG" ] || die "missing --disk"
start_log
resolve_disk "$DISK_ARG"; show_disk
P4=$(part 4); [ -b "$P4" ] || die "partition 4 (DataVolume) not found on this disk."
"$MDADM" --examine "$P4" | sed 's/^/    /'
stop_arrays_on_disk
run "$MDADM" --assemble --readonly --run "$MD" "$P4"
mkdir -p "$MNT"
run mount -t xfs -o ro,norecovery "$MD" "$MNT"
df -h "$MNT"; ls -la "$MNT"
ok "DataVolume mounted read-only at $MNT. Copy files with e.g.:  rsync -a $MNT/Public/ /path/to/backup/"
echo "When finished:  sudo $0 --stop"
