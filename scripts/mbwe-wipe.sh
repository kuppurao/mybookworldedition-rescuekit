#!/usr/bin/env bash
# Blanks a disk so the NAS treats it as NEW and adopts it as the second disk.
# Removes RAID markers, partition tables (both GPT copies) and the boot area.
# Data on the disk becomes unreachable.
#
#   sudo scripts/mbwe-wipe.sh --disk /dev/disk/by-id/ata-WDC_..._WD-XXXX [--dry-run]
#
# This is what we did by hand to disk 2 before adding it (it had leftover RAID
# data from an earlier attempt, which can confuse the NAS).
source "$(dirname "$0")/lib.sh"
DISK_ARG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --disk) DISK_ARG=$2; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --confirm-serial) ASSUME_SERIAL=$2; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -n "$DISK_ARG" ] || die "missing --disk. Find the name with: sudo scripts/mbwe-disks.sh"
require_linux; require_root; start_log
require_tools dd wipefs lsblk findmnt blockdev
pick_mdadm
resolve_disk "$DISK_ARG"; show_disk; safety_checks
confirm_serial "BLANK the disk"

stop_arrays_on_disk
for n in 1 2 3 4 5 6 7 8; do p=$(part "$n"); [ -b "$p" ] && try "$MDADM" --zero-superblock --force "$p"; done
for n in 1 2 3 4 5 6 7 8; do p=$(part "$n"); [ -b "$p" ] && try wipefs -a "$p"; done
run wipefs -a "$DEV"
run dd if=/dev/zero of="$DEV" bs=1M count=64 conv=fsync status=none          # boot area + GPT
sectors=$(( DISK_BYTES / 512 ))
run dd if=/dev/zero of="$DEV" bs=512 seek=$(( sectors - 4096 )) count=4096 conv=fsync status=none  # backup GPT, end-of-disk RAID markers
try blockdev --rereadpt "$DEV"
[ "$DRY_RUN" = 1 ] || { sleep 2; lsblk "$DEV"; }
ok "disk is blank. Power it off before unplugging:  sudo udisksctl power-off -b $DEV"
