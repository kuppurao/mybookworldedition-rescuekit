#!/usr/bin/env bash
# Read-only health report for one NAS disk connected to a Linux PC.
# Answers: is this an MBWE white-light disk, are the RAID markers sane (no bitmap),
# is the boot area present, which MAC is in the boot settings, what NAS identity
# and firmware are on the system partition. Changes NOTHING.
#
#   sudo scripts/mbwe-inspect.sh --disk /dev/disk/by-id/ata-WDC_..._WD-XXXX
#   sudo scripts/mbwe-inspect.sh --disk A --compare-with B    (boot areas of two disks)
#   sudo scripts/mbwe-inspect.sh --disk A --save-bootarea FILE (backup of sectors 0-64319)
source "$(dirname "$0")/lib.sh"
DISK_ARG=""; OTHER=""; SAVE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --disk) DISK_ARG=$2; shift 2 ;;
    --compare-with) OTHER=$2; shift 2 ;;
    --save-bootarea) SAVE=$2; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done
[ -n "$DISK_ARG" ] || die "missing --disk"
require_linux; require_root; start_log; pick_mdadm
resolve_disk "$DISK_ARG"; show_disk

bootsum() { dd if="$1" bs=512 skip="$BOOT_AREA_FIRST" count=$(( BOOT_AREA_END - BOOT_AREA_FIRST )) status=none | md5sum | cut -d' ' -f1; }
ptrsum()  { dd if="$1" bs=1 skip="$MBR2ND_BYTE" count=32 status=none | md5sum | cut -d' ' -f1; }

info "Partition layout"
sfdisk -d "$DEV" 2>&1 | sed 's/^/    /'
p1=$(cat /sys/block/"$DEV_NAME"/"${DEV_NAME}"1/start 2>/dev/null || echo none)
[ "$p1" = "$P1_START" ] && ok "partition 1 starts at $P1_START (white-light layout)" || warn "partition 1 starts at '$p1', expected $P1_START"

info "RAID markers on each partition"
for n in 1 2 3 4; do
  p=$(part "$n"); [ -b "$p" ] || { warn "partition $n missing"; continue; }
  ex=$("$MDADM" --examine "$p" 2>&1)
  echo "  partition $n ($p):"
  echo "$ex" | grep -E 'Version|UUID|Raid Level|Raid Devices|Preferred Minor|Events|State :|Internal Bitmap|Array Size|Data Offset|Name' | sed 's/^/      /'
  echo "$ex" | grep -qi bitmap && warn "partition $n has a write-intent BITMAP. The NAS's old mdadm cannot add a second disk to it. Fix: RUNBOOK.md scenario E."
done

info "Boot area"
echo "  boot pointers (sector 0, bytes 416-447) md5: $(ptrsum "$DEV")"
echo "  boot area (sectors 34-64319)          md5: $(bootsum "$DEV")"
env=$(dd if="$DEV" bs=512 skip="$MAC_START" count=2 status=none | tr -c '[:print:]\n' '\n' | grep -E 'mac_adr|bootcmd|ethaddr' | head -3)
if [ -n "$env" ]; then ok "boot settings found:"; echo "$env" | sed 's/^/      /'; else warn "no boot settings at sector $MAC_START (boot area missing or erased)"; fi
dd if="$DEV" bs=512 skip="$STAGE1_START" count=1 status=none | cmp -s - <(head -c 512 /dev/zero) && warn "stage-1 loader area is all zeros: this disk cannot boot the NAS."

info "System partition (read-only mount of partition 1)"
# Ubuntu often auto-assembles a plugged-in NAS disk's arrays (md127 ...), which
# blocks mounting. Stopping an array changes nothing on the disk.
stop_arrays_on_disk
M=$(mktemp -d); if mount -t ext3 -o ro,noload "$(part 1)" "$M" 2>/dev/null; then
  for f in serialNumber modelNumber; do echo "  /etc/$f: $(cat "$M/etc/$f" 2>/dev/null || echo missing)"; done
  [ -e "$M/etc/.factory_restore" ] && echo "  first-boot factory restore: still pending (disk never booted in the NAS)"
  [ -e "$M/etc/init.d/S02mac_set" ] && echo "  first-boot MAC setup: still pending"
  grep -h -E '^[0-9]' "$M/etc/version" "$M/etc/fw_version" 2>/dev/null | head -2 | sed 's/^/  firmware: /'
  umount "$M"
else warn "partition 1 could not be mounted read-only (not a NAS system partition?)"; fi
rmdir "$M"

if [ -n "$OTHER" ]; then
  info "Comparing boot area with $OTHER"
  o=$(readlink -f "$OTHER")
  a1=$(ptrsum "$DEV"); b1=$(ptrsum "$o"); a2=$(bootsum "$DEV"); b2=$(bootsum "$o")
  [ "$a1" = "$b1" ] && ok "boot pointers match" || warn "boot pointers DIFFER ($a1 vs $b1)"
  [ "$a2" = "$b2" ] && ok "boot areas match: either disk can start the NAS" || warn "boot areas DIFFER ($a2 vs $b2). Fix on the NAS: nas-scripts/nas-sync-bootarea.sh"
fi
if [ -n "$SAVE" ]; then
  dd if="$DEV" of="$SAVE" bs=512 count="$BOOT_AREA_END" status=none && ok "saved sectors 0-$(( BOOT_AREA_END - 1 )) to $SAVE ($(stat -c %s "$SAVE") bytes)"
fi
